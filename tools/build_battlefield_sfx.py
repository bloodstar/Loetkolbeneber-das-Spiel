"""Baut die Schlachtfeld-Geräusche (Krater-Knall, Einschlag, Brand-Knistern,
Rauch-Grollen) für DopDop.

Aufruf: python3 build_battlefield_sfx.py <quellordner> <zielordner>
  quellordner: enthält fire.wav (PagDev, "Fireplace Sound Loop", CC0) und den
               entpackten Ordner sfx100/ (rubberduck, "100 CC0 SFX", CC0),
               beide von opengameart.org, siehe assets/audio/CREDITS.md
  zielordner:  assets/audio/sfx/

Kette wie beim übrigen Set: Mono 44,1 kHz, Hochpass, Tiefpass, RMS-Angleich,
Spitze auf -1 dBFS. Die Dauerschleifen (Knistern, Rauch) werden als OGG mit
weicher Überblendung an der Schleifennaht geschrieben. Der tiefe Grundton des
Krater-Knalls und das Rauch-Grollen sind selbst synthetisiert.
"""
import os, sys, subprocess, wave
import numpy as np

SR = 44100
RNG = np.random.default_rng(1612)


def load(path, filters=""):
	"""Datei über ffmpeg als Mono-Float laden, optional mit Filterkette."""
	cmd = ["ffmpeg", "-v", "error", "-i", path]
	if filters:
		cmd += ["-af", filters]
	cmd += ["-ac", "1", "-ar", str(SR), "-f", "f32le", "-"]
	return np.frombuffer(subprocess.run(cmd, capture_output=True, check=True).stdout, np.float32).copy()


def pitch(semitones):
	"""ffmpeg-Filter: Tonhöhe (und Tempo) wie Bandgeschwindigkeit ändern."""
	f = 2.0 ** (semitones / 12.0)
	return f"asetrate={int(SR * f)},aresample={SR}"


def filt(x, chain):
	"""Numpy-Signal durch eine ffmpeg-Filterkette schicken."""
	cmd = ["ffmpeg", "-v", "error", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
		"-af", chain, "-f", "f32le", "-ar", str(SR), "-ac", "1", "-"]
	out = subprocess.run(cmd, input=x.astype(np.float32).tobytes(), capture_output=True, check=True).stdout
	return np.frombuffer(out, np.float32).copy()


def trim(x, thresh_db=-50.0):
	a = np.abs(x)
	idx = np.where(a > 10 ** (thresh_db / 20.0))[0]
	if len(idx) == 0:
		return x
	return x[idx[0]:idx[-1] + 1]


def fade(x, fin=0.003, fout=0.08):
	n_in = min(len(x), int(fin * SR))
	n_out = min(len(x), int(fout * SR))
	x = x.copy()
	if n_in > 0:
		x[:n_in] *= np.linspace(0, 1, n_in)
	if n_out > 0:
		x[-n_out:] *= np.linspace(1, 0, n_out) ** 2
	return x


def rms_db(x):
	return 20 * np.log10(np.sqrt(np.mean(x ** 2)) + 1e-12)


def level(x, target_rms_db, peak_db=-1.0):
	x = x * 10 ** ((target_rms_db - rms_db(x)) / 20.0)
	peak = np.max(np.abs(x))
	lim = 10 ** (peak_db / 20.0)
	if peak > lim:
		# weiche Sättigung statt hartem Abschneiden
		x = np.tanh(x / lim * 0.9) * lim / np.tanh(0.9)
	return x


def mix(*layers):
	n = max(len(l) for l in layers)
	out = np.zeros(n, np.float32)
	for l in layers:
		out[:len(l)] += l
	return out


def write_wav(path, x):
	data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
	with wave.open(path, "wb") as w:
		w.setnchannels(1)
		w.setsampwidth(2)
		w.setframerate(SR)
		w.writeframes(data)


def write_ogg(path, x):
	cmd = ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(SR), "-ac", "1", "-i", "-",
		"-c:a", "libvorbis", "-q:a", "4", path]
	subprocess.run(cmd, input=x.astype(np.float32).tobytes(), check=True)


def seamless(x, xfade_s=1.0):
	"""Schleife ohne Klick: Ende über den Anfang blenden (Gleichleistung)."""
	n = int(xfade_s * SR)
	head, body, tail = x[:n], x[n:len(x) - n], x[len(x) - n:]
	t = np.linspace(0, np.pi / 2, n)
	joined = tail * np.cos(t) + head * np.sin(t)
	return np.concatenate([body, joined]).astype(np.float32)


def sub_thump(freq=52.0, dur=0.7, drop=0.55):
	"""Selbst synthetisierter Tiefbass-Schlag: Sinus mit fallender Tonhöhe."""
	t = np.arange(int(dur * SR)) / SR
	f = freq * (1.0 + drop * np.exp(-t * 18.0))
	phase = 2 * np.pi * np.cumsum(f) / SR
	env = np.exp(-t * 6.5) * (1 - np.exp(-t * 900.0))
	return (np.sin(phase) * env).astype(np.float32)


def brown_noise(n):
	w = RNG.standard_normal(n).astype(np.float32)
	b = np.cumsum(w)
	b -= np.convolve(b, np.ones(4410) / 4410, mode="same")  # Gleichanteil-Drift weg
	return (b / (np.max(np.abs(b)) + 1e-9)).astype(np.float32)


def build(src, dst):
	s100 = os.path.join(src, "sfx100")
	out = {}

	# --- Krater-Knall: dumpfer Schlag beim Einschlag einer Explosion ---------
	# Schicht 1: Holz-/Türknall sehr tief, stark gedämpft (Erde, Trümmer).
	# Schicht 2: Explosionsrauschen tief und gedämpft (Nachrollen).
	# Schicht 3: eigener Tiefbass-Schlag.
	for i, (slam, semi, freq) in enumerate([("slam_03", -9, 50.0), ("slam_02", -10, 46.0), ("slam_06", -11, 55.0)]):
		a = load(os.path.join(s100, slam + ".ogg"), pitch(semi) + ",lowpass=f=900,lowpass=f=1400")
		b = load(os.path.join(s100, "explosion.ogg"), pitch(-8 - i) + ",lowpass=f=700")
		x = mix(trim(a) * 1.0, trim(b) * 0.55, sub_thump(freq, 0.8) * 0.5)
		x = filt(x, "highpass=f=35,aecho=0.8:0.5:45:0.18")
		x = fade(trim(x, -60)[: int(1.1 * SR)], 0.002, 0.35)
		# Ziel-Lautheit knapp unter der normalen Explosion (-21 dB RMS im Arena-Set),
		# der Knall ist eine Schicht darunter und soll sie nicht übertönen.
		out[f"crater_thud_{i + 1}.wav"] = level(x, -20.0)

	# --- Einschlag: Kugel schlägt in Wand oder Boden ein ----------------------
	# Kurz, trocken, mit etwas Bröseln. Sehr häufig, daher leise und dumpf.
	for i, (srcf, semi) in enumerate([("hit_03", -4), ("hit_04", -3), ("wooden_03", -5)]):
		a = load(os.path.join(s100, srcf + ".ogg"), pitch(semi) + ",highpass=f=120,lowpass=f=3200")
		grit = load(os.path.join(s100, "paper_0%d.ogg" % (i + 1)), pitch(-2) + ",highpass=f=900,lowpass=f=5000")
		x = mix(trim(a), trim(grit)[: int(0.18 * SR)] * 0.25)
		x = fade(trim(x, -55)[: int(0.28 * SR)], 0.001, 0.12)
		out[f"impact_{i + 1}.wav"] = level(x, -21.0)

	# --- Brand-Knistern: Schleife für brennende Fässer ------------------------
	fire = load(os.path.join(src, "fire.wav"), "highpass=f=150,lowpass=f=7000")
	seg = fire[int(3.0 * SR): int(17.0 * SR)]
	loop = seamless(seg, 1.2)
	out["fire_crackle_loop.ogg"] = level(loop, -24.0, -3.0)

	# --- Rauch-Grollen: fernes, tiefes Rauschen mit langsamem Wabern ----------
	dur = 16.0
	n = int(dur * SR)
	t = np.arange(n) / SR
	rumble = brown_noise(n + int(2 * SR))
	rumble = filt(rumble, "lowpass=f=260,lowpass=f=260,highpass=f=30")
	# Wabern mit ganzzahligen Perioden pro Schleife, damit die Naht nicht hörbar ist.
	wob = 0.72 + 0.18 * np.sin(2 * np.pi * t * 2 / dur) + 0.1 * np.sin(2 * np.pi * t * 5 / dur + 1.3)
	hiss = filt(RNG.standard_normal(n + int(2 * SR)).astype(np.float32), "highpass=f=700,lowpass=f=2200") * 0.05
	body = rumble[:n + int(2 * SR)]
	x = mix(body, hiss)
	x = seamless(x, 2.0)[:n] * wob.astype(np.float32)
	out["smoke_rumble_loop.ogg"] = level(x, -26.0, -6.0)

	os.makedirs(dst, exist_ok=True)
	for name, x in out.items():
		path = os.path.join(dst, name)
		if name.endswith(".ogg"):
			write_ogg(path, x)
		else:
			write_wav(path, x)
		print(f"{name:28s} {len(x) / SR:5.2f}s rms {rms_db(x):6.1f} dB peak {20 * np.log10(np.max(np.abs(x)) + 1e-9):5.1f} dB")


if __name__ == "__main__":
	build(sys.argv[1], sys.argv[2])
