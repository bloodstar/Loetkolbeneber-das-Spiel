class_name Player
extends CharacterBody2D

signal died(player_index: int)
signal health_changed(current: float, max_h: float, shield: float, max_s: float)
signal ammo_changed(current: int, max_a: int)
signal ability_cooldown_updated(current: float, max_c: float)
signal block_state_changed(is_blocking: bool, cooldown: float, max_cooldown: float)
# Jeder Treffer, der take_damage erreicht (für Schadenszahlen im Testraum).
# kind: "hit" (Leben/Schild), "block" (Barriere hält), "immune" (unverwundbar).
signal damage_received(amount: float, source: Variant, kind: String)

@export var player_index: int = 1
@export var team_id: int = 0
@export var is_bot: bool = false
# Charakteranpassung: Zauberstabspitze und Farbe des Basis-Schusses.
var wand_tip_shape: String = "orb"
var wand_tip_color: Color = Color(0.6, 0.85, 1.0, 1.0)
var shot_color: Color = Color(1.0, 1.0, 1.0, 1.0)

# GrundgrÃƒÂ¶ÃƒÅ¸e der Spielfigur. Karten mit body_size_mult/giant_growth wirken
# zusÃƒÂ¤tzlich auf diesen Wert.
const BASE_CHARACTER_SCALE: float = 1.7
const KillReplayRec := preload("res://scripts/replay/kill_replay.gd")
const GRAVITY: float = 980.0
# Treffer nehmen kurz Bewegungskontrolle weg, damit der Rückstoß nicht sofort
# von Eingabe und Reibung geschluckt wird.
const KNOCKBACK_CONTROL_SCALE: float = 0.25
# Einweg-Plattformen: So lange ignoriert die Figur nach "Runter" den Steg,
# auf dem sie stand. Reicht, um sicher unter die Stegkante zu fallen.
const ONE_WAY_DROP_TIME: float = 0.3
const KNOCKBACK_TIMER_MIN: float = 0.07
const KNOCKBACK_TIMER_MAX: float = 0.18
const KNOCKBACK_TIMER_FORCE_DIVISOR: float = 2600.0
# Tiefschnee bremst die Lauffichtigkeit, ohne die Sprungphysik zu verändern.
const DEEP_SNOW_SPEED_MULT: float = 0.52

# Eigener Flächenschaden (z. B. durch die eigene Explosivwaffe oder ein selbst
# ausgelöstes TNT-Fass) gilt als freundliches Feuer und wird halbiert.
const FRIENDLY_FIRE_DAMAGE_MULT: float = 0.5
const MAX_SELF_DAMAGE_REDUCTION: float = 0.9

# Tank-Karten addieren ihre Prozentwerte. Die Obergrenzen verhindern, dass
# gestapelte Rüstung Schaden vollständig negiert oder Reflexion unendlich wird.
const MAX_ARMOR_PERCENT: float = 0.75
const MAX_DAMAGE_REFLECT_PERCENT: float = 0.60
# Unterhalb dieses Lebensanteils greift der Reflexionsbonus der Rache-Karten.
const REFLECT_LOW_HP_THRESHOLD: float = 0.35
const MAX_REFLECT_HEAL_PERCENT: float = 1.0

# Vergiftete Charaktere bekommen einen dezenten Grünton und aufsteigende
# Giftbläschen. Der Tick-Sound bleibt bewusst im Hintergrund.
const POISON_TINT: Color = Color(0.62, 1.18, 0.68, 1.0)
# Im Zeitstopp eingefroren: kühles Blaugrau.
const TIME_FROZEN_TINT: Color = Color(0.62, 0.78, 1.15, 1.0)
const POISON_TICK_VOLUME_DB: float = -10.0

# Klinge: Klingensturm. Radius und Impuls bestimmen spürbar, ob die Fähigkeit
# trifft; die Visualisierung nutzt denselben Radius.
# Seit den Helden-Kits ist der Klingensturm Klinges Ulti: er läuft
# BLADE_STORM_DURATION lang, trifft alle BLADE_STORM_TICK Sekunden und wehrt
# Kugeln ab. BLADE_STORM_DAMAGE_MULT/KNOCKBACK gelten für den Schlusswirbel
# der Evolution "Echowirbel".
const BLADE_STORM_RADIUS: float = 145.0
const BLADE_STORM_DAMAGE_MULT: float = 1.2
const BLADE_STORM_KNOCKBACK: float = 540.0
const BLADE_STORM_DURATION: float = 3.0
const BLADE_STORM_TICK: float = 0.3
const BLADE_STORM_TICK_DAMAGE_MULT: float = 0.35
const BLADE_STORM_TICK_KNOCKBACK: float = 130.0

# Klinge. Schwert: jeder dritte Treffer in Folge ist ein starker Stich.
const KLINGE_COMBO_WINDOW: float = 1.6
const KLINGE_COMBO_MULT: float = 1.6
# Dash "Durchstoß": geht durch Gegner hindurch und trifft sie (Anteil am
# Schwertschaden). Ein Treffer halbiert die laufende Dash-Abklingzeit.
const KLINGE_DASH_DAMAGE_MULT: float = 0.7
const KLINGE_DASH_HIT_RADIUS: float = 26.0
const KLINGE_DASH_REFUND: float = 0.5
# Fähigkeit "Klingenbumerang" (siehe BladeBoomerang): Anteil am Schwertschaden.
const KLINGE_BOOMERANG_RANGE: float = 280.0
const KLINGE_BOOMERANG_SPEED: float = 620.0
const KLINGE_BOOMERANG_DAMAGE_MULT: float = 0.9
const KLINGE_BOOMERANG_RADIUS: float = 24.0

# Werte der übrigen Heldenfähigkeiten. Global.get_hero_ability_details() liest
# dieselben Konstanten, damit die Beschreibungen im Menü stimmen.
const ROCKET_LEAP_SPEED: float = 950.0
const ROCKET_LEAP_DURATION: float = 0.32
# Kürzeste Flugweite beim gezielten Sprung (Ziel direkt am Spieler).
const ROCKET_LEAP_MIN_DISTANCE: float = 50.0
const ROCKET_IMPACT_RADIUS: float = 140.0
const ROCKET_IMPACT_DAMAGE: float = 35.0
const ROCKET_IMPACT_KNOCKBACK: float = 550.0

# Volt. Dash "Blitzschritt": kurzer Teleport mit mehreren Ladungen.
const VOLT_DASH_DISTANCE: float = 130.0
const VOLT_DASH_INVULN: float = 0.12
# Fähigkeit "Kugelblitz" (siehe BallLightning).
const VOLT_ORB_SPEED: float = 170.0
const VOLT_ORB_DURATION: float = 3.5
const VOLT_ORB_RADIUS: float = 85.0
const VOLT_ORB_TICK: float = 0.4
const VOLT_ORB_DAMAGE: float = 6.0
const VOLT_ORB_SLOW: float = 0.6
# Ulti "Überladung".
const VOLT_OVERCHARGE_DURATION: float = 5.0
const VOLT_OVERCHARGE_SPEED_MULT: float = 1.4
const VOLT_OVERCHARGE_FIRE_RATE_MULT: float = 1.5

# Ignis. Ulti "Meteorschauer": Meteore schlagen nacheinander auf einer Linie
# am Zielpunkt ein und hinterlassen Feuer (siehe IgnisMeteor).
const IGNIS_METEOR_RANGE: float = 460.0
const IGNIS_METEOR_COUNT: int = 5
const IGNIS_METEOR_SPACING: float = 62.0
const IGNIS_METEOR_WARN: float = 0.8
const IGNIS_METEOR_INTERVAL: float = 0.16
const IGNIS_METEOR_RADIUS: float = 72.0
const IGNIS_METEOR_DAMAGE: float = 22.0
const IGNIS_METEOR_KNOCKBACK: float = 380.0
const IGNIS_METEOR_FIRE_RADIUS: float = 46.0
const IGNIS_METEOR_FIRE_DURATION: float = 3.0

const FREEZE_SPEED_MULT: float = 0.6
# Splitternova (Frost-Karte): Schaden an jedem Gegner in der Eisnova.
const FROST_NOVA_SHARD_DAMAGE: float = 8.0
# Gletscherhaut (Frost-Karte): auf der eigenen Eisbahn schneller und Heilung.
const GLACIER_SKIN_SPEED_MULT: float = 1.2
const GLACIER_SKIN_HEAL: float = 2.0
# Spore. Dash "Sporenstoß": kleine Giftwolke am Startpunkt.
const SPORE_CLOUD_RADIUS: float = 45.0
const SPORE_CLOUD_DURATION: float = 3.5
const SPORE_CLOUD_DPS: float = 9.0
# Fähigkeit "Giftpilz" (siehe SporeShroom): liegt am Zielpunkt und platzt zu
# einer großen Giftwolke, sobald ein Gegner nah kommt oder er getroffen wird.
const SPORE_SHROOM_RANGE: float = 230.0
const SPORE_SHROOM_MAX: int = 3
const SPORE_SHROOM_ARM: float = 0.6
const SPORE_SHROOM_TRIGGER: float = 55.0
const SPORE_SHROOM_LIFETIME: float = 18.0
const SPORE_SHROOM_CLOUD_RADIUS: float = 75.0
const SPORE_SHROOM_CLOUD_DURATION: float = 3.5
const SPORE_SHROOM_CLOUD_DPS: float = 11.0
# Ulti "Seuchennebel" (siehe PlagueFog): wandert mit Spore mit.
const SPORE_FOG_RADIUS: float = 260.0
const SPORE_FOG_DURATION: float = 6.0
const SPORE_FOG_TICK: float = 0.5
const SPORE_FOG_POISON_STACKS: int = 2
const SPORE_FOG_SLOW: float = 0.6
const SPORE_FOG_HEAL: float = 8.0

# Nova. Dash "Phasengleiten": kurz schweben ohne Schwerkraft, lenkbar.
const NOVA_GLIDE_DURATION: float = 0.6
const NOVA_GLIDE_SPEED: float = 330.0
# Fähigkeit "Gravitationsstoß": Stoßwelle im Kegel nach vorn. Schleudert
# Gegner weg und lenkt Kugeln ab. Nach unten gezielt hebt sie Nova an.
const NOVA_PUSH_RANGE: float = 175.0
const NOVA_PUSH_ANGLE_DEG: float = 80.0
const NOVA_PUSH_KNOCKBACK: float = 700.0
const NOVA_PUSH_SELF_LAUNCH: float = 720.0

# Nova-Ulti "Singularität" (bis zu den Helden-Kits ihre Fähigkeit). Die
# Implosion am Ende gehört jetzt immer dazu.
const SINGULARITY_DISTANCE: float = 260.0
const SINGULARITY_DURATION: float = 2.6
const SINGULARITY_PULL_RADIUS: float = 300.0
const SINGULARITY_PULL_FORCE: float = 2000.0
const SINGULARITY_IMPLOSION_RADIUS: float = 170.0
const SINGULARITY_IMPLOSION_DAMAGE: float = 38.0
const SINGULARITY_IMPLOSION_KNOCKBACK: float = 650.0

# Bremst Bewegung weg vom Kern, damit Gegner nicht einfach hindurchfliegen.
const SINGULARITY_OUTWARD_DAMPING: float = 10.0
# Innerhalb dieses Radius werden Gegner im Kern festgehalten.
const SINGULARITY_HOLD_RADIUS: float = 40.0
# Gezogene Gegner verlieren kurz einen Teil ihrer Laufkontrolle, damit der
# Sog nicht einfach weggelaufen werden kann.
const SINGULARITY_CONTROL_LOCK: float = 0.2
# Ignis-Passive "Afterburner": Feuerspur während des Dashs.
const AFTERBURNER_ZONE_INTERVAL: float = 0.05
const AFTERBURNER_ZONE_RADIUS: float = 32.0
const AFTERBURNER_ZONE_DURATION: float = 2.0
const AFTERBURNER_BURN_STACKS: int = 2
const AFTERBURNER_BURN_DAMAGE: float = 5.0
const BURN_TICK_INTERVAL: float = 0.6
# Bastion-Ulti "Festung" (siehe FortressDome): Kuppel, an der gegnerische
# Kugeln abprallen. Innen heilen Bastion und Verbündete wie im alten Heilfeld.
const HEAL_FIELD_DURATION: float = 5.0
const HEAL_FIELD_TICK_INTERVAL: float = 0.5
const HEAL_FIELD_TICK_HEAL: float = 8.0
const HEAL_FIELD_TICK_SHIELD: float = 10.0
const BASTION_DOME_RADIUS: float = 140.0
# Dash "Rammbock": wuchtiger Ansturm, Schild voraus. Blockt Kugeln von vorn,
# schiebt Gegner mit und stößt sie am Ende weg. Nicht unverwundbar.
const BASTION_RAM_SPEED: float = 640.0
const BASTION_RAM_DURATION: float = 0.3
const BASTION_RAM_DAMAGE: float = 25.0 # Jochen 2026-11-26: Dash soll spürbar Schaden machen (war 10)
const BASTION_RAM_KNOCKBACK: float = 620.0
const BASTION_RAM_FRONT: float = 48.0
# Fähigkeit "Magnethaken" (siehe MagnetHook).
const BASTION_HOOK_RANGE: float = 440.0
const BASTION_HOOK_SPEED: float = 1250.0
const BASTION_HOOK_PULL_SPEED: float = 1000.0
const BASTION_HOOK_DAMAGE: float = 6.0
const BASTION_HOOK_STUN: float = 0.3
# Phantom. Unsichtbarkeit nach dem Dash "Schattenschritt" und beim Köder;
# FLICKER = so lange ist Phantom nach einem Angriff oder Treffer zu sehen.
const PHANTOM_STEALTH_DASH: float = 0.8
const PHANTOM_STEALTH_DECOY: float = 1.5
const PHANTOM_STEALTH_FLICKER: float = 0.35
# Passiv "Hinterhalt": Mehrschaden aus der Unsichtbarkeit oder in den Rücken.
const PHANTOM_BACKSTAB_BONUS: float = 0.5
# Fähigkeit "Köder" (siehe PhantomDecoy).
const PHANTOM_DECOY_DURATION: float = 3.5
const PHANTOM_DECOY_HP: float = 40.0
# Ulti "Nachtjagd".
const PHANTOM_HUNT_DURATION: float = 6.0
const PHANTOM_HUNT_SPEED_MULT: float = 1.3
const PHANTOM_HUNT_FIRST_HIT_MULT: float = 2.0
# Blutritter (Nahkampf-Vampir, Held "vampire_melee"). Passiv: Blutkugeln
# laden Schild auf, höchstens SHIELD_CAP x Max-HP.
const VAMP_MELEE_ORB_SHIELD: float = 25.0
const VAMP_MELEE_SHIELD_CAP: float = 2.0
# Fähigkeit "Blutbersten": der ganze Schild explodiert, 1 Schaden je Schild.
const VAMP_MELEE_BURST_RADIUS: float = 150.0
const VAMP_MELEE_BURST_DAMAGE_PER_SHIELD: float = 1.0
const VAMP_MELEE_BURST_KNOCKBACK: float = 380.0
# Dash "Blutsturm": legt eine Blutkugel ab und stürmt weiter als normal,
# auch durch Gegner hindurch.
const VAMP_MELEE_DASH_DURATION_MULT: float = 1.4
# Ulti "Blutruf": zieht bis zu MAX_ORBS Kugeln im Radius heran. Trifft eine
# unterwegs einen Gegner, explodiert sie und heilt den Blutritter.
const VAMP_MELEE_ULT_RADIUS: float = 520.0
const VAMP_MELEE_ULT_MAX_ORBS: int = 6
const VAMP_MELEE_ULT_SPEED: float = 620.0
const VAMP_MELEE_ULT_DAMAGE: float = 30.0
const VAMP_MELEE_ULT_HEAL: float = 30.0
const VAMP_MELEE_ULT_HIT_RADIUS: float = 26.0
const VAMP_MELEE_ULT_BLAST_RADIUS: float = 55.0
const VAMP_MELEE_ULT_KNOCKBACK: float = 260.0
# Blutritter-Evolutionen aus den Klassenkarten: Dickes Blut (Kugeln geben
# mehr Schild), Blutspende (Bersten heilt), Blutschneise (Dash schneidet),
# Blutsog (Blutruf zieht mehr Kugeln aus größerem Umkreis).
const VAMPMEVO_THICK_BLOOD_MULT: float = 1.5
const VAMPMEVO_BURST_HEAL: float = 0.3
const VAMPMEVO_DASH_CUT_RADIUS: float = 28.0
const VAMPMEVO_DASH_CUT_DAMAGE_MULT: float = 0.5
const VAMPMEVO_ULT_MAX_ORBS: int = 10
const VAMPMEVO_ULT_RADIUS_MULT: float = 1.4

# Vampire (alle Helden, deren ID mit "vampire" beginnt, siehe
# Global.is_vampire_hero): jeder dritte Angriffstreffer an einem Gegner lässt
# eine Blutkugel fallen (siehe BloodOrb). Fähigkeitsschaden zählt nicht mit.
const VAMPIRE_ORB_HIT_INTERVAL: int = 3
# Fernkampf-Vampir. Passiv "Blutdurst": seine Blutkugeln fallen nicht zu
# Boden, sondern kreisen als Vorrat um ihn (vampire_orbs), höchstens so viele.
const VAMPIRE_ORBIT_MAX: int = 6
# Karten "Blutreserve" und ihre Evolution "Blutkrone": je +3 Plätze im Vorrat.
const VAMPIRE_ORBIT_CARD_ADD: int = 3
const VAMPIRE_ORBIT_RADIUS: float = 26.0
const VAMPIRE_ORBIT_SPEED: float = 2.6
# Fremde Blutkugeln am Boden (z. B. vom Blutritter) füllen den Vorrat; ist er
# voll, heilen sie so viel, wenn der Vampir verletzt ist.
const VAMPIRE_ORB_HEAL: float = 25.0
# Fähigkeit "Blutgeschosse" (RMB): alle kreisenden Kugeln fliegen kurz
# nacheinander als zielsuchende Geschosse (siehe BloodMissile) zum Gegner.
const VAMPIRE_MISSILE_DAMAGE: float = 14.0
const VAMPIRE_MISSILE_RADIUS: float = 34.0
const VAMPIRE_MISSILE_KNOCKBACK: float = 140.0
const VAMPIRE_MISSILE_SPEED: float = 560.0
const VAMPIRE_MISSILE_INTERVAL: float = 0.1
# Jeder Geschoss-Treffer heilt den Vampir so viel.
const VAMPIRE_MISSILE_HEAL: float = 6.0
# Dash "Blutsturm": gibt sofort eine Blutkugel in den Vorrat, stürmt durch
# Gegner, jeder Getroffene verliert etwas Leben.
const VAMPIRE_DASH_HIT_RADIUS: float = 26.0
const VAMPIRE_DASH_DAMAGE: float = 8.0
# Ulti "Fledermausschwarm" (E): Grundschwarm (VAMPIRE_ULT_MIN_BATS, mit
# Fledermauskönig VAMPIRE_KING_MIN_BATS) plus eine zusätzliche Fledermaus pro
# Kugel im Vorrat und pro freier Kugel in Reichweite (siehe VampireBat).
const VAMPIRE_ULT_RANGE: float = 600.0
const VAMPIRE_ULT_MIN_BATS: int = 2
const VAMPIRE_ULT_MAX_BATS: int = 12
# Fledermäuse leben unbegrenzt (bis Rundenende, Tod des Vampirs oder
# Abschuss) und haben feste 10 HP (Jochen 2026-12-04). Damit sich nicht
# endlos viele ansammeln, hat jeder Vampir höchstens VAMPIRE_ULT_MAX_BATS
# gleichzeitig; neue verdrängen die ältesten.
const VAMPIRE_BAT_HP: float = 10.0
const VAMPIRE_BAT_SPEED: float = 270.0
const VAMPIRE_BAT_DAMAGE: float = 8.0
const VAMPIRE_BAT_BITE_INTERVAL: float = 0.7
# Abstand der Fledermäuse, die ohne Blutkugel direkt aus dem Vampir kommen.
const VAMPIRE_BAT_SPAWN_SPREAD: float = 34.0
# Fernkampf-Vampir zieht Blutkugeln aus größerer Nähe an als andere Vampire,
# weil er meist weit weg vom Gegner steht, bei dem die Kugel fällt.
const VAMPIRE_ORB_MAGNET_RADIUS: float = 170.0
# Vampir-Evolutionen aus Klassenkarten: Aderlass (Geschosse heilen mehr), Gerinnung
# (Geschosse verlangsamen), Blutrausch (Kugel jeden 2. Treffer), Rote Flut
# (Dash doppelter Schaden), Fledermauskönig (mehr Fledermäuse, Bisse heilen).
const VAMPIRE_LEECH_HEAL: float = 8.0
const VAMPIRE_CLOT_SLOW: float = 1.2
const VAMPIRE_FRENZY_HIT_INTERVAL: int = 2
const VAMPIRE_STRONG_DASH_MULT: float = 2.0
const VAMPIRE_KING_MIN_BATS: int = 4
const VAMPIRE_KING_BITE_HEAL: float = 0.5

# Zeitschläger. Passiv "Taktschlag": jeder dritte Pendeltreffer verlangsamt.
const ZEIT_PASSIVE_HIT_INTERVAL: int = 3
const ZEIT_PASSIVE_SLOW: float = 0.3
const ZEIT_PASSIVE_SLOW_DURATION: float = 1.5
# Fähigkeit "Zeitblase" (siehe TimeBubble): ortsfeste Kuppel.
const ZEIT_BUBBLE_RADIUS: float = 150.0
const ZEIT_BUBBLE_DURATION: float = 4.0
const ZEIT_BUBBLE_SLOW: float = 0.6
const ZEIT_BUBBLE_BULLET_SCALE: float = 0.25
# Dash "Rückspul": zurück an die Stelle von vor ZEIT_REWIND_SECONDS, der
# Schaden aus dieser Zeit kommt als Leben zurück.
const ZEIT_REWIND_SECONDS: float = 2.0
const ZEIT_REWIND_HEAL_SHARE: float = 1.0
const ZEIT_REWIND_COOLDOWN: float = 6.0
const ZEIT_REWIND_SAMPLE: float = 0.1
# Ulti "Zeitstopp": alle Gegner und ihre Kugeln frieren ein. Eigene Treffer an
# Eingefrorenen stauen sich und schlagen am Ende gesammelt ein.
const ZEIT_STOP_DURATION: float = 2.0
const ZEIT_STOP_DAMAGE_MULT: float = 1.0
# Zeitschläger-Evolutionen aus Klassenkarten: Lange Erinnerung, Zeitriss,
# Reinigung, Zerfall, Eigenzeit, Stundenschlag, Zinseszins.
const ZEITEVO_LONG_REWIND_ADD: float = 1.0
const ZEITEVO_RIFT_RADIUS: float = 100.0
const ZEITEVO_RIFT_DAMAGE: float = 25.0
const ZEITEVO_RIFT_KNOCKBACK: float = 380.0
const ZEITEVO_CLEANSE_SHIELD: float = 20.0
const ZEITEVO_DECAY_DPS: float = 8.0
const ZEITEVO_HASTE_MULT: float = 1.3
const ZEITEVO_FAST_HIT_INTERVAL: int = 2
const ZEITEVO_FAST_SLOW_DURATION: float = 2.5
const ZEITEVO_STOP_AMP: float = 1.5

# --- Flocke (Frost-Magierin): Kältehauch, Gletscherlanze, Schlitterschritt, Blizzard ---
const FLOCKE_ID: String = "flocke"
## Passiv Kältehauch: jeder Treffer verlangsamt so lange (s).
const FLOCKE_PASSIVE_CHILL: float = 0.8
## Jeder n. Schuss ist ein Eissplitter, der einen Gegner durchschlägt.
const FLOCKE_PASSIVE_SHARD_INTERVAL: int = 4
const FLOCKE_SHARD_DAMAGE_MULT: float = 1.2
## Gletscherlanze: gerader Eisstrahl in Zielrichtung, endet in einer Eisnova.
const FLOCKE_LANCE_RANGE: float = 480.0
const FLOCKE_LANCE_WIDTH: float = 16.0
const FLOCKE_LANCE_DAMAGE: float = 26.0
const FLOCKE_LANCE_CHILL: float = 1.6
const FLOCKE_LANCE_NOVA_RADIUS: float = 70.0
# Gezielte Lanze: kürzeste Strahllänge, wenn der Zielpunkt direkt am Eber liegt.
const FLOCKE_LANCE_MIN_RANGE: float = 40.0
## Schlitterschritt: Dash, der eine Eisbahn hinterlässt.
const FLOCKE_SLIDE_ZONE_INTERVAL: float = 0.035
const FLOCKE_SLIDE_ZONE_RADIUS: float = 26.0
const FLOCKE_SLIDE_ZONE_DURATION: float = 3.0
const FLOCKE_SLIDE_CHILL: float = 1.0
## Blizzard: Schneesturm am Zielpunkt.
const FLOCKE_BLIZZARD_RANGE: float = 520.0
const FLOCKE_BLIZZARD_RADIUS: float = 120.0
const FLOCKE_BLIZZARD_DURATION: float = 5.0
const FLOCKE_BLIZZARD_TICK: float = 0.25
const FLOCKE_BLIZZARD_DPS: float = 10.0
const FLOCKE_BLIZZARD_CHILL: float = 0.6
## Wer so lange am Stück im Sturm steht, friert ein.
const FLOCKE_BLIZZARD_FREEZE_AFTER: float = 2.0
const FLOCKE_BLIZZARD_FREEZE: float = 0.8
# Evolutionen aus Klassenkarten (gehören zu den Karten, nicht zum Fingerprint).
const FLOCKEEVO_FAST_SHARD_INTERVAL: int = 3
const FLOCKEEVO_FAN_COUNT: int = 3
const FLOCKEEVO_FAN_ANGLE_DEG: float = 14.0
const FLOCKEEVO_FAN_DAMAGE_SHARE: float = 0.6
const FLOCKEEVO_TRAIL_STEP: float = 44.0

# Fähigkeits-Evolutionen aus den Klassenkarten. Die Werte gelten vor den
# Fähigkeits-Multiplikatoren (ability_damage_mult usw.).
const IGNIS_NAPALM_RADIUS: float = 90.0
const IGNIS_NAPALM_DURATION: float = 3.5
const SPORE_CORROSIVE_INTERVAL: float = 0.8
const SPORE_CORROSIVE_STACKS: int = 3
const SPORE_SYMBIOSIS_HPS: float = 6.0
const NOVA_BINARY_OFFSET: float = 110.0
const BLADE_ECHO_DELAY: float = 0.45
const BLADE_ECHO_DAMAGE_MULT: float = 0.6
const BLADE_BLOODLUST_HEAL: float = 0.35
const BASTION_BULWARK_REDUCTION: float = 0.30
const BASTION_PULSE_RADIUS: float = 130.0
const BASTION_PULSE_DAMAGE: float = 7.0
const BASTION_PULSE_KNOCKBACK: float = 220.0
# Phantom-Evolutionen: Schattenschnitt (Dash trifft), Lähmendes Mal (Köder
# betäubt Angreifer), Sprengköder, Blutspur (Kill gibt Ulti-Zeit zurück).
const PHANTOM_CUT_WIDTH: float = 34.0
const PHANTOM_CUT_DAMAGE_MULT: float = 0.6
const PHANTOM_MARK_STUN: float = 0.7
const PHANTOM_BOMB_RADIUS: float = 120.0
const PHANTOM_BOMB_DAMAGE: float = 15.0 # Sprengköder setzt Doppelgänger voraus (x2) = 30
const PHANTOM_BOMB_KNOCKBACK: float = 420.0
const PHANTOM_BLOOD_REFUND: float = 0.5
# Volt-Evolutionen: Kettenblink und Gewitterspur (Blitzschritt), Entladung
# (Kugelblitz), Schockring (Ende der Überladung).
const VOLTEVO_CHAIN_RADIUS: float = 170.0
const VOLTEVO_BURST_RADIUS: float = 110.0
const VOLTEVO_BURST_DAMAGE: float = 20.0
const VOLTEVO_BURST_STUN: float = 0.6
const VOLTEVO_RING_RADIUS: float = 150.0
const VOLTEVO_RING_DAMAGE: float = 25.0
const VOLTEVO_RING_KNOCKBACK: float = 300.0
const VOLTEVO_RING_FREEZE: float = 1.5
# Ignis-Evolutionen: Zündung (Explosion am Dash-Ende), Komet (ein riesiger
# Einschlag statt vieler), Flächenbrand (Feuer hält länger und ist größer).
const IGNISEVO_DASH_BLAST_RADIUS: float = 95.0
const IGNISEVO_DASH_BLAST_DAMAGE: float = 18.0
const IGNISEVO_DASH_BLAST_KNOCKBACK: float = 420.0
const IGNISEVO_COMET_RADIUS_MULT: float = 2.2
const IGNISEVO_COMET_DAMAGE_SHARE: float = 0.6
const IGNISEVO_COMET_KNOCKBACK: float = 900.0
const IGNISEVO_WILDFIRE_DURATION_MULT: float = 2.0
const IGNISEVO_WILDFIRE_RADIUS_MULT: float = 1.5
# Spore-Evolutionen: Klebsporen (Wolke bremst stark), Sprungpilz (Trampolin
# für Spore), Pandemie (Gift springt über), Verwesung (keine Heilung).
const SPOREEVO_STICKY_FREEZE: float = 1.0
const SPOREEVO_BOUNCE_FORCE: float = -820.0
const SPOREEVO_PANDEMIC_RADIUS: float = 130.0
const SPOREEVO_DECAY_TIME: float = 0.7
# Nova-Evolutionen: Phasenhülle (Kugeln fliegen beim Gleiten durch), Wandschlag,
# Umkehr (abgelenkte Kugeln gehören Nova), Schwarzes Loch (schluckt Kugeln).
const NOVAEVO_PHASE_BULLET_SLOW: float = 0.5
const NOVAEVO_WALLSLAM_DAMAGE: float = 20.0
const NOVAEVO_WALLSLAM_STUN: float = 0.8
const NOVAEVO_BLACKHOLE_RADIUS: float = 70.0
# Druiden-Evolutionen: Fesselranke, Rankenkletterer (Wand lädt den Dash),
# Raserei (Treffer verlängern die Gestalt), Dornenfell (Reflexion).
const DRUIDEVO_VINE_SNARE: float = 0.7
const DRUIDEVO_FRENZY_EXTEND: float = 0.5
const DRUIDEVO_THORN_REFLECT: float = 0.3
# Klinge-Evolutionen: Klingenfluss (Treffer setzt den Dash zurück, einmal pro
# Sperrzeit), Blutung (Treffer bluten und markieren), Fangen.
const KLINGEEVO_RESET_LOCK: float = 4.0
const KLINGEEVO_BLEED_STACKS: int = 4
const KLINGEEVO_BLEED_DAMAGE: float = 4.0
const KLINGEEVO_MARK_TIME: float = 4.0
const KLINGEEVO_MARK_BONUS: float = 0.15
const KLINGEEVO_CATCH_RADIUS: float = 40.0
# Bastion-Evolutionen: Prellbock (Gegner gegen die Wand gerammt = betäubt,
# Bastion bekommt Schild), Kettenschlag (nächster Hammer nach Hakentreffer
# doppelt), Magnetfeld (Haken fängt Kugeln und sammelt Powerups ein).
const BASTIONEVO_RAM_STUN: float = 1.0
const BASTIONEVO_RAM_SHIELD: float = 25.0
const BASTIONEVO_CHAIN_WINDOW: float = 3.0
const BASTIONEVO_CHAIN_MULT: float = 2.0
const BASTIONEVO_MAGNET_RADIUS: float = 55.0
# Druide: Wurzelwall. Eine Rankenwand quer zur Zielrichtung (siehe DruidWall).
# Länge skaliert mit ability_radius_mult ("Größe"), Dauer mit
# ability_duration_mult, Wand-HP mit ability_damage_mult.
const DRUID_WALL_LENGTH: float = 108.0
const DRUID_WALL_THICKNESS: float = 22.0
const DRUID_WALL_DISTANCE: float = 62.0
const DRUID_WALL_DURATION: float = 5.0
const DRUID_WALL_HP: float = 150.0
const DRUID_WALL_MAX_ACTIVE: int = 1
# Erscheinen: Gegner in/an der Wand bekommen Schaden (skaliert mit
# Fähigkeitsschaden-Karten) und werden 3 s um 20 % verlangsamt.
const DRUID_WALL_SPAWN_DAMAGE: float = 20.0
const DRUID_WALL_SPAWN_SLOW_MULT: float = 0.8
const DRUID_WALL_SPAWN_SLOW_TIME: float = 3.0
const DRUID_WALL_SPAWN_REACH: float = 14.0
const DRUID_WALL_SPAWN_KNOCKBACK: float = 220.0
# Seitenansicht: Sucht so weit unter der Wand nach Boden, um sie daraufzustellen.
const DRUID_WALL_FLOOR_SNAP: float = 90.0
# Gezielt platziert (Maus): größte und kleinste Entfernung zum Druiden. Die
# Reichweite skaliert mit ability_range_mult. Eine fast senkrechte Wand rückt
# in der Seitenansicht höchstens so weit nach unten auf den Boden.
const DRUID_WALL_RANGE: float = 240.0
const DRUID_WALL_MIN_DISTANCE: float = 34.0
const DRUID_WALL_TARGET_SNAP: float = 40.0
# Rankennetz: Reichweite der Suche je Richtung (x Wandlänge), Zahl der
# Suchstrahlen, kleinster Winkel zwischen den beiden Ankern, Spanne min/max.
const DRUID_WEB_REACH: float = 1.15
const DRUID_WEB_RAYS: int = 20
const DRUID_WEB_MIN_ANGLE: float = 1.92 # 110 Grad
const DRUID_WEB_MIN_SPAN: float = 40.0
const DRUID_WEB_MAX_SPAN: float = 2.1
# Helden, deren Fähigkeit an einem Zielpunkt landet. Mit der Maus wird der
# Punkt gezielt (siehe tick_ability_aim), Bots und Tastatur-Spieler nutzen
# weiter die feste Entfernung in Zielrichtung.
const TARGETED_ABILITY_HEROES: Array[String] = ["druid", "ignis", "spore", "flocke"]
# Helden, deren Ulti an einem Zielpunkt landet (Taste E halten und loslassen).
const TARGETED_ULT_HEROES: Array[String] = ["ignis", "nova", "flocke"]
# Liegt ein Zielpunkt in festem Gelände, rückt er in diesen Schritten zum
# Spieler zurück (Sofort-Modus und Host-Prüfung).
const ABILITY_TARGET_PULLBACK_STEP: float = 8.0
# Liegt das Ziel in festem Gelände, sucht die Fähigkeit in Ringen um den
# Zeiger die nächste freie Stelle (Abstand der Ringe, größter Suchradius,
# Prüfpunkte pro Ring).
const ABILITY_TARGET_SEARCH_STEP: float = 10.0
const ABILITY_TARGET_SEARCH_RADIUS: float = 180.0
const ABILITY_TARGET_SEARCH_DIRS: int = 16
# Druiden-Passiv "Wurzelkraft": Lebensregeneration pro Sekunde.
# Druide. Dash "Rankenschwung": trifft die Ranke Gelände, zieht sie den
# Druiden dorthin, sonst ein normaler kurzer Dash.
const DRUID_VINE_RANGE: float = 220.0
const DRUID_VINE_PULL_SPEED: float = 950.0
# Ulti "Urkeiler": Verwandlung in einen riesigen Keiler. Linksklick wird zum
# Hauer-Nahkampf (Hammerwerte), der Dash zum Ansturm.
const DRUID_BOAR_DURATION: float = 7.0
const DRUID_BOAR_SCALE: float = 1.6
const DRUID_BOAR_HP_MULT: float = 1.6
const DRUID_BOAR_MELEE_DAMAGE_MULT: float = 1.6
const DRUID_BOAR_SPEED_MULT: float = 1.1
const DRUID_BOAR_CHARGE_DAMAGE: float = 18.0
const DRUID_BOAR_CHARGE_KNOCKBACK: float = 750.0
const DRUID_BOAR_CHARGE_SPEED_MULT: float = 1.35
const DRUID_PASSIVE_REGEN: float = 2.0
# Druiden-Evolutionen (Karten, nicht Teil der Grundfähigkeit).
const DRUID_MAX_WALLS: int = 6
const DRUID_ELEMENT_INTERVAL: float = 0.6
const DRUID_ELEMENT_POISON_STACKS: int = 2
const DRUID_ELEMENT_BURN_STACKS: int = 2
const DRUID_ELEMENT_FREEZE: float = 0.8
const DRUID_ELEMENT_STUN: float = 0.25
const DRUID_LIFEBARK_HPS: float = 12.0
const POISON_TICK_INTERVAL: float = 0.8
const SHIELD_REGEN_PER_SEC: float = 15.0
# Lebensregeneration startet sofort, auch direkt nach einem Treffer. Der Schild
# lädt erst nach SHIELD_REGEN_DELAY ohne Schaden (jeder Schaden aus jeder
# Quelle startet die Wartezeit neu, Bastion: SHIELD_REGEN_DELAY_BASTION).
# Karten ("Schild-Cooldown") können die Pause bis auf SHIELD_REGEN_DELAY_MIN
# verkürzen.
const SHIELD_REGEN_DELAY: float = 5.0
const SHIELD_REGEN_DELAY_BASTION: float = 4.0
const SHIELD_REGEN_DELAY_MIN: float = 0.5
const HP_REGEN_DELAY: float = 0.0

# Nodes
@onready var sprite: PigCharacter = $Sprite2D
var _voxel_sprite: VoxelSprite = null
var _ghost_tex: Texture2D = null
var _ghost_tex_time: int = 0
@onready var weapon_pivot: Node2D = $WeaponPivot
@onready var muzzle: Marker2D = $WeaponPivot/Muzzle
@onready var wand: MagicWand = $WeaponPivot/Wand
@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var ghost_timer: Timer = $GhostTimer

# Core Stats (Derived from Hero + Cards)
var max_health: float = 100.0
var current_health: float = 100.0
var is_dead: bool = false
var max_shield: float = 0.0
var current_shield: float = 0.0
# Prozentuale Schadensreduktion und zurückgeworfener Schadensanteil.
var armor_percent: float = 0.0
var damage_reflect_percent: float = 0.0
var reflect_low_hp_bonus: float = 0.0
var reflect_heal_percent: float = 0.0
var move_speed: float = 300.0
var jump_force: float = -470.0
var gravity_mult: float = 1.0
# Sturmwind: seitliche Drift in px/s, vom Host gesetzt.
var wind_push: float = 0.0
var max_jumps: int = 1
var jumps_remaining: int = 1

# Bullet Stats
var bullet_damage: float = 22.0
var bullet_speed: float = 650.0
var bullet_size: float = 1.0
var projectile_gravity_mult: float = 1.0
var knockback_mult: float = 1.0
var knockback_timer: float = 0.0
var fire_rate_cooldown: float = 0.22
var fire_timer: float = 0.0
var max_ammo: int = 3
var current_ammo: int = 3
var reload_time: float = 1.2
var reload_timer: float = 0.0
var is_reloading: bool = false
var bounces: int = 0
var homing: float = 0.0
var explosion_radius: float = 0.0
var poison_stacks: int = 0
var freeze_duration: float = 0.0
var lifesteal_percent: float = 0.0
var multishot: int = 0
var spread_angle: float = 0.0
var piercing: int = 0
var kamikaze: bool = false
var ricochet_bonus: float = 0.0
# Seltene Karten mit ungewöhnlichen Effekten (Jochen 2026-12-07).
const SECOND_WIND_INVULN: float = 1.0
const STONE_FORM_THRESHOLD: float = 0.3
const STONE_FORM_DURATION: float = 2.0
const DASH_BUBBLE_RADIUS: float = 110.0
const DASH_BUBBLE_DURATION: float = 1.5
const DASH_STUN_RADIUS: float = 34.0
const SPIN_UP_STEP: float = 0.2
const SPIN_UP_GRACE: float = 0.35
const SPIN_UP_MAX_RATE_MULT: float = 0.5
const SPIN_UP_SPREAD_DEG: float = 8.0
const BULLET_MIRROR_RADIUS: float = 46.0
const BULLET_MIRROR_COOLDOWN: float = 1.5
const REFLECT_AOE_RADIUS: float = 180.0
const REFLECT_AOE_SHARE: float = 0.5
var second_wind: bool = false
var _second_wind_used: bool = false
var dash_time_bubble: bool = false
var dash_stun: float = 0.0
var _dash_stunned: Array = []
var spin_up_fire: bool = false
var _spin_level: float = 0.0
var _spin_last_shot_ms: int = -100000
var impact_breaks_tiles: bool = false
var bullet_mirror: bool = false
var _bullet_mirror_timer: float = 0.0
var stone_form: bool = false
var _stone_form_used: bool = false
var reflect_aoe: bool = false
var melee_wall_slam: float = 0.0
# Abpraller-Ausbaukarten (Gummiwand, Splitterkugeln, Gummipuffer).
var border_bounce: bool = false
var bounce_split: bool = false
var self_damage_reduction: float = 0.0

# Dash
var dash_speed: float = 750.0
var dash_duration: float = 0.22
var dash_cooldown: float = 1.8
var dash_cooldown_timer: float = 0.0
var is_dashing: bool = false
var dash_timer: float = 0.0
var dash_dir: Vector2 = Vector2.ZERO
# Ladungen des Helden-Dashs (Volt: 2). Die Abklingzeit lädt eine nach der anderen.
var dash_charges_max: int = 1
var dash_charges: int = 1
var is_invulnerable: bool = false

# Hauptangriff: Nahkampfhelden schlagen mit Linksklick, statt zu schießen.
var is_melee: bool = false

# Ulti (Taste E). Die Abklingzeit läuft über Rundenwechsel weiter und liegt
# deshalb zusätzlich in Global.player_ult_timers.
var ult_name: String = ""
var ult_max_cooldown: float = 0.0
var ult_timer: float = 0.0
var ult_duration_mult: float = 1.0
# Volt "Überladung": Restzeit.
var overcharge_timer: float = 0.0
# Phantom: Unsichtbarkeit (Dash, Köder, Nachtjagd). Der Flicker-Timer macht
# ihn nach Angriffen und Treffern kurz sichtbar.
var stealth_timer: float = 0.0
var stealth_flicker_timer: float = 0.0
var hunt_timer: float = 0.0
var hunt_first_hit: bool = false
var active_decoy: PhantomDecoy = null
var active_orb: BallLightning = null
# Vampire: Angriffstreffer bis zur nächsten Blutkugel und Gegner, die der
# laufende Dash schon getroffen hat.
var vampire_hit_count: int = 0
# Fernkampf-Vampir: Blutkugeln im Vorrat, die um ihn kreisen (Snapshot "vorbs").
var vampire_orbs: int = 0
var flocke_shot_count: int = 0           # Flocke: zählt Schüsse für den Eissplitter
var _flocke_slide_timer: float = 0.0     # Flocke: Abstand der Eisbahn-Zonen im Dash
var _vampire_dash_hits: Array = []
var _vampire_dash_ghosted: Array = []
# Stärke des Helden-Dashs aus Karten (Spurdauer, Wolkengröße, Reichweite …).
var dash_effect_mult: float = 1.0
# Ulti-Karten der Klassen: zusätzlich zu den allgemeinen Fähigkeitswerten.
var ult_damage_mult: float = 1.0
var ult_radius_mult: float = 1.0
var ult_count_add: int = 0
# Geschwindigkeit des laufenden Dashs (Rammbock, Rankenzug, Ansturm weichen ab).
var _dash_speed_now: float = 750.0
var _dash_kind: String = ""
var _dash_start: Vector2 = Vector2.ZERO
var _dash_hit: Array = []
var _dash_target: Vector2 = Vector2.ZERO
var _dash_exceptions: Array = []
# Nova "Phasengleiten".
var glide_timer: float = 0.0
# Spore "Seuchennebel", Bastion "Festung", Klinge "Bumerang", Bastion "Haken".
var active_fog: PlagueFog = null
var active_dome: FortressDome = null
var active_boomerang: BladeBoomerang = null
var active_hook: MagnetHook = null
# Klinge: Treffer in Folge, Klingensturm, Sperre von "Klingenfluss".
var klinge_combo: int = 0
var klinge_combo_timer: float = 0.0
var blade_storm_timer: float = 0.0
var blade_storm_tick: float = 0.0
var klinge_reset_lock: float = 0.0
# Markierung durch Klinges "Blutung": Wer sie gesetzt hat, macht mehr Schaden.
var mark_timer: float = 0.0
var mark_source: Player = null
# Bastion "Kettenschlag": nächster Hammerschlag macht doppelten Schaden.
var chain_hit_timer: float = 0.0
# Druide "Urkeiler".
var boar_timer: float = 0.0
var _boar_hp_bonus: float = 0.0
var _boar_saved: Dictionary = {}
var _body_scale: float = BASE_CHARACTER_SCALE
# Wandschlag (Nova) und Prellbock (Bastion): Schaden bzw. Schild beim Aufprall.
var wall_slam_damage: float = 0.0
var wall_slam_source: Player = null
var wall_slam_shield: float = 0.0
# Verwesung (Spore-Ulti): keine Heilung und kein Schildaufbau.
var heal_block_timer: float = 0.0
# Zeitschläger: Treffer bis zum nächsten Taktschlag, Verlauf für Rückspul,
# laufender Zeitstopp (als Verursacher) und Zeitzustände als Opfer.
var zeit_hit_count: int = 0
var _zeit_hist: Array = []          # [{pos, z}] alle ZEIT_REWIND_SAMPLE s, neueste zuletzt
var _zeit_hist_timer: float = 0.0
var _zeit_damage_log: Array = []    # [[Zeitpunkt, Schaden]] für die Rückspul-Heilung
var _zeit_clock: float = 0.0
var _zeit_ghost: Node2D = null
var zeit_stop_timer: float = 0.0
var _zeit_stop_victims: Array = []
var time_frozen_timer: float = 0.0
var time_frozen_by: Player = null
var _time_frozen_damage: float = 0.0
var _time_frozen_knockback: Vector2 = Vector2.ZERO
var _stun_before_freeze: float = 0.0
var time_slow_timer: float = 0.0
var time_slow_mult: float = 1.0
var time_haste_timer: float = 0.0
var time_haste_mult: float = 1.0

# Ability
var ability_name: String = ""
var ability_max_cooldown: float = 6.0
var ability_timer: float = 0.0
var shield_dome_node: BarrierDome = null

# --- Standard-Block (Taste Q), fÃƒÂ¼r alle Spieler gleich ---
# Kurzer Schutz: verhindert Schaden vollstÃƒÂ¤ndig und reflektiert Projektile.
const BLOCK_BASE_DURATION: float = 0.5
const BLOCK_BASE_COOLDOWN: float = 4.0
var is_blocking: bool = false
var block_timer: float = 0.0
var block_duration: float = BLOCK_BASE_DURATION
var block_cooldown: float = BLOCK_BASE_COOLDOWN
var block_cooldown_timer: float = 0.0
# true während Gift-/Brandticks (lösen "Barriere automatisch" nicht aus).
var _in_dot_tick: bool = false
# Die Barriere hält nur eine begrenzte Zahl an Treffern aus und zerbricht
# danach. Treffer derselben Quelle kurz hintereinander (Schrotsalve,
# Rakete + Explosion) zählen als einer; Kleinstschaden (Gift-Ticks) zählt nicht.
const BLOCK_BASE_HITS: int = 2
const BLOCK_HIT_MERGE_MS: int = 60
const BLOCK_HIT_MIN_DAMAGE: float = 3.0
var block_max_hits: int = BLOCK_BASE_HITS
var block_hits_left: int = BLOCK_BASE_HITS
var _block_last_hit_ms: int = -1000
var _block_last_hit_source: int = 0 # instance id
# Client: Barriere ist laut Host zerbrochen, Kugel nicht wieder zeigen,
# bis der Snapshot is_blocking = false meldet.
var _barrier_broken_hold: bool = false
var block_reflect_damage_add: float = 0.0
var block_knockback_radius: float = 0.0
var block_knockback_force: float = 0.0
var block_bomb: bool = false
var block_bomb_damage: float = 0.0
var block_heal_zone: bool = false
var block_reflect: bool = true
var block_heal_pos: Vector2 = Vector2.ZERO
var block_heal_timer: float = 0.0
var block_heal_tick: float = 0.0
var block_cd_display_tenths: int = -1
# Minenleger: jeder Block lässt eine Mine fallen (siehe BlockMine).
const BLOCK_MINE_BASE_DAMAGE: float = 50.0
const BLOCK_MINE_BASE_RADIUS_TILES: float = 2.0
const BLOCK_MINE_TILE: float = 36.0
const BLOCK_MINE_MAX_ACTIVE: int = 8
var block_mine: bool = false
var block_mine_damage: float = BLOCK_MINE_BASE_DAMAGE
var block_mine_radius: float = BLOCK_MINE_BASE_RADIUS_TILES * BLOCK_MINE_TILE
var block_mine_instant: bool = false

# --- Nahkampfwaffe (Taste E) ---
# Werte kommen aus Global.MELEE_WEAPON_DATA, gewählt im Charakter-Tab.
const MELEE_SWING_SCRIPT = preload("res://scripts/melee_swing_effect.gd")
# Ungefährer Körperradius; die Reichweite zählt ab dem Rand beider Eber.
const MELEE_BODY_RADIUS: float = 11.0
# Halbe Breite des Lötkolben-Stichs.
const MELEE_THRUST_HALF_WIDTH: float = 16.0
# Ungefährer Radius des Piñata-Lamas (Kollision 28×34) für Nahkampftreffer.
const PINATA_HIT_RADIUS: float = 16.0
# Leichter Aufwärtsanteil, damit getroffene Eber abheben statt zu rutschen.
const MELEE_KNOCKBACK_LIFT: float = 0.25
# So lange nach einem Hammertreffer zählt ein Wandaufprall als Betäubung.
const MELEE_WALL_STUN_WINDOW: float = 0.45
var melee_weapon: String = "iron"
var _melee_swing_visual_until_ms: int = 0
var melee_cooldown: float = 1.0
var melee_cooldown_timer: float = 0.0
# Zähler + Richtung des letzten Schlags; Clients spielen die Animation ab,
# sobald sich der Zähler im Snapshot erhöht.
var melee_swing_seq: int = 0
var melee_swing_dir: Vector2 = Vector2.RIGHT
var _last_net_melee_seq: int = -1
# Spieler-Effekte, die der Host an Clients schicken darf (siehe _net_player_fx).
const NET_PLAYER_FX: Array[String] = ["_flash_hit", "_heal_flash", "_flash_powerup", "_pulse_block_shield"]
const HEAL_FLASH_NET_GAP: float = 0.15
# Treffer-Partikel (FxParticles): eine Zahl, die _flash_hit online als
# zusätzliches pfx-Argument mitbekommt. Bits 0-2 Element, dazu Schild-, DoT-
# und Leer-Bit. Rein optisch.
const FxParticles := preload("res://scripts/fx/fx_particles.gd")
const HIT_FX_FIRE: int = 1
const HIT_FX_FROST: int = 2
const HIT_FX_POISON: int = 3
const HIT_FX_SHOCK: int = 4
const HIT_FX_ELEMENT_MASK: int = 7
const HIT_FX_SHIELD: int = 8
const HIT_FX_DOT: int = 16
const HIT_FX_QUIET: int = 32
const HIT_FX_ELEMENT_KINDS: Array[String] = ["", "hit_fire", "hit_frost", "hit_poison", "hit_shock"]
## Ab dieser Trefferstärke (0,35..1) kommt der weiße Würfel-Blitz dazu.
const HIT_FX_BIG_STRENGTH: float = 0.85
var _last_heal_flash_net_ms: int = -100000
# Client: Funken des Raketensprungs etwa im Physik-Takt des Hosts.
var _net_spark_timer: float = 0.0
var melee_wall_stun_timer: float = 0.0
var melee_wall_stun_duration: float = 0.0
# Nahkampf-Kartenwerte (in apply_stats aus den Karten summiert).
const MELEE_ECHO_DELAY: float = 0.28
const MELEE_ECHO_POWER: float = 0.6
const MELEE_EXECUTE_THRESHOLD: float = 0.35
const MELEE_CHAIN_RADIUS: float = 220.0
const MELEE_CHAIN_DAMAGE_MULT: float = 0.5
# Reichweite des Schuss-Kettenblitzes auf Horden-Gegner (Eber-Gegner: unbegrenzt).
const HORDE_CHAIN_RADIUS: float = 260.0
const MELEE_OBJECT_SLACK: float = 18.0

# Stellvertreter für hit_crate/hit_barrel, die ein Projektil mit shooter,
# velocity und damage erwarten.
class MeleeHitProxy extends Node2D:
	var shooter = null
	var velocity: Vector2 = Vector2.ZERO
	var damage: float = 0.0
var melee_damage_mult: float = 1.0
# Während true zählt verursachter Schaden als Fähigkeitsschaden (Statistik).
var dealing_ability_damage: bool = false
# Folgeschaden (Explosionen, Kettenblitz, Element-Reaktionen, Flächen, Minen,
# Rückschaden): zählt nicht als Angriffstreffer, z. B. für die Blutkugeln der
# Vampire. Sonst lässt ein Treffer in eine Gegnergruppe viele Kugeln fallen.
var dealing_side_damage: bool = false
var melee_range_bonus: float = 0.0
# Faktor auf die gesamte Reichweite (Map-Modifier Brawl), nicht aus Karten.
var melee_range_mult: float = 1.0
var melee_knockback_mult: float = 1.0
var melee_arc_bonus: float = 0.0
var melee_freeze: float = 0.0
var melee_poison_stacks: int = 0
var melee_stun: float = 0.0
var melee_burn_stacks: int = 0
var melee_lifesteal: float = 0.0
var melee_wall_stun_bonus: float = 0.0
var melee_execute_bonus: float = 0.0
var melee_chain_lightning: bool = false
# Kettenblitz (allgemeine Karte) bei Nahkampfhelden: ohne weiteren
# Gegner springt der Blitz wie beim Schuss auf das getroffene Ziel zurück (1-gegen-1).
var melee_chain_return: bool = false
var melee_echo: bool = false
var melee_parry: bool = false
var melee_echo_timer: float = 0.0
var melee_echo_dir: Vector2 = Vector2.RIGHT

# Rocket Leap (Ignis)
var is_leaping: bool = false
var leap_timer: float = 0.0
var leap_dir: Vector2 = Vector2.ZERO

# ZusÃƒÂ¤tzliche FÃƒÂ¤higkeits-ZustÃƒÂ¤nde fÃƒÂ¼r die neuen Klassen.
var ability_invuln_timer: float = 0.0            # Klinge (Klingensturm) / Phantom (Schattensprung)
var heal_field_timer: float = 0.0                # Bastion
var heal_field_tick: float = 0.0                 # Bastion
var gravity_wells: Array = []                    # Nova: aktive SingularitÃƒÂ¤ten
# Fähigkeits-Karten: Multiplikatoren und freigeschaltete Evolutionen.
var ability_damage_mult: float = 1.0
## Horden-Modus: Faktor aus dem Waffenschaden, der in ability_damage_mult
## steckt (HordeDefs.ability_weapon_scale). Sonst 1.0.
var ability_weapon_scale: float = 1.0
var ability_radius_mult: float = 1.0
var ability_duration_mult: float = 1.0
var ability_range_mult: float = 1.0
var ability_evolutions: Array[String] = []
# Zielvorschau (Taste halten) und Zielpunkt des laufenden use_ability()-Aufrufs.
var ability_aiming: bool = false
var _ability_aim_preview: AbilityAimPreview = null
var ult_aiming: bool = false
var _ult_aim_preview: AbilityAimPreview = null
var _cast_target: Vector2 = Vector2.ZERO
var _cast_has_target: bool = false
var heal_field_pos: Vector2 = Vector2.ZERO       # Bastion: Ort des Heilfelds
var blade_echo_timer: float = 0.0                # Klinge: verzögerter Echowirbel
var druid_max_walls: int = 1                     # Druide: gleichzeitige Wände
var spore_max_shrooms: int = 3                   # Spore: gleichzeitige Giftpilze

# Status Effects
var poison_ticks_left: int = 0
var poison_tick_timer: float = 0.0
var poison_damage_per_tick: float = 4.0
var freeze_timer: float = 0.0
var stun_timer: float = 0.0
# Kampf-Betäubung (Blitz, Haken, Wandschlag ...): danach kurz immun, damit
# Dauerblitz keinen Stun-Lock erzeugt. Scheintod/Zeitstopp zählen nicht.
var stun_immunity_timer: float = 0.0
var _combat_stun_active: bool = false
var _combat_stun_len: float = 0.0
var _combat_stun_elapsed: float = 0.0
# Online: Restdauer der Betäubung für die Schockfunken (Snapshot "stn").
var net_stun_visual: float = 0.0
var _stun_sparks: Node2D = null
# Wurzelwall-Verlangsamung: Restdauer der Ranken an den Füßen (nur Optik,
# die Bremse selbst läuft über apply_time_slow). Online per Snapshot "vsn".
var vine_snare_timer: float = 0.0
var _vine_snare: Node2D = null
var burn_ticks_left: int = 0
var burn_tick_timer: float = 0.0
var burn_damage_per_tick: float = 5.0 # selbst verursachter Brandschaden pro Tick
var burn_taken_per_tick: float = 5.0 # erlittener Brandschaden pro Tick
var shield_regen_timer: float = 0.0
var shield_regen_mult: float = 1.0
var shield_regen_delay: float = SHIELD_REGEN_DELAY
var hp_regen: float = 0.0
var hp_regen_always: float = 0.0
var hp_regen_timer: float = 0.0

# --- Temporäre Powerup-Effekte aus Kisten und Random-Spawns ---
var powerup_invuln_timer: float = 0.0
var powerup_damage_timer: float = 0.0
var powerup_damage_mult: float = 1.0
var powerup_rapid_fire_timer: float = 0.0
# Auto-Angriff: kürzere Nahkampf-Abklingzeit, schlägt selbst nach Gegnern in Reichweite.
const POWERUP_AUTO_ATTACK_DURATION: float = 8.0
const POWERUP_AUTO_ATTACK_COOLDOWN_MULT: float = 0.5
# Fernkämpfer haben keinen Nahkampf; ihr Feuerintervall wird stattdessen kürzer.
const POWERUP_AUTO_ATTACK_FIRE_MULT: float = 0.65
var powerup_auto_attack_timer: float = 0.0
# Multishot: jeder Schuss feuert zusätzlich zwei Projektile im Fächer.
const POWERUP_MULTISHOT_DURATION: float = 8.0
const POWERUP_MULTISHOT_EXTRA: int = 2
const POWERUP_MULTISHOT_SPREAD_DEG: float = 20.0
var powerup_multishot_timer: float = 0.0
# Turbo (nur aus Powerup-Kisten im Wettrennen): schneller laufen.
const POWERUP_TURBO_DURATION: float = 4.0
const POWERUP_TURBO_SPEED_MULT: float = 1.45
var powerup_turbo_timer: float = 0.0
# Booster-Feld der Arena (ArenaBoostPads): kurzer Schub in Pfeilrichtung.
# Klingt über die Dauer von BOOST_PAD_SPEED_MULT auf 1 ab.
const BOOST_PAD_DURATION: float = 1.1
const BOOST_PAD_SPEED_MULT: float = 1.9
var boost_pad_timer: float = 0.0
var boost_pad_dir: Vector2 = Vector2.ZERO
# Unsterblichkeit: Wer innerhalb des Fensters stirbt, liegt kurz am Boden
# (unverwundbar, ohne Steuerung) und steht dann mit halbem Leben wieder auf.
# Wird beim tödlichen Treffer verbraucht.
const POWERUP_UNDYING_WINDOW: float = 10.0
const POWERUP_REVIVE_DELAY: float = 2.0
# Betäubungen wirken auf Eber kürzer (alle Quellen) und sind gedeckelt.
const STUN_DURATION_MULT: float = 0.6
const STUN_MAX: float = 0.8
# Immunität nach einer Kampf-Betäubung: 1,5 x ihre Länge, 0,5 bis 1,0 s.
const STUN_IMMUNITY_FACTOR: float = 1.5
const STUN_IMMUNITY_MIN: float = 0.5
const STUN_IMMUNITY_MAX: float = 1.0
const POWERUP_REVIVE_HEALTH_PERCENT: float = 0.5
const POWERUP_REVIVE_INVULN: float = 1.0
var powerup_undying_timer: float = 0.0
var revive_timer: float = 0.0 # >0 = liegt gerade am Boden und wird wiederbelebt
# Martyrium-Schockwelle (Karte "kamikaze"): Beim K.O. lädt sich die Figur
# MARTYR_DELAY Sekunden sichtbar auf und explodiert dann. Gegner können in der
# Zeit noch ein Stück weglaufen oder dashen. Der Tod (died) kommt erst nach
# der Explosion, damit Kill-Credit und Doppel-KO wie bisher funktionieren.
const MARTYR_DELAY: float = 0.6
const MARTYR_RADIUS: float = 250.0
## Schaden in Anteilen der Max-HP des Kartenbesitzers, nach Zone (je ein
## Drittel des Radius): Zentrum, Mitte, außen (Jochen 2026-12-04).
const MARTYR_ZONE_DAMAGE: Array[float] = [0.75, 0.50, 0.25]
const MARTYR_KNOCKBACK: float = 750.0
const MARTYR_CHARGE_SCRIPT := preload("res://scripts/martyr_charge.gd")
var martyr_timer: float = 0.0 # >0 = lädt gerade die Schockwelle auf
var _martyr_dies: bool = false
var _martyr_exploded: bool = false
var _martyr_fx: Node2D = null
# Rache: 100 % Dornenschaden über die normale Schadensreflexion (über dem Kartendeckel).
const POWERUP_REVENGE_DURATION: float = 5.0
const POWERUP_REVENGE_REFLECT: float = 1.0
var powerup_revenge_timer: float = 0.0
# Unsichtbar: Gegner sehen den Charakter (samt Lebensleiste) nicht mehr.
# Schüsse und Effekte bleiben sichtbar. Online sieht das eigene Team ihn
# schwach, am geteilten Bildschirm gegen menschliche Gegner nur ganz schwach.
const POWERUP_INVISIBLE_DURATION: float = 6.0
const INVISIBLE_ALLY_ALPHA: float = 0.35
const INVISIBLE_SHARED_SCREEN_ALPHA: float = 0.1
# Gebüsch/Rauch (LevelBush): wer drinsteht, ist für Gegner draußen weg.
const LevelBushScript := preload("res://scripts/level/level_bush.gd")
# So lange verrät ein Angriff aus dem Gebüsch heraus den Schützen.
const BUSH_REVEAL_TIME: float = 1.0
# Deckkraft für Betrachter, die hineinsehen dürfen (man selbst, Mitspieler,
# Gegner im selben Gebüsch): halb durchsichtig = "ich bin versteckt".
const BUSH_SEEN_ALPHA: float = 0.6
var current_bush: Node = null
var bush_reveal_timer: float = 0.0
const INVISIBLE_FADE_TIME: float = 0.5 # am Ende langsam wieder einblenden
const STEALTH_FADE_TIME: float = 0.25
var powerup_invisible_timer: float = 0.0
# Powerup-Karten: Wirkung (Dauer bzw. Heilmenge) und zusätzliche Sammelreichweite in px.
const POWERUP_PICKUP_TILE: float = 36.0
var powerup_strength_mult: float = 1.0
var powerup_pickup_range: float = 0.0
# Sternen-Schimmer wie bei Mario: Solange ein Powerup läuft, blinkt der Körper
# in dessen Farbe. Mehrere Effekte wechseln sich ab. Läuft über self_modulate
# (zusammen mit dem Gift-Grün), damit Treffer-/Heilblitze (modulate) und
# Teamfarben unangetastet bleiben.
const POWERUP_GLOW_COLORS: Dictionary = {
	"invulnerability": Color(0.45, 0.78, 1.0, 1.0),
	"damage": Color(1.0, 0.45, 0.25, 1.0),
	"rapid_fire": Color(1.0, 0.86, 0.3, 1.0),
	"auto_attack": Color(0.85, 0.45, 1.0, 1.0),
	"multishot": Color(0.3, 1.0, 0.85, 1.0),
	"turbo": Color(0.3, 0.95, 1.0, 1.0),
	"undying": Color(1.0, 0.96, 0.62, 1.0),
	"revenge": Color(0.95, 0.12, 0.3, 1.0),
	"invisible": Color(0.72, 0.74, 0.9, 1.0),
	"overcharge": Color(1.0, 0.95, 0.3, 1.0),
}
const POWERUP_GLOW_SLOT_TIME: float = 0.28 # Sekunden pro Farbe bei mehreren Effekten
const POWERUP_GLOW_PULSE_HZ: float = 7.0
const POWERUP_GLOW_BOOST: float = 1.6 # >1 lässt die Farbe leuchten statt nur einzufärben
const POWERUP_GLOW_ENDING_TIME: float = 1.0 # letzte Sekunde: hektisches An/Aus-Flackern
var _powerup_glow_time: float = 0.0
var _powerup_glow_active: bool = false
var _powerup_aura_back: Node2D = null
var _powerup_aura_front: Node2D = null

# Letzte Schadensquelle für Kill-Credit. Der Timer verhindert, dass ein lange
# zurückliegender Treffer einen späteren Umgebungstod gutschreibt.
var last_damage_source: Player = null
var last_damage_timer: float = 0.0
# Killfeed: Ursache des nächsten take_damage-Aufrufs (von Gefahrenquellen über
# damage_with_cause gesetzt) und des letzten Treffers, der Schaden machte.
var pending_damage_cause: String = ""
var last_hit_cause: String = ""
# Treffer-Optik: Element des nächsten take_damage-Aufrufs (HIT_FX_*), von
# bullet.gd vor dem Treffer gesetzt. Rein optisch.
var pending_hit_element: int = 0
# Wer Gift bzw. Brand zuletzt verursacht hat (Slot, 0 = unbekannt). Nur für die
# Schadens-Statistik, Kill-Credit und Reaktionen bleiben unberührt.
var _poison_credit_slot: int = 0
var _burn_credit_slot: int = 0
# Trefferverlauf für Killfeed-Tooltip und Kill-Log (nur Host/offline):
# {ms, src, cause, dmg, raw, hp, sh}. Hält HIT_LOG_WINDOW_MS / HIT_LOG_MAX.
var hit_log: Array = []
const HIT_LOG_WINDOW_MS: int = 8000
const HIT_LOG_MAX: int = 16

# Countdown: Eingaben sind erst nach dem Start-Countdown erlaubt.
var control_enabled: bool = true

## Steuerung nur während einer laufenden Runde. Nach Rundenende (Draft,
## Win-Screen, Statistik) wird nicht mehr geschossen, gelaufen oder gezaubert;
## online sperrt der Host damit auch die zuletzt gemeldete Remote-Eingabe.
static func round_controls_open() -> bool:
	return Global.current_state == Global.GameState.PLAYING

func can_control() -> bool:
	return control_enabled and round_controls_open()

# --- Talentbaum-Effekte ---
var tower_enabled: bool = false
var tower_auto_spawn: bool = false
var tower_follow: bool = false
var tower_max_health: float = Companion.BASE_MAX_HEALTH
var tower_fire_rate_mult: float = 1.0
var tower_spawn_timer: float = 5.0
var towers: Array[Companion] = []

var poison_impact_cloud: bool = false
# --- Element-System ---
var elements: Array[String] = []
var element_combos: Array[String] = []
var chill_damage_bonus: float = 0.0
var chill_strength: float = 0.0 # zusätzliche Verlangsamung, die dieser Spieler verursacht
var frost_nova_shards: bool = false
var frost_trail_haste: bool = false
var chill_on_melee_hit: float = 0.0
# Erlittene Verlangsamung: Tempo-Faktor der aktuell stärksten Kälte (0.6 = 60 %).
var freeze_speed_mult: float = FREEZE_SPEED_MULT
var _on_own_ice: bool = false
var poison_trail: bool = false
var poison_trail_timer: float = 0.0

var lightning_shot: bool = false
var chain_lightning: bool = false
# Sprünge des Kettenblitzes (1 + Kettenreaktion).
var chain_jumps: int = 1
var lightning_zone: bool = false

var frost_nova: bool = false
var frost_trail: bool = false
var frost_trail_timer: float = 0.0

var cluster_bomblets: bool = false

var fire_shot: bool = false
var fire_impact_zone: bool = false
var fire_trail: bool = false
var fire_zone_radius_mult: float = 1.0 # Feuersturm-Fusion B: größere Feuerflächen
var fire_trail_timer: float = 0.0
var afterburner_timer: float = 0.0               # Ignis: Feuerspur beim Dash

var drone_count: int = 0
var drone_guardian: bool = false
var blocker_drone_count: int = 0
var blocker_drone_heal: bool = false
var drones: Array[Companion] = []

# EisflÃƒÂ¤chen: Quellen werden gezÃƒÂ¤hlt, damit angrenzende Eis-Tiles kein Flackern
# verursachen. Bewegungsbeschleunigung und Reibung werden auf Eis reduziert.
var ice_sources: Dictionary = {}
var on_ice: bool = false
# Tiefschnee und externe Booster werden getrennt gezählt/verarbeitet, damit
# mehrere überlappende Sensorflächen keinen Zustand vorzeitig beenden.
var deep_snow_sources: Dictionary = {}
var on_deep_snow: bool = false
var speed_boost_timer: float = 0.0
var speed_boost_direction: float = 0.0
var speed_boost_speed: float = 0.0

# Opponent reference for AI / Homing
var opponent: Player = null
var aim_direction: Vector2 = Vector2.RIGHT

# Laufender Treffer-Blitz; wird bei schnellen Folge-Treffern neu gestartet,
# damit sich mehrere Tweens nicht gegenseitig überlagern.
var _hit_flash_tween: Tween = null
# Rundenstart-Intro: Portal, Auftauch-Animation und anschließendes Aufblinken.
var _spawn_intro_tween: Tween = null
var _poison_bubbles: PoisonBubbleEffect = null

# --- Netzwerk ---
# Replica: wird auf dem Client nur aus Snapshots dargestellt, keine eigene Physik.
var is_replica: bool = false
## Nachbildung im Kill-Replay: Gebüsch und Unsichtbarkeit nur halb
## durchsichtig, damit man die Aktion sieht.
var replay_view: bool = false
# Remote: wird auf dem Host von der Eingabe des Clients gesteuert.
var is_remote: bool = false
var net_target_pos: Vector2 = Vector2.ZERO
# Letzter bekannter Snapshot-Lebenswert, um auf Clients ebenfalls eine
# Trefferanimation auszulösen, wenn die HP sinken.
var _last_network_health: float = -1.0
# Arena-Modus (Draufsicht): Höhe über dem Boden in Pixeln, Steig-/Fall-
# geschwindigkeit und ob die Figur steht. Siehe scripts/arena/arena_motion.gd.
var arena_z: float = 0.0
var arena_vz: float = 0.0
var arena_grounded: bool = true

var remote_input: Dictionary = {
	"move_x": 0.0,
	"move_y": 0.0,
	"jump": false,
	"jump_release": false,
	"shoot": false,
	"dash": false,
	"ability": false,
	"block": false,
	"reload": false,
	"ult": false,
	"drop": false,
	"aim": Vector2.RIGHT,
	# Zielpunkt der Fähigkeit (Vector2) oder null für die feste Entfernung.
	"ability_target": null,
	"ult_target": null,
}
# Einweg-Stege, durch die die Figur gerade hindurchfällt (Kollisionsausnahme).
var _drop_through_bodies: Array = []
var _drop_through_timer: float = 0.0

var bullet_scene = preload("res://scenes/player/bullet.tscn")
const PORTAL_SPAWN_EFFECT_SCRIPT = preload("res://scripts/portal_spawn_effect.gd")
const POISON_BUBBLE_EFFECT_SCRIPT = preload("res://scripts/poison_bubbles.gd")
const POWERUP_AURA_SCRIPT = preload("res://scripts/powerup_aura.gd")
const STUN_SPARKS_SCRIPT = preload("res://scripts/stun_sparks.gd")
const VINE_SNARE_SCRIPT = preload("res://scripts/vine_snare_fx.gd")

func _ready() -> void:
	ghost_timer.timeout.connect(_spawn_ghost_trail)
	
	# Schildwabe fÃƒÂ¼r den universellen Block.
	shield_dome_node = BarrierDome.new()
	add_child(shield_dome_node)

	_poison_bubbles = POISON_BUBBLE_EFFECT_SCRIPT.new()
	add_child(_poison_bubbles)

	# Powerup-Auren: Energieaura hinter dem Körper (erstes Kind = wird zuerst
	# gezeichnet), Blase/Heiligenschein/Stacheln davor.
	_powerup_aura_back = POWERUP_AURA_SCRIPT.new()
	add_child(_powerup_aura_back)
	move_child(_powerup_aura_back, 0)
	_powerup_aura_front = POWERUP_AURA_SCRIPT.new()
	_powerup_aura_front.set("front", true)
	add_child(_powerup_aura_front)
	_stun_sparks = STUN_SPARKS_SCRIPT.new()
	_stun_sparks.set("player", self)
	add_child(_stun_sparks)
	_vine_snare = VINE_SNARE_SCRIPT.new()
	_vine_snare.set("player", self)
	add_child(_vine_snare)
	
	if not Global.pig_appearance_changed.is_connected(_on_pig_appearance_changed):
		Global.pig_appearance_changed.connect(_on_pig_appearance_changed)

	apply_stats()
	
	if ArenaMode.active:
		_setup_arena_body()
	else:
		# Schatten auf dem Boden (Seitenansicht); die Arena hat eigene.
		var ground_shadow := GroundShadow.new()
		ground_shadow.body = self
		add_child(ground_shadow)
		_setup_voxel_body()

	if is_replica:
		collision_layer = 0
		collision_mask = 0
		set_physics_process(false)
		sprite.use_parent_floor_state = false

## Arena: schwebende Bewegung (kein Boden in 2D), 2D-Schwein und -Stab
## ausblenden. Das Voxel-Schwein zeichnet ArenaView3D.
func _setup_arena_body() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	wall_min_slide_angle = 0.0
	sprite.visible = false
	wand.visible = false
	arena_z = 0.0
	arena_vz = 0.0
	arena_grounded = true
	if not is_replica:
		ArenaMotion.update_masks(self)

## Seitenansicht: Voxel-Eber statt gezeichnetem 2D-Schwein. Das 2D-Schwein
## bleibt als Knoten (Position, Skalierung, Tönung, Staub), zeichnet aber die
## Figur nicht mehr; der Lötkolben steckt im Voxel-Arm.
func _setup_voxel_body() -> void:
	if sprite == null or _voxel_sprite != null:
		return
	sprite.voxel_mode = true
	sprite.queue_redraw()
	_voxel_sprite = VoxelSprite.new()
	_voxel_sprite.player = self
	sprite.add_child(_voxel_sprite)
	if wand != null:
		wand.self_modulate = Color(1, 1, 1, 0)

func _process(delta: float) -> void:
	_update_object_plane(delta)
	_update_bush_state(delta)
	_update_powerup_glow(delta)
	_update_powerup_aura()
	_update_stun_sparks(delta)
	_update_vine_snare(delta)
	_sync_barrier_dome()
	_update_body_alpha()
	_update_motion_fx(delta)
	if not is_replica or not visible:
		return
	if global_position.distance_to(net_target_pos) > 250.0:
		global_position = net_target_pos
	else:
		global_position = global_position.lerp(net_target_pos, clampf(20.0 * delta, 0.0, 1.0))
	if is_leaping:
		_net_spark_timer -= delta
		if _net_spark_timer <= 0.0:
			_net_spark_timer = 1.0 / 60.0
			_spawn_fire_sparks()

## Seitenansicht: Die Figur wird wie Kisten und Fässer mitten auf der
## Plattform gezeichnet (LevelDepth.OBJECT_FRONT), nicht an der Vorderkante.
## Neue Kinder (Effekte) kommen dazu, deshalb regelmäßig nachziehen.
var _plane_timer: float = 0.0
func _update_object_plane(delta: float) -> void:
	if ArenaMode.active:
		return
	_plane_timer -= delta
	if _plane_timer > 0.0:
		return
	_plane_timer = 0.25
	LevelDepth.to_object_plane(self)

func apply_stats() -> void:
	var hero_id: String = Global.get_player_hero_id(player_index)
	var hero: HeroData = Global.get_hero(hero_id)
	var card_list: Array = Global.get_player_cards(player_index)
	
	_apply_pig_appearance()
	
	ability_name = hero.ability_name
	ability_max_cooldown = hero.ability_cooldown
	is_melee = hero.is_melee()
	ult_name = hero.ult_name
	
	# Basis-HP: Der Lobby-Prozent-Faktor skaliert den Heldenwert, damit die
	# Klassenunterschiede (z. B. Bastion 125 vs. Volt 85) erhalten bleiben.
	var base_hp: int = Global.get_effective_base_hp(hero)
	var base_shield = hero.base_shield
	var hp_mult = 1.0
	var hp_flat = 0
	var spd_mult = 1.0
	var jmp_mult = 1.0
	var grav_mult = 1.0
	var extra_jumps_total = hero.extra_jumps
	
	var dmg_mult = 1.0
	var b_spd_mult = 1.0
	var b_size_mult = 1.0
	var b_grav_mult = 1.0
	var kb_mult = 1.0
	var fr_mult = 1.0
	var ammo_add = 0
	var dash_cd_mult = 1.0
	var ability_cd_mult = 1.0
	var reload_mult = 1.0
	var shield_regen_stack = 1.0
	var shield_delay_add = 0.0
	var hp_regen_total = 0.0
	var hp_regen_always_total = 0.0
	var armor_total = 0.0
	var damage_reflect_total = 0.0
	var reflect_low_hp_total = 0.0
	var reflect_heal_total = 0.0

	# Block-Modifikatoren aus Karten.
	var block_dur_add = 0.0
	var block_cd_mult = 1.0
	var block_hits_add := 0
	var block_kb_radius = 0.0
	var block_kb_force = 0.0
	var block_bomb_enabled = false
	var block_bomb_dmg = 0.0
	var block_heal_enabled = false
	var block_reflect_dmg_add = 0.0
	var mine_enabled := false
	var mine_dmg_add := 0.0
	var mine_radius_tiles_add := 0.0
	var mine_instant_enabled := false
	var chill_bonus_total := 0.0
	var chill_strength_total := 0.0
	var nova_shards := false
	var trail_haste := false
	var chill_melee_total := 0.0
	var m_dmg_mult := 1.0
	var m_range_add := 0.0
	var m_cd_mult := 1.0
	var m_kb_mult := 1.0
	var m_arc_add := 0.0
	var m_freeze := 0.0
	var m_poison := 0
	var m_stun := 0.0
	var m_burn := 0
	var m_lifesteal := 0.0
	var m_wall_stun := 0.0
	var m_execute := 0.0
	var m_chain := false
	var m_chain_return := false
	var m_echo := false
	var m_parry := false
	var size_mult = BASE_CHARACTER_SCALE
	var poison_dmg_mult = 1.0
	var fire_dmg_mult := 1.0
	var fire_radius_mult := 1.0
	var tower_health_add = 0
	var tower_fire_rate_mult_stack = 1.0
	var ab_dmg_mult = 1.0
	var ab_radius_mult = 1.0
	var ab_duration_mult = 1.0
	var ab_range_mult = 1.0
	var wall_add := 0
	var pw_strength_add := 0.0
	var pw_range_tiles := 0.0
	var ult_cd_mult := 1.0
	var ult_dur_mult := 1.0
	var ult_dmg_mult := 1.0
	var ult_rad_mult := 1.0
	var ult_cnt_add := 0
	var dash_eff_mult := 1.0
	var dash_charges_add := 0
	ability_evolutions.clear()
	
	bounces = 0
	homing = 0.0
	explosion_radius = 0.0
	poison_stacks = 2 if hero.id == "spore" else 0
	freeze_duration = 0.0
	lifesteal_percent = 0.0
	multishot = 0
	spread_angle = 0.0
	piercing = 0
	kamikaze = false
	second_wind = false
	dash_time_bubble = false
	dash_stun = 0.0
	spin_up_fire = false
	impact_breaks_tiles = false
	bullet_mirror = false
	stone_form = false
	reflect_aoe = false
	melee_wall_slam = 0.0
	ricochet_bonus = 0.0
	border_bounce = false
	bounce_split = false
	self_damage_reduction = 0.0
	knockback_timer = 0.0
	speed_boost_timer = 0.0
	speed_boost_direction = 0.0
	speed_boost_speed = 0.0

	# Talentbaum-Flags zurÃƒÂ¼cksetzen
	tower_enabled = false
	tower_auto_spawn = false
	tower_follow = false
	poison_impact_cloud = false
	poison_trail = false
	lightning_shot = false
	chain_lightning = false
	chain_jumps = 1
	lightning_zone = false
	frost_nova = false
	frost_trail = false
	cluster_bomblets = false
	fire_shot = false
	fire_impact_zone = false
	fire_trail = false
	drone_count = 0
	drone_guardian = false
	blocker_drone_count = 0
	blocker_drone_heal = false
	
	# Stack Cards
	for c in card_list:
		hp_mult *= c.max_hp_mult
		hp_flat += c.max_hp_flat
		spd_mult *= c.move_speed_mult
		jmp_mult *= c.jump_force_mult
		grav_mult *= c.gravity_mult
		dmg_mult *= c.damage_mult
		b_spd_mult *= c.bullet_speed_mult
		b_size_mult *= c.bullet_size_mult
		b_grav_mult *= c.projectile_gravity_mult
		kb_mult *= c.knockback_mult
		fr_mult *= c.fire_rate_mult
		ammo_add += c.max_ammo_add
		reload_mult *= c.reload_speed_mult
		dash_cd_mult *= c.dash_cooldown_mult
		ability_cd_mult *= c.ability_cooldown_mult
		ab_dmg_mult *= c.ability_damage_mult
		ab_radius_mult *= c.ability_radius_mult
		ab_duration_mult *= c.ability_duration_mult
		ab_range_mult *= c.ability_range_mult
		wall_add += c.wall_count_add
		ult_cd_mult *= c.ult_cooldown_mult
		ult_dur_mult *= c.ult_duration_mult
		ult_dmg_mult *= c.ult_damage_mult
		ult_rad_mult *= c.ult_radius_mult
		ult_cnt_add += c.ult_count_add
		dash_eff_mult *= c.dash_effect_mult
		dash_charges_add += c.dash_charges_add
		if not c.ability_evolution.is_empty() and not ability_evolutions.has(c.ability_evolution):
			ability_evolutions.append(c.ability_evolution)
		shield_regen_stack *= c.shield_regen_mult
		shield_delay_add += c.shield_regen_delay_add
		extra_jumps_total += c.extra_jumps_add

		# Standard-Block verbessern.
		block_dur_add += c.block_duration_add
		block_cd_mult *= c.block_cooldown_mult
		block_hits_add += c.block_hits_add
		block_kb_radius += c.block_knockback_radius_add
		block_kb_force += c.block_knockback_force_add
		block_reflect_dmg_add += c.block_reflect_damage_add
		if c.block_bomb:
			block_bomb_enabled = true
		block_bomb_dmg = maxf(block_bomb_dmg, c.block_bomb_damage)
		if c.block_heal_zone:
			block_heal_enabled = true
		if c.block_mine:
			mine_enabled = true
		mine_dmg_add += c.mine_damage_add
		mine_radius_tiles_add += c.mine_radius_add
		if c.mine_instant:
			mine_instant_enabled = true
		m_dmg_mult *= c.melee_damage_mult
		m_range_add += c.melee_range_add
		m_cd_mult *= c.melee_cooldown_mult
		m_kb_mult *= c.melee_knockback_mult
		m_arc_add += c.melee_arc_add
		m_freeze += c.melee_freeze_add
		m_poison += c.melee_poison_stacks_add
		m_stun += c.melee_stun_add
		m_burn += c.melee_burn_stacks_add
		m_lifesteal += c.melee_lifesteal_add
		m_wall_stun += c.melee_wall_stun_add
		m_execute += c.melee_execute_bonus_add
		m_chain = m_chain or c.melee_chain_lightning
		m_echo = m_echo or c.melee_echo
		m_parry = m_parry or c.melee_parry
		base_shield += c.shield_max_add
		hp_regen_total += c.hp_regen_add
		hp_regen_always_total += c.hp_regen_always_add
		armor_total += c.armor_percent_add
		damage_reflect_total += c.damage_reflect_percent_add
		reflect_low_hp_total += c.reflect_low_hp_bonus_add
		reflect_heal_total += c.reflect_heal_percent_add
		bounces += c.bounces_add
		homing += c.homing_strength_add
		explosion_radius += c.explosion_radius_add
		poison_stacks += c.poison_stacks_add
		poison_dmg_mult *= c.poison_damage_mult
		fire_dmg_mult *= c.fire_damage_mult
		fire_radius_mult *= c.fire_zone_radius_mult
		freeze_duration += c.freeze_duration_add
		chill_bonus_total += c.chill_damage_bonus_add
		chill_strength_total += c.chill_strength_add
		nova_shards = nova_shards or c.frost_nova_shards
		trail_haste = trail_haste or c.frost_trail_haste
		chill_melee_total += c.chill_on_melee_hit_add
		lifesteal_percent += c.lifesteal_percent_add
		multishot += c.multishot_add
		spread_angle += c.spread_angle_deg
		piercing += c.piercing_add
		size_mult *= c.body_size_mult
		size_mult *= 1.0 + c.giant_growth
		if c.kamikaze:
			kamikaze = true
		second_wind = second_wind or c.second_wind
		dash_time_bubble = dash_time_bubble or c.dash_time_bubble
		dash_stun += c.dash_stun_add
		spin_up_fire = spin_up_fire or c.spin_up_fire
		impact_breaks_tiles = impact_breaks_tiles or c.impact_breaks_tiles
		bullet_mirror = bullet_mirror or c.bullet_mirror
		stone_form = stone_form or c.stone_form
		reflect_aoe = reflect_aoe or c.reflect_aoe
		melee_wall_slam += c.melee_wall_slam_add
		if c.id == "ricochet_frenzy":
			ricochet_bonus += 0.20
		border_bounce = border_bounce or c.border_bounce
		bounce_split = bounce_split or c.bounce_split
		self_damage_reduction += c.self_damage_reduction_add
		pw_strength_add += c.powerup_strength_add
		pw_range_tiles += c.powerup_pickup_range_add

		# Talentbaum-Effekte
		if c.tower_enabled:
			tower_enabled = true
		if c.tower_auto_spawn:
			tower_auto_spawn = true
		if c.tower_follow:
			tower_follow = true
		tower_health_add += c.tower_max_health_add
		tower_fire_rate_mult_stack *= c.tower_fire_rate_mult
		if c.poison_impact_cloud:
			poison_impact_cloud = true
		if c.poison_trail:
			poison_trail = true
		if c.lightning_shot:
			lightning_shot = true
		if c.chain_lightning:
			chain_lightning = true
		chain_jumps += c.chain_jumps_add
		if c.lightning_zone:
			lightning_zone = true
		if c.frost_nova:
			frost_nova = true
		if c.frost_trail:
			frost_trail = true
		if c.cluster_bomblets:
			cluster_bomblets = true
		if c.fire_shot:
			fire_shot = true
		if c.fire_impact_zone:
			fire_impact_zone = true
		if c.fire_trail:
			fire_trail = true
		drone_count += c.drone_count_add
		if c.drone_guardian:
			drone_guardian = true
		blocker_drone_count += c.blocker_drone_count_add
		if c.blocker_drone_heal:
			blocker_drone_heal = true
	
	# Lobby-Handicap skaliert die fertigen Leben (Held + Karten).
	max_health = maxf(1.0, (base_hp + hp_flat) * hp_mult * Global.get_hp_handicap_mult(player_index))
	current_health = max_health
	armor_percent = clampf(armor_total, 0.0, MAX_ARMOR_PERCENT)
	damage_reflect_percent = clampf(damage_reflect_total, 0.0, MAX_DAMAGE_REFLECT_PERCENT)
	reflect_low_hp_bonus = maxf(0.0, reflect_low_hp_total)
	reflect_heal_percent = clampf(reflect_heal_total, 0.0, MAX_REFLECT_HEAL_PERCENT)
	tower_max_health = Companion.BASE_MAX_HEALTH + float(tower_health_add)
	tower_fire_rate_mult = maxf(0.25, tower_fire_rate_mult_stack)
	max_shield = base_shield
	current_shield = max_shield
	move_speed = hero.base_speed * spd_mult
	jump_force = hero.base_jump_force * jmp_mult
	gravity_mult = grav_mult
	max_jumps = 1 + extra_jumps_total
	jumps_remaining = max_jumps
	
	bullet_damage = Global.base_damage * dmg_mult
	bullet_speed = 650.0 * b_spd_mult
	bullet_size = 1.0 * b_size_mult
	projectile_gravity_mult = maxf(0.0, b_grav_mult)
	knockback_mult = maxf(0.1, kb_mult)
	fire_rate_cooldown = maxf(0.08, hero.base_fire_rate_cooldown * fr_mult)
	max_ammo = maxi(1, hero.base_ammo + ammo_add)
	current_ammo = max_ammo
	var base_dash_cd := ZEIT_REWIND_COOLDOWN if hero.id == "zeitschlaeger" else 1.8
	dash_cooldown = maxf(0.5, base_dash_cd * dash_cd_mult)
	dash_charges_max = clampi(hero.dash_charges + dash_charges_add, 1, 4)
	dash_charges = dash_charges_max
	dash_cooldown_timer = 0.0
	ability_max_cooldown = maxf(1.0, hero.ability_cooldown * ability_cd_mult)
	# Ulti: eigene Karten wirken voll, allgemeine Fähigkeits-Abklingzeit nur halb.
	ult_max_cooldown = 0.0
	if hero.has_ult():
		ult_max_cooldown = maxf(8.0, hero.ult_cooldown * ult_cd_mult * (1.0 - (1.0 - ability_cd_mult) * 0.5))
	ult_duration_mult = clampf(ult_dur_mult, 0.5, 2.5)
	ult_damage_mult = clampf(ult_dmg_mult, 0.25, 4.0)
	ult_radius_mult = clampf(ult_rad_mult, 0.5, 2.5)
	ult_count_add = clampi(ult_cnt_add, 0, 6)
	dash_effect_mult = clampf(dash_eff_mult, 0.5, 3.0)
	_load_ult_timer()
	_reset_kit_state()
	overcharge_timer = 0.0
	stealth_timer = 0.0
	stealth_flicker_timer = 0.0
	bush_reveal_timer = 0.0
	hunt_timer = 0.0
	hunt_first_hit = false
	vampire_hit_count = 0
	vampire_orbs = 0
	_vampire_dash_hits.clear()
	_vampire_dash_ghost(false)
	_reset_time_state()
	# Horden-Modus: Fähigkeiten wachsen anteilig mit dem Waffenschaden mit.
	ability_weapon_scale = HordeDefs.ability_weapon_scale(hero.id, dmg_mult) if Global.is_horde_mode() else 1.0
	ability_damage_mult = clampf(ab_dmg_mult, 0.25, 4.0) * ability_weapon_scale
	ability_radius_mult = clampf(ab_radius_mult, 0.5, 2.5)
	ability_duration_mult = clampf(ab_duration_mult, 0.5, 3.0)
	ability_range_mult = clampf(ab_range_mult, 0.5, 2.5)
	druid_max_walls = clampi(DRUID_WALL_MAX_ACTIVE + wall_add, 1, DRUID_MAX_WALLS)
	spore_max_shrooms = clampi(SPORE_SHROOM_MAX + wall_add, 1, 6)
	powerup_strength_mult = 1.0 + clampf(pw_strength_add, 0.0, 3.0)
	powerup_pickup_range = clampf(pw_range_tiles, 0.0, 10.0) * POWERUP_PICKUP_TILE
	blade_echo_timer = 0.0
	reload_time = hero.base_reload_time / maxf(0.1, reload_mult)
	shield_regen_mult = shield_regen_stack
	shield_regen_delay = maxf(SHIELD_REGEN_DELAY_MIN, base_shield_regen_delay(hero.id) + shield_delay_add)
	shield_regen_timer = 0.0
	# Bastion-Passive "Aurora": doppelte Schild-Regeneration.
	if hero.id == "bastion":
		shield_regen_mult *= 2.0
	hp_regen = hp_regen_total
	# Druiden-Passive "Wurzelkraft": ständige Lebensregeneration.
	if hero.id == "druid":
		hp_regen += DRUID_PASSIVE_REGEN
	# Flocke-Passiv "Kältehauch": jeder Schuss verlangsamt.
	flocke_shot_count = 0
	if hero.id == FLOCKE_ID:
		freeze_duration = maxf(freeze_duration, FLOCKE_PASSIVE_CHILL)
	hp_regen_always = hp_regen_always_total

	# Universeller Block: Basiswerte plus Kartenboni. Dauer und Cooldown sind
	# gedeckelt, damit gestapelte Block-Karten nicht zu dauerhafter ImmunitÃƒÂ¤t fÃƒÂ¼hren.
	block_duration = clampf(BLOCK_BASE_DURATION + block_dur_add, 0.2, 1.5)
	block_cooldown = maxf(2.5, BLOCK_BASE_COOLDOWN * block_cd_mult)
	block_max_hits = clampi(BLOCK_BASE_HITS + block_hits_add, 1, 8)
	block_hits_left = block_max_hits
	block_reflect_damage_add = block_reflect_dmg_add
	block_knockback_radius = block_kb_radius
	block_knockback_force = block_kb_force
	block_bomb = block_bomb_enabled
	block_bomb_damage = block_bomb_dmg if block_bomb_dmg > 0.0 else 30.0
	block_heal_zone = block_heal_enabled
	block_mine = mine_enabled
	block_mine_damage = BLOCK_MINE_BASE_DAMAGE + mine_dmg_add
	block_mine_radius = (BLOCK_MINE_BASE_RADIUS_TILES + mine_radius_tiles_add) * BLOCK_MINE_TILE
	block_mine_instant = mine_instant_enabled
	# Der Standard-Block reflektiert immer Projektile.
	block_reflect = true
	is_blocking = false
	block_timer = 0.0
	block_cooldown_timer = 0.0
	block_heal_timer = 0.0
	if shield_dome_node:
		shield_dome_node.hide_dome(true)
	var melee_data := Global.get_melee_weapon_data(Global.get_melee_weapon(player_index))
	melee_weapon = Global.get_melee_weapon(player_index)
	if is_melee:
		# Nahkampfhelden: Die allgemeinen Angriffskarten wirken auf die Schläge.
		# Schaden und Feuerrate zählen für die Waffe, Elementkarten für Treffer.
		m_dmg_mult *= hero.melee_damage_mult * dmg_mult
		m_cd_mult *= hero.melee_cooldown_mult * fr_mult
		m_poison += poison_stacks
		m_freeze += freeze_duration
		m_lifesteal += lifesteal_percent
		if fire_shot:
			m_burn += 3
		if lightning_shot:
			m_stun += 0.1
		m_chain = m_chain or chain_lightning
		m_chain_return = chain_lightning
	# Gedeckelt, damit gestapelte Karten den Nahkampf nicht zum Dauerfeuer machen.
	melee_cooldown = maxf(0.3, float(melee_data["cooldown"]) * m_cd_mult)
	melee_cooldown_timer = 0.0
	melee_wall_stun_timer = 0.0
	melee_damage_mult = m_dmg_mult
	melee_range_bonus = clampf(m_range_add, 0.0, 3.0)
	# Heldeneigene Reichweite (Bastion +50 %); Modifier multiplizieren danach.
	melee_range_mult = hero.melee_range_mult if is_melee else 1.0
	melee_knockback_mult = m_kb_mult
	melee_arc_bonus = clampf(m_arc_add, 0.0, 180.0)
	melee_freeze = minf(m_freeze, 3.0)
	melee_poison_stacks = m_poison
	melee_stun = minf(m_stun, 1.0)
	melee_burn_stacks = m_burn
	melee_lifesteal = clampf(m_lifesteal, 0.0, 0.6)
	melee_wall_stun_bonus = minf(m_wall_stun, 1.5)
	melee_execute_bonus = m_execute
	melee_chain_lightning = m_chain
	melee_chain_return = m_chain_return
	melee_echo = m_echo
	melee_parry = m_parry
	melee_echo_timer = 0.0
	# Element-System: Elemente und Kombination aus Held + Karten (auf allen
	# Rechnern gleich). Frost-Karten (Element-System 2026-11-25).
	elements = Global.get_player_elements(player_index)
	element_combos = ElementSystem.combos_of(elements)
	chill_damage_bonus = chill_bonus_total
	chill_strength = clampf(chill_strength_total, 0.0, 0.3)
	frost_nova_shards = nova_shards
	frost_trail_haste = trail_haste
	chill_on_melee_hit = chill_melee_total
	hp_regen_timer = 0.0
	powerup_invuln_timer = 0.0
	powerup_damage_timer = 0.0
	powerup_damage_mult = 1.0
	powerup_rapid_fire_timer = 0.0
	powerup_auto_attack_timer = 0.0
	powerup_multishot_timer = 0.0
	powerup_turbo_timer = 0.0
	boost_pad_timer = 0.0
	boost_pad_dir = Vector2.ZERO
	powerup_undying_timer = 0.0
	powerup_revenge_timer = 0.0
	powerup_invisible_timer = 0.0
	revive_timer = 0.0
	_set_revive_visual(false)
	martyr_timer = 0.0
	_martyr_dies = false
	_martyr_exploded = false
	_stop_martyr_visual()
	_second_wind_used = false
	_stone_form_used = false
	_spin_level = 0.0
	_bullet_mirror_timer = 0.0
	poison_damage_per_tick = 4.0 * poison_dmg_mult
	burn_damage_per_tick = 5.0 * fire_dmg_mult
	fire_zone_radius_mult = fire_radius_mult

	tower_spawn_timer = 5.0
	poison_trail_timer = 0.0
	frost_trail_timer = 0.0
	fire_trail_timer = 0.0
	
	_body_scale = size_mult
	_set_body_scale(size_mult)

	_clear_drones()
	_spawn_drones()
	
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	emit_signal("ammo_changed", current_ammo, max_ammo)
	emit_signal("ability_cooldown_updated", 0.0, ability_max_cooldown)
	emit_signal("block_state_changed", false, 0.0, block_cooldown)

func _physics_process(delta: float) -> void:
	# Zeitstopp eines Zeitschlägers: alles steht, auch die eigenen Timer.
	if time_frozen_timer > 0.0 and not is_replica:
		_tick_time_frozen(delta)
		return
	_handle_timers(delta)
	_update_drop_through(delta)
	
	# Rocket Leap state (Ignis)
	if is_leaping:
		leap_timer -= delta
		velocity = leap_dir * ROCKET_LEAP_SPEED
		_spawn_fire_sparks()
		var coll = move_and_collide(velocity * delta)
		if coll or leap_timer <= 0.0:
			is_leaping = false
			is_invulnerable = _has_temporary_invulnerability()
			_trigger_rocket_impact()
		return
	
	# Nova "Phasengleiten": schwebt ohne Schwerkraft, die Laufrichtung lenkt.
	if glide_timer > 0.0:
		_glide_step(delta)
		return

	if is_dashing:
		velocity = dash_dir * _dash_speed_now
		move_and_slide()
		if not is_replica:
			_dash_tick()
		return
	
	if bullet_mirror and not is_replica and not is_blocking:
		_mirror_bullets(delta)

	# Universeller Block: Schildwabe anzeigen und Projektile reflektieren.
	if is_blocking and shield_dome_node:
		if block_reflect:
			for b in get_tree().get_nodes_in_group("bullet"):
				if not is_blocking:
					break # Barriere ist an einem Treffer zerbrochen
				if is_instance_valid(b) and b.shooter != self and global_position.distance_to(b.global_position) < 60.0:
					if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
						continue
					# Abgewehrte Kugeln zählen als Treffer auf die Barriere.
					_barrier_absorb_hit(b.global_position, b.shooter if is_instance_valid(b.shooter) else null, b.damage)
					b.shooter = self
					b.target_enemy = _homing_target()
					b.velocity = -b.velocity * 1.3
					# Konterblitz-Karte: reflektierte Projektile werden stÃƒÂ¤rker.
					b.damage *= 1.0 + block_reflect_damage_add
					b.modulate = Color(0.75, 0.5, 1.0)
					_fx("sound", {"snd": ["bounce", 0.3, 3.0]})
	
	# Gravity & Movement
	# Seitenansicht: Bodenhaftung über kleine Hügel-Rampen hinweg (bergab nicht
	# abheben). Beim Springen greift sie nicht (Godot schnappt nur ohne
	# Aufwärtsbewegung). Draufsicht/Schwerelos: Standard.
	floor_snap_length = 1.0 if ArenaMode.active or LevelGenerator.zero_g else 8.0
	# Gravity & Movement
	if ArenaMode.active:
		ArenaMotion.vertical_step(self, delta)
	elif LevelGenerator.zero_g:
		SpaceMotion.step(self, delta)
	elif not is_on_floor():
		var grav := GRAVITY * gravity_mult
		# Wall sliding
		if is_on_wall() and velocity.y > 0 and (Input.is_action_pressed(_act("left")) or Input.is_action_pressed(_act("right"))):
			velocity.y = minf(velocity.y + (grav * 0.4) * delta, 150.0)
		else:
			velocity.y += grav * delta
	else:
		jumps_remaining = max_jumps
	
	# Input Handling. WÃƒÂ¤hrend des Start-Countdowns oder eines BetÃƒÂ¤ubungs-Effekts
	# werden keine Bewegungs-/Angriffseingaben verarbeitet.
	if can_control() and stun_timer <= 0.0:
		if is_remote and not is_bot:
			_handle_remote_input(delta)
		elif not is_bot:
			# Offenes Optionsmenü (online läuft die Runde weiter): keine Eingaben.
			if GameSettings.gameplay_input_blocked:
				_apply_disabled_input()
			else:
				_handle_player_input(delta)
	else:
		_apply_disabled_input()
		remote_input.jump = false
		remote_input.jump_release = false
		remote_input.dash = false
		remote_input.ability = false
		remote_input.block = false
		remote_input.shoot = false
		remote_input.reload = false
		remote_input.ult = false
		remote_input.drop = false
	
	# Wind als Versatz nur für diese Bewegung, damit die Lauf-Bremse ihn nicht
	# sofort wegdämpft. Gegen den Wind läuft man langsamer, mit ihm schneller.
	if wind_push != 0.0:
		var own_x := velocity.x
		velocity.x += wind_push
		move_and_slide()
		if is_on_wall():
			velocity.x = 0.0
		else:
			velocity.x = own_x
	else:
		move_and_slide()
	_check_melee_wall_stun()
	
	# Aim pivot rotation
	weapon_pivot.rotation = aim_direction.angle()
	if abs(weapon_pivot.rotation) > PI / 2.0:
		wand.set_flip_v(true)
		sprite.flip_h = true
	else:
		wand.set_flip_v(false)
		sprite.flip_h = false

## Düsen-Eingabe für den Schubstoß (lokal: Tasten, online/Bot: letzte Eingabe).
func _space_input() -> Vector2:
	if is_remote and not is_bot:
		return Vector2(float(remote_input.move_x), float(remote_input.move_y))
	if is_bot:
		return velocity.normalized()
	return ArenaMotion.input_vector(self)

func _act(suffix: String) -> String:
	return "p1_" + suffix if player_index == 1 else "p2_" + suffix

func _knockback_control_scale() -> float:
	return KNOCKBACK_CONTROL_SCALE if knockback_timer > 0.0 else 1.0

func _current_ground_speed() -> float:
	var current_spd := move_speed
	if overcharge_timer > 0.0:
		current_spd *= VOLT_OVERCHARGE_SPEED_MULT
	if hunt_timer > 0.0:
		current_spd *= PHANTOM_HUNT_SPEED_MULT
	if boar_timer > 0.0:
		current_spd *= DRUID_BOAR_SPEED_MULT
	if freeze_timer > 0.0:
		current_spd *= freeze_speed_mult
	if _on_own_ice:
		current_spd *= GLACIER_SKIN_SPEED_MULT
	if time_slow_timer > 0.0:
		current_spd *= time_slow_mult
	if time_haste_timer > 0.0:
		current_spd *= time_haste_mult
	if on_deep_snow:
		current_spd *= DEEP_SNOW_SPEED_MULT
	if powerup_turbo_timer > 0.0:
		current_spd *= POWERUP_TURBO_SPEED_MULT
	if boost_pad_timer > 0.0:
		current_spd *= lerpf(1.0, BOOST_PAD_SPEED_MULT, clampf(boost_pad_timer / BOOST_PAD_DURATION, 0.0, 1.0))
	return current_spd

# Gemeinsame horizontale Bewegung für lokale Spieler, Remote-Eingaben und die
# Eingabesperre. Booster überstimmen für ihre kurze Dauer die normale Steuerung.
func _apply_horizontal_movement(input_x: float) -> void:
	if speed_boost_timer > 0.0 and speed_boost_speed > 0.0:
		velocity.x = speed_boost_direction * speed_boost_speed
		return
	var current_spd := _current_ground_speed()
	var accel_factor := 0.06 if on_ice else 0.25
	var decel_factor := 0.015 if on_ice else 0.2
	var kb_control := _knockback_control_scale()
	if input_x != 0.0:
		velocity.x = move_toward(velocity.x, input_x * current_spd, current_spd * accel_factor * kb_control)
	else:
		velocity.x = move_toward(velocity.x, 0.0, current_spd * decel_factor * kb_control)

func _apply_disabled_input() -> void:
	if ArenaMode.active:
		ArenaMotion.apply_planar(self, Vector2.ZERO)
		return
	if LevelGenerator.zero_g:
		SpaceMotion.apply_thrust(self, Vector2.ZERO, get_physics_process_delta_time())
		return
	_apply_horizontal_movement(0.0)

func _handle_player_input(_delta: float) -> void:
	# Move X – auf Eis wird deutlich langsamer beschleunigt und gebremst,
	# Tiefschnee senkt zusätzlich die maximale Geschwindigkeit.
	var input_x = Input.get_axis(_act("left"), _act("right"))
	if ArenaMode.active:
		ArenaMotion.apply_planar(self, ArenaMotion.input_vector(self))
	elif LevelGenerator.zero_g:
		SpaceMotion.apply_thrust(self, ArenaMotion.input_vector(self), _delta)
	else:
		_apply_horizontal_movement(input_x)
	
	# Jump
	if Input.is_action_just_pressed(_act("jump")):
		jump()

	# Runter: durch einen Einweg-Steg fallen (in der Arena ist "runter" Laufen).
	if Input.is_action_just_pressed(_act("down")) and not ArenaMode.active:
		drop_through()
	
	# Cut jump short on release
	if Input.is_action_just_released(_act("jump")):
		if ArenaMode.active:
			ArenaMotion.cut_jump(self)
		elif velocity.y < 0 and not LevelGenerator.zero_g:
			velocity.y *= 0.5
	
	# Aim
	if player_index == 1:
		aim_direction = (get_global_mouse_position() - global_position).normalized()
	else:
		# P2 keyboard aim fallback
		var aim_x = Input.get_axis("p2_left", "p2_right")
		var aim_y = Input.get_axis("p2_up", "p2_down")
		if Vector2(aim_x, aim_y).length_squared() > 0.1:
			aim_direction = Vector2(aim_x, aim_y).normalized()
	
	# Dash
	if Input.is_action_just_pressed(_act("dash")):
		dash()
	
	# Hauptangriff: Schuss oder Nahkampf, je nach Held.
	if Input.is_action_pressed(_act("shoot")):
		attack()
	
	# Standard-Block (Q) Ã¢â‚¬â€œ fÃƒÂ¼r alle Spieler gleich.
	if Input.is_action_just_pressed(_act("block")):
		start_block()

	# Manuelles Nachladen (P1: R, P2: L).
	if Input.is_action_just_pressed(_act("reload")):
		manual_reload()

	# Ulti (P1: E, P2: K).
	if player_index == 1 and has_targeted_ult():
		var ult_point = tick_ult_aim(true)
		if ult_point is Vector2:
			use_ultimate(ult_point)
	elif Input.is_action_just_pressed(_act("ult")):
		use_ultimate()

	# KlassenfÃƒÂ¤higkeit (Rechtsklick / E / F).
	if player_index == 1 and has_targeted_ability():
		# Mausspieler zielen Schwarzes Loch, Wurzelwall und Teleports.
		var cast_point = tick_ability_aim(true)
		if cast_point is Vector2:
			use_ability(cast_point)
	elif Input.is_action_just_pressed(_act("ability")):
		use_ability()

# --- Netzwerk-Eingabe / Replikation ---

func set_remote_input(data: Dictionary) -> void:
	remote_input.move_x = clampf(float(data.get("move_x", 0.0)), -1.0, 1.0)
	remote_input.move_y = clampf(float(data.get("move_y", 0.0)), -1.0, 1.0)
	remote_input.shoot = bool(data.get("shoot", false))
	var aim_value = data.get("aim", Vector2.RIGHT)
	if aim_value is Vector2 and aim_value.length_squared() > 0.001:
		remote_input.aim = aim_value.normalized()
	if bool(data.get("jump", false)):
		remote_input.jump = true
	if bool(data.get("jump_release", false)):
		remote_input.jump_release = true
	if bool(data.get("dash", false)):
		remote_input.dash = true
	if bool(data.get("ability", false)):
		remote_input.ability = true
		var target_value = data.get("ability_target", null)
		remote_input.ability_target = target_value if target_value is Vector2 else null
	if bool(data.get("block", false)):
		remote_input.block = true
	if bool(data.get("reload", false)):
		remote_input.reload = true
	if bool(data.get("ult", false)):
		remote_input.ult = true
		var ult_value = data.get("ult_target", null)
		remote_input.ult_target = ult_value if ult_value is Vector2 else null
	if bool(data.get("drop", false)):
		remote_input.drop = true

# EisflÃƒÂ¤chen melden sich hier an/ab. Mehrere Quellen gleichzeitig (z. B. zwei
# angrenzende Eis-Tiles) werden gezÃƒÂ¤hlt.
func add_ice_source(source: Node) -> void:
	if source == null or not is_instance_valid(source):
		return
	ice_sources[source.get_instance_id()] = true
	on_ice = true

func remove_ice_source(source: Node) -> void:
	if source == null or not is_instance_valid(source):
		return
	ice_sources.erase(source.get_instance_id())
	on_ice = not ice_sources.is_empty()

# Tiefschnee meldet sich wie Eis als Sensor an/ab. Die Verlangsamung wirkt
# additiv zur Kartenbewegung, überschreibt aber keine Boost-/Trefferimpulse.
func add_deep_snow_source(source: Node) -> void:
	if source == null or not is_instance_valid(source):
		return
	deep_snow_sources[source.get_instance_id()] = true
	on_deep_snow = true

func remove_deep_snow_source(source: Node) -> void:
	if source == null or not is_instance_valid(source):
		return
	deep_snow_sources.erase(source.get_instance_id())
	on_deep_snow = not deep_snow_sources.is_empty()

func apply_speed_boost(direction: float, boost_speed: float, duration: float = 0.26) -> void:
	var dir_sign := signf(direction)
	if dir_sign == 0.0:
		dir_sign = 1.0
	speed_boost_direction = dir_sign
	speed_boost_speed = maxf(boost_speed, move_speed * 1.6)
	speed_boost_timer = maxf(speed_boost_timer, maxf(0.05, duration))
	velocity.x = speed_boost_direction * speed_boost_speed

## Booster-Feld der Arena: sofortiger Schub in Pfeilrichtung, danach für
## BOOST_PAD_DURATION höheres, abklingendes Tempo. Lenken bleibt möglich.
func apply_boost_pad(dir: Vector2) -> void:
	if dir == Vector2.ZERO or current_health <= 0.0:
		return
	boost_pad_dir = dir.normalized()
	boost_pad_timer = BOOST_PAD_DURATION
	var spd := _current_ground_speed()
	# Bisheriges Tempo quer zum Pfeil bleibt teilweise erhalten (Kurven).
	var along := maxf(velocity.dot(boost_pad_dir), spd)
	var side := velocity - boost_pad_dir * velocity.dot(boost_pad_dir)
	velocity = boost_pad_dir * along + side * 0.5

func apply_trampoline_bounce(force: float) -> void:
	velocity.y = force
	jumps_remaining = max_jumps
	_fx("sound", {"snd": ["spring", 0.18, -1.0]})

func _handle_remote_input(_delta: float) -> void:
	if ArenaMode.active:
		ArenaMotion.apply_planar(self, Vector2(remote_input.move_x, remote_input.move_y))
	elif LevelGenerator.zero_g:
		SpaceMotion.apply_thrust(self, Vector2(remote_input.move_x, remote_input.move_y), _delta)
	else:
		_apply_horizontal_movement(remote_input.move_x)
	
	if remote_input.jump:
		remote_input.jump = false
		jump()
	
	if remote_input.jump_release:
		remote_input.jump_release = false
		if ArenaMode.active:
			ArenaMotion.cut_jump(self)
		elif velocity.y < 0.0 and not LevelGenerator.zero_g:
			velocity.y *= 0.5

	if remote_input.drop:
		remote_input.drop = false
		drop_through()
	
	aim_direction = remote_input.aim
	
	if remote_input.dash:
		remote_input.dash = false
		dash()
	
	if remote_input.shoot:
		attack()
	
	if remote_input.block:
		remote_input.block = false
		start_block()

	if remote_input.reload:
		remote_input.reload = false
		manual_reload()

	if remote_input.ult:
		remote_input.ult = false
		use_ultimate(remote_input.ult_target)
		remote_input.ult_target = null

	if remote_input.ability:
		remote_input.ability = false
		use_ability(remote_input.ability_target)
		remote_input.ability_target = null

# Wird auf dem Client pro Snapshot aufgerufen. Es wird keine Physik simuliert.
func apply_network_state(data: Dictionary) -> void:
	if data.is_empty():
		visible = false
		_last_network_health = -1.0
		return
	
	visible = true
	net_target_pos = data.get("pos", net_target_pos)
	if global_position.distance_to(net_target_pos) > 250.0:
		global_position = net_target_pos
	
	velocity = data.get("vel", Vector2.ZERO)
	if data.has("az"):
		arena_z = float(data["az"])
		arena_grounded = bool(data.get("ag", true))
	if data.get("fur") is Color and data.get("eyes") is Color and data.get("pants") is Color:
		sprite.setup(data["fur"], data["eyes"], data["pants"])
	if data.has("tusks"):
		sprite.set_tusk_shape(str(data["tusks"]))
	wand_tip_shape = str(data.get("wand_shape", wand_tip_shape))
	if data.get("wand_tip") is Color:
		wand_tip_color = data["wand_tip"]
	if data.get("shot") is Color:
		shot_color = data["shot"]
	_apply_wand_appearance()
	max_health = float(data.get("max_hp", max_health))
	armor_percent = clampf(float(data.get("armor", armor_percent)), 0.0, MAX_ARMOR_PERCENT)
	damage_reflect_percent = clampf(float(data.get("reflect", damage_reflect_percent)), 0.0, MAX_DAMAGE_REFLECT_PERCENT)

	# Die Trefferanimation kommt vom Host über NetFx ("pfx").
	var next_health := float(data.get("hp", current_health))
	_last_network_health = next_health
	current_health = next_health
	poison_ticks_left = int(data.get("poison", poison_ticks_left))
	net_stun_visual = float(data.get("stn", 0.0))
	vine_snare_timer = float(data.get("vsn", 0.0))
	max_shield = float(data.get("max_shield", max_shield))
	current_shield = float(data.get("shield", current_shield))
	vampire_orbs = int(data.get("vorbs", vampire_orbs))
	max_ammo = int(data.get("max_ammo", max_ammo))
	current_ammo = int(data.get("ammo", current_ammo))
	ability_timer = float(data.get("ability", ability_timer))
	ability_max_cooldown = float(data.get("ability_max", ability_max_cooldown))
	is_reloading = bool(data.get("reload", is_reloading))
	reload_timer = float(data.get("reload_timer", reload_timer))
	reload_time = float(data.get("reload_time", reload_time))
	dash_cooldown_timer = float(data.get("dash_cd", dash_cooldown_timer))
	dash_cooldown = float(data.get("dash_cd_max", dash_cooldown))
	dash_charges = int(data.get("dash_n", dash_charges))
	dash_charges_max = int(data.get("dash_n_max", dash_charges_max))
	ult_timer = float(data.get("ult", ult_timer))
	ult_max_cooldown = float(data.get("ult_max", ult_max_cooldown))
	overcharge_timer = float(data.get("ovc", 0.0))
	stealth_timer = float(data.get("stealth", 0.0))
	stealth_flicker_timer = float(data.get("flicker", 0.0))
	bush_reveal_timer = float(data.get("bushrv", 0.0))
	hunt_timer = float(data.get("hunt", 0.0))
	blade_storm_timer = float(data.get("storm", 0.0))
	# Urkeiler: Clients zeigen die Gestalt (Größe, Hammer-Schwung) selbst.
	var net_boar := float(data.get("boar", 0.0))
	if (net_boar > 0.0) != (boar_timer > 0.0):
		_set_body_scale(_body_scale * (DRUID_BOAR_SCALE if net_boar > 0.0 else 1.0))
	boar_timer = net_boar
	var net_frozen := float(data.get("tfrz", 0.0))
	if (net_frozen > 0.0) != (time_frozen_timer > 0.0):
		time_frozen_timer = net_frozen
		_refresh_poison_visual()
	time_frozen_timer = net_frozen
	time_slow_timer = float(data.get("tslow", 0.0))
	zeit_stop_timer = float(data.get("tstop", 0.0))
	is_blocking = bool(data.get("blocking", is_blocking))
	block_cooldown_timer = float(data.get("block_cd", block_cooldown_timer))
	block_cooldown = float(data.get("block_cd_max", block_cooldown))
	melee_cooldown_timer = float(data.get("melee_cd", melee_cooldown_timer))
	melee_cooldown = float(data.get("melee_cd_max", melee_cooldown))
	# Neuer Nahkampfschlag seit dem letzten Snapshot: Animation nachspielen.
	# Der erste Snapshot übernimmt nur den Zähler.
	var net_melee_seq := int(data.get("melee_seq", _last_net_melee_seq))
	if _last_net_melee_seq >= 0 and net_melee_seq != _last_net_melee_seq:
		var swing_dir = data.get("melee_aim", aim_direction)
		if swing_dir is Vector2 and swing_dir.length_squared() > 0.001:
			melee_swing_dir = swing_dir.normalized()
		_play_melee_swing("hammer" if boar_timer > 0.0 else Global.get_melee_weapon(player_index), melee_swing_dir)
	_last_net_melee_seq = net_melee_seq
	# Dash und Raketensprung laufen nur auf dem Host. Clients spielen
	# Geisterspur, Dash-Ton und Funken anhand der Zustände nach.
	var net_dash := bool(data.get("dash", false))
	if net_dash and not is_dashing:
		SoundManager.play_sound("dash", 0.12, 0.0)
		ghost_timer.start(0.04)
	is_dashing = net_dash
	is_leaping = bool(data.get("leap", false))
	powerup_invuln_timer = float(data.get("powerup_invuln", powerup_invuln_timer))
	powerup_damage_timer = float(data.get("powerup_damage", powerup_damage_timer))
	powerup_damage_mult = float(data.get("powerup_damage_mult", powerup_damage_mult))
	powerup_rapid_fire_timer = float(data.get("powerup_rapid", powerup_rapid_fire_timer))
	powerup_auto_attack_timer = float(data.get("powerup_auto", powerup_auto_attack_timer))
	powerup_multishot_timer = float(data.get("powerup_multi", powerup_multishot_timer))
	powerup_turbo_timer = float(data.get("powerup_turbo", powerup_turbo_timer))
	powerup_undying_timer = float(data.get("powerup_undying", powerup_undying_timer))
	powerup_revenge_timer = float(data.get("powerup_revenge", powerup_revenge_timer))
	powerup_invisible_timer = float(data.get("powerup_invis", powerup_invisible_timer))
	var net_martyr := float(data.get("martyr", 0.0))
	if net_martyr > 0.0 and martyr_timer <= 0.0:
		_start_martyr_visual(net_martyr)
	martyr_timer = net_martyr
	var net_revive := float(data.get("revive", 0.0))
	if (net_revive > 0.0) != (revive_timer > 0.0):
		_set_revive_visual(net_revive > 0.0)
	revive_timer = net_revive
	melee_range_mult = float(data.get("melee_rmult", melee_range_mult))
	if powerup_invuln_timer > 0.0:
		is_invulnerable = true
	elif not is_dashing and not is_leaping and ability_invuln_timer <= 0.0:
		is_invulnerable = false
	
	var aim_value = data.get("aim", aim_direction)
	if aim_value is Vector2 and aim_value.length_squared() > 0.001:
		aim_direction = aim_value.normalized()
	
	weapon_pivot.rotation = aim_direction.angle()
	if abs(weapon_pivot.rotation) > PI / 2.0:
		wand.set_flip_v(true)
		sprite.flip_h = true
	else:
		wand.set_flip_v(false)
		sprite.flip_h = false
	
	_sync_barrier_dome()

	_refresh_poison_visual()
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	emit_signal("ammo_changed", current_ammo, max_ammo)
	emit_signal("ability_cooldown_updated", ability_timer, ability_max_cooldown)
	emit_signal("block_state_changed", is_blocking, block_cooldown_timer, block_cooldown)

func jump() -> void:
	if not can_control() or stun_timer > 0.0:
		return
	if ArenaMode.active:
		ArenaMotion.jump(self)
		return
	if LevelGenerator.zero_g:
		SpaceMotion.boost(self, _space_input())
		return
	if is_on_floor():
		velocity.y = jump_force
		_fx("sound", {"snd": ["jump", 0.08, 0.0], "x": player_index})
	elif is_on_wall():
		# Wall Jump
		var normal = get_wall_normal()
		velocity.y = jump_force * 0.95
		velocity.x = normal.x * move_speed * 1.1
		_fx("sound", {"snd": ["jump", 0.08, 0.0], "x": player_index})
	elif jumps_remaining > 0:
		jumps_remaining -= 1
		velocity.y = jump_force * 0.9
		_fx("sound", {"snd": ["jump_air", 0.08, 0.0], "x": player_index})

## Lässt die Figur durch den Einweg-Steg fallen, auf dem sie steht. Liefert
## false, wenn sie nicht auf einem solchen Steg steht.
func drop_through() -> bool:
	if ArenaMode.active or not can_control() or stun_timer > 0.0 or not is_on_floor():
		return false
	var found := false
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var body := col.get_collider() as Node
		if body == null or not body.is_in_group("one_way_platform"):
			continue
		if col.get_normal().y > -0.5:
			continue
		if not _drop_through_bodies.has(body):
			add_collision_exception_with(body)
			_drop_through_bodies.append(body)
		found = true
	if found:
		_drop_through_timer = ONE_WAY_DROP_TIME
		velocity.y = maxf(velocity.y, 80.0)
		position.y += 2.0
	return found

func _update_drop_through(delta: float) -> void:
	if _drop_through_bodies.is_empty():
		return
	_drop_through_timer -= delta
	if _drop_through_timer > 0.0:
		return
	for body in _drop_through_bodies:
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	_drop_through_bodies.clear()

func apply_jump_pad_boost(force: float) -> void:
	velocity.y = force
	jumps_remaining = max_jumps

func dash() -> void:
	if not can_control() or stun_timer > 0.0:
		return
	if dash_charges <= 0 or is_dashing or glide_timer > 0.0:
		return
	dash_charges -= 1
	# Die Abklingzeit lädt immer nur eine Ladung; läuft sie schon, bleibt sie.
	if dash_cooldown_timer <= 0.0:
		dash_cooldown_timer = dash_cooldown

	# Dash in Lauf- oder Zielrichtung.
	if LevelGenerator.zero_g:
		var space_in := _space_input()
		dash_dir = space_in.normalized() if space_in.length() > 0.2 else aim_direction.normalized()
	elif ArenaMode.active and velocity.length() > 20.0:
		dash_dir = velocity.normalized()
	elif not ArenaMode.active and velocity.x != 0:
		dash_dir = Vector2(signf(velocity.x), 0.0)
	else:
		dash_dir = aim_direction.normalized()
	if dash_dir.length_squared() < 0.01:
		dash_dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT

	var hero_id: String = Global.get_player_hero_id(player_index)
	_dash_kind = hero_id
	_dash_start = global_position
	_dash_hit.clear()
	_dash_stunned.clear()
	_dash_speed_now = dash_speed
	if dash_time_bubble:
		_spawn_dash_time_bubble(global_position)
	if hero_id == "volt":
		_volt_blink_dash()
		return
	# Druide als Urkeiler: Ansturm statt Rankenschwung.
	if boar_timer > 0.0:
		_dash_kind = "boar"
	if hero_id == "nova":
		_start_glide()
		return
	if hero_id == "druid" and _dash_kind == "druid" and _try_vine_swing():
		return
	if hero_id == "zeitschlaeger":
		_zeit_rewind()
		return

	is_dashing = true
	is_invulnerable = true
	dash_timer = dash_duration
	SoundManager.play_sound("dash", 0.12, 0.0)
	ghost_timer.start(0.04)

	match _dash_kind:
		"ignis":
			# Nachbrenner: Funken und eine brennende Spur während des Dashs.
			afterburner_timer = 0.0
			if opponent and is_instance_valid(opponent):
				_spawn_fire_sparks()
		"phantom":
			# Schattenschritt: nach dem Dash kurz unsichtbar.
			_start_stealth(dash_duration + PHANTOM_STEALTH_DASH * ability_duration_mult)
			_dash_cut_from = global_position
		"spore":
			# Sporenstoß: Giftwolke am Startpunkt.
			_fx("sound", {"snd": ["poison", 0.3, -3.0]})
			_spawn_spore_cloud(global_position, SPORE_CLOUD_RADIUS * dash_effect_mult, SPORE_CLOUD_DURATION, SPORE_CLOUD_DPS)
		"klinge":
			# Durchstoß: geht durch Gegner hindurch.
			_add_dash_exceptions()
		"bastion":
			# Rammbock: langsamer, länger, ohne Unverwundbarkeit.
			is_invulnerable = _has_temporary_invulnerability_except_dash()
			_dash_speed_now = BASTION_RAM_SPEED
			dash_timer = BASTION_RAM_DURATION * clampf(dash_effect_mult, 1.0, 1.6)
			_fx("sound", {"snd": ["shield", 0.15, -2.0]})
		FLOCKE_ID:
			# Schlitterschritt: Eisbahn entlang des Dashs.
			_flocke_slide_timer = 0.0
			_fx("sound", {"snd": ["teleport", 0.15, -10.0]})
		"boar":
			# Urkeiler-Ansturm: schneller, schleudert Gegner weg, bricht Gelände.
			_dash_speed_now = dash_speed * DRUID_BOAR_CHARGE_SPEED_MULT
			dash_timer = dash_duration * 1.3
			_add_dash_exceptions()
			_fx("sound", {"snd": ["explosion", 0.2, -6.0], "shake": 0.15})
	if Global.is_vampire_hero(hero_id):
		_vampire_dash_hits.clear()
		_vampire_dash_ghost(true)
		if hero_id == VAMP_MELEE_ID:
			_vamp_melee_dash_start()
		elif hero_id == "vampire":
			vampire_add_orb()

## Arena: Bildschirmversatz für Effekte an diesem Eber. Steht er auf einer
## Plattform oder springt er, liegt die 2D-Effektebene sonst am Boden darunter
## und der Effekt erscheint versetzt zur Voxel-Figur. Seitenansicht: kein Versatz.
func arena_lift() -> Vector2:
	if not ArenaMode.active:
		return Vector2.ZERO
	return ArenaMode.height_offset(maxf(arena_z, 0.0))

## Wie arena_lift() für ein beliebiges Ziel (Eber, Horden-Gegner, Dummy) mit
## einer arena_z-Höhe; ohne Höhe kein Versatz.
static func lift_of(node: Object) -> Vector2:
	if not ArenaMode.active or node == null:
		return Vector2.ZERO
	var z = node.get("arena_z")
	if z == null:
		return Vector2.ZERO
	return ArenaMode.height_offset(maxf(float(z), 0.0))

# Kurzlebige visuelle Effekte werden an Main gehängt. Die Gruppe erlaubt es,
# beim Rundenstart auch diese Effekte zuverlässig zu entfernen.
func _add_round_effect(node: Node) -> void:
	node.add_to_group("round_effect")
	get_parent().add_child(node)

# Optik und Ton, die online auch alle Clients sehen (siehe NetFx).
func _fx(fx: String, args: Dictionary = {}) -> void:
	NetFx.emit(get_parent(), fx, args)

# Ton nur für den Besitzer dieses Ebers (z. B. Nachladen), online auch für
# einen Client-Spieler.
func _owner_sound(key: String, pitch_range: float, volume_db: float) -> void:
	if _is_local_human():
		SoundManager.play_sound(key, pitch_range, volume_db)
	elif is_remote:
		NetFx.send("sound", {"snd": [key, pitch_range, volume_db], "o": player_index})

# Host: Blitz-Effekt dieses Ebers auch auf Clients abspielen. Clients rufen
# dieselbe Funktion über play_network_player_fx() auf.
func _net_player_fx(method: String, params: Array = [], extra: Dictionary = {}) -> void:
	if is_replica or not Global.network_mode or not NetworkManager.is_host:
		return
	var args := {"s": player_index, "m": method, "a": params}
	args.merge(extra)
	NetFx.send("pfx", args)

func play_network_player_fx(method: String, params) -> void:
	if not is_replica or not NET_PLAYER_FX.has(method) or not (params is Array):
		return
	callv(method, params)

## Dash-Geist für den Voxel-Eber: Standbild der Figur, alle 0,1 s neu
## aufgenommen (Bild-Rücklesen ist teuer, deshalb nicht jeden Geist).
func _spawn_voxel_ghost() -> void:
	var now := Time.get_ticks_msec()
	if _ghost_tex == null or now - _ghost_tex_time > 100:
		_ghost_tex = _voxel_sprite.snapshot_texture()
		_ghost_tex_time = now
	if _ghost_tex == null:
		return
	var ghost := Sprite2D.new()
	ghost.texture = _ghost_tex
	var unit := VoxelSprite.VIEW_SIZE / float(_ghost_tex.get_width())
	ghost.scale = sprite.scale * scale * unit
	ghost.offset = Vector2(0.0, (VoxelSprite.FEET_Y - VoxelSprite.VIEW_CENTER_Y) / unit)
	ghost.modulate = _dash_ghost_tint()
	_add_round_effect(ghost)
	ghost.global_position = sprite.global_position + arena_lift()
	var tw = ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tw.tween_callback(ghost.queue_free)
	_spawn_dash_frost()

## Farbe der Dash-Geister: Flocke zieht eisblaue Geister hinter sich her.
func _dash_ghost_tint() -> Color:
	if Global.get_player_hero_id(player_index) == FLOCKE_ID:
		return Color(0.62, 0.9, 1.35, 0.7)
	return Color(1.0, 1.0, 1.0, 0.6)

const FROST_SHARDS := preload("res://scripts/frost_shards.gd")

## Flocke: bei jedem Dash-Geist stieben Eissplitter nach hinten weg.
func _spawn_dash_frost() -> void:
	if Global.get_player_hero_id(player_index) != FLOCKE_ID:
		return
	var fx := FROST_SHARDS.new()
	var back := -signf(velocity.x) if absf(velocity.x) > 1.0 else (1.0 if sprite.flip_h else -1.0)
	fx.setup(back, 6)
	fx.z_index = 5
	_add_round_effect(fx)
	fx.global_position = global_position + arena_lift() + Vector2(0.0, 6.0)

func _spawn_ghost_trail() -> void:
	if not is_dashing:
		ghost_timer.stop()
		return
	if _voxel_sprite != null and is_instance_valid(_voxel_sprite):
		_spawn_voxel_ghost()
		return
	var ghost := PigModular.new()
	ghost.setup(sprite.fur_color, sprite.eye_color, sprite.pants_color)
	if sprite is PigModular:
		ghost.apply_parts((sprite as PigModular).get_parts())
	ghost.set_outfit(sprite.outfit_id)
	ghost.set_team_color(sprite.team_color)
	ghost.set_tusk_shape(sprite.tusk_shape)
	ghost.animate = false
	ghost.follow_parent_motion = false
	ghost.scale = sprite.scale * scale
	ghost.flip_h = sprite.flip_h
	ghost.modulate = _dash_ghost_tint()
	_add_round_effect(ghost)
	ghost.global_position = sprite.global_position + arena_lift()
	var tw = ghost.create_tween()
	tw.tween_property(ghost, "modulate:a", 0.0, 0.2)
	tw.tween_callback(ghost.queue_free)
	_spawn_dash_frost()

func _apply_pig_appearance() -> void:
	if sprite == null:
		return
	var look := Global.get_pig_appearance(player_index)
	sprite.setup(look["fur"], look["eyes"], look["pants"])
	# Das Klassen-Outfit folgt dem Helden; die Helden-IDs werden mit der
	# Lobby an alle Clients synchronisiert.
	sprite.set_outfit(Global.get_player_hero_id(player_index))
	# In Team-Modi tragen Outfit und Lötkolbengriff die Teamfarbe, damit man
	# Mitspieler und Gegner sofort unterscheidet. team_id kommt aus dem
	# synchronisierten Spielmodus und ist auf Host und Clients gleich.
	sprite.set_team_color(_team_tint())
	sprite.set_tusk_shape(str(look.get("tusk_shape", "small")))
	# Baukasten-Teile (Körperform, Gesicht, Kleidung, Schwanz) kommen auf allen
	# Rechnern aus Global; Clients erhalten sie per Lobby-Sync.
	if sprite is PigModular:
		(sprite as PigModular).apply_parts(Global.get_pig_parts(player_index))
	wand_tip_shape = str(look["wand_tip_shape"])
	wand_tip_color = look["wand_tip_color"]
	shot_color = look["shot_color"]
	_apply_wand_appearance()

func _apply_wand_appearance() -> void:
	if wand != null and is_instance_valid(wand):
		wand.setup(wand_tip_shape, wand_tip_color)
		wand.set_grip_color(_team_tint())

# Teamfarbe für Outfit und Griff; transparent, wenn ohne Teams gespielt wird.
func _team_tint() -> Color:
	if not Global.is_team_mode():
		return Color(0.0, 0.0, 0.0, 0.0)
	return Global.get_team_color(team_id)

func _on_pig_appearance_changed(changed_index: int) -> void:
	if changed_index == player_index:
		_apply_pig_appearance()

func get_pig_colors() -> Dictionary:
	if sprite == null:
		return {}
	return {
		"fur": sprite.fur_color,
		"eyes": sprite.eye_color,
		"pants": sprite.pants_color,
		"tusk_shape": sprite.tusk_shape,
		"wand_tip_shape": wand_tip_shape,
		"wand_tip_color": wand_tip_color,
		"shot_color": shot_color,
	}

# Hauptangriff auf Linksklick.
func attack() -> void:
	if is_melee:
		melee_attack()
	else:
		shoot()

func shoot() -> void:
	if not can_control() or stun_timer > 0.0 or is_melee:
		return
	# Volt "Überladung": Dauerfeuer ohne Munitionsverbrauch.
	var overcharged := overcharge_timer > 0.0
	var rapid_fire := powerup_rapid_fire_timer > 0.0 or overcharged
	if is_reloading and not rapid_fire:
		return
	if fire_timer > 0.0:
		return
	if current_ammo <= 0 and not rapid_fire:
		start_reload()
		return
	
	_bush_reveal()
	fire_timer = fire_rate_cooldown
	if powerup_rapid_fire_timer > 0.0:
		fire_timer = minf(0.09, fire_rate_cooldown)
	elif overcharged:
		fire_timer = fire_rate_cooldown / VOLT_OVERCHARGE_FIRE_RATE_MULT
	# Auto-Angriff-Powerup: Fernkämpfer feuern schneller.
	if powerup_auto_attack_timer > 0.0:
		fire_timer *= POWERUP_AUTO_ATTACK_FIRE_MULT
	# Gatling Surge: Dauerfeuer läuft an, eine Pause setzt es zurück.
	if spin_up_fire:
		var now := Time.get_ticks_msec()
		if now - _spin_last_shot_ms <= int((fire_rate_cooldown + SPIN_UP_GRACE) * 1000.0):
			_spin_level = minf(1.0, _spin_level + SPIN_UP_STEP)
		else:
			_spin_level = 0.0
		_spin_last_shot_ms = now
		fire_timer *= lerpf(1.0, SPIN_UP_MAX_RATE_MULT, _spin_level)
	if not rapid_fire:
		current_ammo -= 1
		emit_signal("ammo_changed", current_ammo, max_ammo)
	
	# Recoil Kickback
	var effective_damage := bullet_damage * powerup_damage_mult
	velocity -= aim_direction * (80.0 + effective_damage * 1.5)
	
	# Fire Projectiles (Base + Multishot)
	var total_bullets = 1 + multishot
	var spread_deg := spread_angle
	# Multishot-Powerup: zwei Projektile mehr, Fächer etwas breiter.
	if powerup_multishot_timer > 0.0:
		total_bullets += POWERUP_MULTISHOT_EXTRA
		spread_deg += POWERUP_MULTISHOT_SPREAD_DEG
	var base_angle = aim_direction.angle()
	if spin_up_fire and _spin_level > 0.0:
		base_angle += randf_range(-1.0, 1.0) * deg_to_rad(SPIN_UP_SPREAD_DEG * _spin_level)
	var step_angle = deg_to_rad(spread_deg) / maxf(1.0, float(total_bullets - 1)) if total_bullets > 1 else 0.0
	var start_angle = base_angle - (deg_to_rad(spread_deg) / 2.0)
	
	for i in range(total_bullets):
		var angle = start_angle + (step_angle * i) if total_bullets > 1 else base_angle
		var dir = Vector2.from_angle(angle)
		_spawn_bullet(dir)
	# Mündungsblitz nur hier (Host/Offline); Clients leiten ihn aus neuen
	# Kugelkopien im Snapshot ab bzw. sagen den eigenen Schuss voraus.
	play_muzzle_fx(_muzzle_spawn_point(aim_direction), Vector2.from_angle(base_angle), shot_color)
	
	_fx("sound", {"snd": ["shoot", 0.2, 0.0], "x": player_index})
	
	if current_ammo <= 0 and not rapid_fire:
		start_reload()

func _spawn_bullet(dir: Vector2) -> Bullet:
	var b: Bullet = bullet_scene.instantiate()
	b.global_position = _muzzle_spawn_point(dir)
	b.velocity = dir * bullet_speed
	b.shooter = self
	b.target_enemy = _homing_target()
	b.damage = bullet_damage * powerup_damage_mult
	b.projectile_gravity_mult = projectile_gravity_mult
	b.bounces_left = bounces
	b.homing_strength = homing
	b.explosion_radius = explosion_radius
	b.breaks_tiles = impact_breaks_tiles
	b.poison_stacks = poison_stacks
	b.poison_damage = poison_damage_per_tick
	b.freeze_duration = freeze_duration
	b.lifesteal_percent = lifesteal_percent
	b.piercing_left = piercing
	b.wall_pierce_left = float(piercing)
	b.ricochet_bonus = ricochet_bonus
	b.border_bounce = border_bounce
	b.split_on_bounce = bounce_split
	b.can_hit_shooter = true
	b.stun_duration = 0.1 if lightning_shot else 0.0
	b.poison_impact_cloud = poison_impact_cloud
	b.frost_nova = frost_nova
	b.chain_lightning = chain_lightning or overcharge_timer > 0.0
	b.lightning_zone = lightning_zone
	b.cluster_bomblets = cluster_bomblets
	b.fire_shot = fire_shot
	b.fire_impact_zone = fire_impact_zone
	b.burn_stacks = 3 if fire_shot else 0
	b.burn_damage = burn_damage_per_tick
	b.scale = Vector2(bullet_size, bullet_size)
	Global.add_match_stat(player_index, "shots_fired", 1.0)
	
	# Konfigurierbare Basis-Schussfarbe aus der Charakteranpassung.
	b.modulate = shot_color
	# Flocke: jeder n. Schuss ist ein Eissplitter, der einen Gegner durchschlägt.
	if Global.get_player_hero_id(player_index) == FLOCKE_ID:
		flocke_shot_count += 1
		if flocke_shot_count % flocke_shard_interval() == 0:
			b.piercing_left += 1
			b.damage *= FLOCKE_SHARD_DAMAGE_MULT
			b.freeze_duration = maxf(b.freeze_duration, FLOCKE_PASSIVE_CHILL * 1.5)
			b.modulate = Color(0.75, 0.95, 1.0)
			b.scale *= 1.25
	
	get_parent().add_child(b)
	return b

# Steht der Eber direkt an einer Wand (Fels, Kiste, Kachel), läge die Mündung
# schon im Hindernis und die Kugel flöge durch es hindurch, ohne es zu treffen.
# Dann startet sie kurz vor der Wandfläche und schlägt dort ein.
func _muzzle_spawn_point(dir: Vector2) -> Vector2:
	var tip := muzzle.global_position
	if ArenaMode.active or not is_inside_tree():
		return tip
	var ray := PhysicsRayQueryParameters2D.create(global_position, tip, 1)
	ray.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return tip
	var collider = hit.get("collider")
	if collider is Node and (collider as Node).is_in_group("one_way_platform"):
		return tip
	return (hit["position"] as Vector2) - dir * 3.0

# --- Partikel: Mündungsblitz, Hülsen, Bewegungsstaub (reine Optik) ---
# Jeder Rechner erzeugt sie selbst, ohne Netzfeld: Host/Offline aus shoot(),
# Clients aus neuen Kugelkopien im Snapshot (main.gd) und der Vorhersage des
# eigenen Schusses; Landung und Dash aus Zustandsflanken, bei Replikaten aus
# den Snapshot-Werten (Geschwindigkeit, "ag", "dash", "leap").
## Schnellfeuer: höchstens ein Mündungseffekt pro Eber in diesem Abstand.
const MUZZLE_FX_MIN_MS: int = 50
## Helden, deren Schuss Hülsen auswirft (Sprengladung, Stromgeschoss). Die
## Zauber-Helden (Gift, Eis, Blut, Gravitation, Natur) und Nahkämpfer nicht.
const SHELL_HEROES: Array[String] = ["ignis", "volt"]
## Seitenansicht: Landestaub erst ab dieser Fallgeschwindigkeit (ein normaler
## Sprung auf gleicher Höhe kommt mit gut 470 px/s auf und bleibt still).
const LAND_DUST_MIN_VY: float = 560.0
const LAND_DUST_FULL_VY: float = 1150.0
## Arena: Landestaub ab dieser Fallhöhe (px über der Landefläche). Ein
## normaler Sprung auf gleicher Höhe erreicht gut 50 px und bleibt still.
const ARENA_LAND_DUST_MIN_DROP: float = 56.0
const ARENA_LAND_DUST_FULL_DROP: float = 160.0
const DASH_DUST_INTERVAL: float = 0.05
## Abstand vom Mittelpunkt zu den Füßen (unskaliert, vgl. spawn_lift()).
const FX_FOOT_OFFSET: float = 12.0
const FX_DUST_COLOR := Color(0.62, 0.56, 0.48)
const FX_SNOW_DUST_COLOR := Color(0.86, 0.9, 0.95)
var _fx_muzzle_ms: int = -100000
var _fx_grounded: bool = true
var _fx_fall_vy: float = 0.0
var _fx_peak_z: float = 0.0
var _fx_dashing: bool = false
var _fx_dash_ground: bool = false
var _fx_dash_timer: float = 0.0

## Mündung für eine Schussrichtung (Clients: Richtung aus Maus bzw. Kugel,
## die Waffe des Replikats zeigt noch die letzte Snapshot-Richtung).
func muzzle_point_for(dir: Vector2) -> Vector2:
	if dir.length_squared() < 0.001:
		return muzzle.global_position
	var rel := muzzle.global_position - weapon_pivot.global_position
	return weapon_pivot.global_position + rel.rotated(dir.angle() - rel.angle())

## Mündungsblitz, Rauchwölkchen und (Schusswaffen) Hülse. pos = Mündung in
## der 2D-Ebene; die Arena-Höhe rechnet die Funktion selbst dazu.
func play_muzzle_fx(pos: Vector2, dir: Vector2, color: Color) -> void:
	var now := Time.get_ticks_msec()
	if now - _fx_muzzle_ms < MUZZLE_FX_MIN_MS:
		return
	_fx_muzzle_ms = now
	var parent := get_parent()
	if parent == null or not visible:
		return
	var arena := ArenaMode.active
	var flash_pos := pos
	if arena:
		flash_pos += ArenaMode.height_offset(ArenaMotion.muzzle_height(self))
	var opts := {"color": color, "arena": arena}
	FxParticles.burst(parent, "muzzle_flash", flash_pos, dir, opts)
	FxParticles.burst(parent, "muzzle_smoke", flash_pos, dir, opts)
	if is_melee or not SHELL_HEROES.has(Global.get_player_hero_id(player_index)):
		return
	# Hülse aus dem Verschluss (zwischen Griff und Mündung), in der Arena
	# knapp über dem Boden, damit sie nach dem Hüpfer dort liegen bleibt.
	var shell_pos := weapon_pivot.global_position.lerp(pos, 0.4)
	if arena:
		shell_pos += ArenaMode.height_offset(maxf(arena_z, 0.0) + 6.0)
	FxParticles.burst(parent, "shell_casing", shell_pos, dir, opts)

## Landung und Dash: Flanken der Bodenberührung. Läuft für alle Eber; bei
## Replikaten (keine Physik) aus den Snapshot-Werten geschätzt.
func _update_motion_fx(delta: float) -> void:
	if not visible or is_dead or LevelGenerator.zero_g:
		_fx_grounded = true
		_fx_fall_vy = 0.0
		_fx_dashing = false
		return
	var grounded := _fx_grounded
	if ArenaMode.active:
		grounded = arena_grounded
	elif is_replica:
		# Am Boden setzt move_and_slide() beim Host vy auf 0. Während Dash
		# und Raketensprung ist vy ebenfalls 0, dort gilt der Stand davor.
		if not is_dashing and not is_leaping:
			grounded = absf(velocity.y) < 12.0
	else:
		grounded = is_on_floor()
	# Dash-Staub: nur, wenn der Dash am Boden begann.
	if is_dashing and not _fx_dashing:
		_fx_dash_ground = _fx_grounded
		_fx_dash_timer = 0.0
	_fx_dashing = is_dashing
	if is_dashing and _fx_dash_ground:
		_fx_dash_timer -= delta
		if _fx_dash_timer <= 0.0:
			_fx_dash_timer = DASH_DUST_INTERVAL
			var move_dir := velocity if velocity.length_squared() > 1.0 else aim_direction
			FxParticles.burst(get_parent(), "dash_dust", _fx_feet_point(), move_dir,
				{"color": _fx_dust_color(), "arena": ArenaMode.active})
	if is_leaping or is_dashing:
		# Raketensprung endet mit eigener Explosion; im Dash keine Landung.
		_fx_fall_vy = 0.0
		_fx_peak_z = arena_z
		return
	if ArenaMode.active:
		if not grounded:
			_fx_peak_z = maxf(_fx_peak_z, arena_z)
		elif not _fx_grounded:
			var drop := _fx_peak_z - arena_z
			if drop >= ARENA_LAND_DUST_MIN_DROP:
				_fx_land_dust(clampf(drop / ARENA_LAND_DUST_FULL_DROP, 0.3, 1.0))
		if grounded:
			_fx_peak_z = arena_z
	else:
		if not grounded:
			_fx_fall_vy = velocity.y
		else:
			if not _fx_grounded and _fx_fall_vy >= LAND_DUST_MIN_VY:
				_fx_land_dust(clampf((_fx_fall_vy - LAND_DUST_MIN_VY) / (LAND_DUST_FULL_VY - LAND_DUST_MIN_VY), 0.3, 1.0))
			_fx_fall_vy = 0.0
	_fx_grounded = grounded

func _fx_land_dust(strength: float) -> void:
	FxParticles.burst(get_parent(), "land_dust", _fx_feet_point(), Vector2.UP, {
		"color": _fx_dust_color(), "arena": ArenaMode.active, "scale": strength,
		"count_mult": lerpf(0.5, 1.0, strength),
	})

func _fx_feet_point() -> Vector2:
	if ArenaMode.active:
		return global_position + arena_lift()
	return global_position + Vector2(0.0, FX_FOOT_OFFSET * absf(scale.y))

func _fx_dust_color() -> Color:
	return FX_SNOW_DUST_COLOR if on_ice or on_deep_snow else FX_DUST_COLOR

## Farbe der Markierung "das bin ich" (Bodenring + Pfeil), transparent wenn
## diese Figur keine bekommt: online nur der eigene Spieler, am geteilten
## Bildschirm jeder Mensch (jeder in seiner HUD-Farbe), nie Bots.
func own_marker_color() -> Color:
	if not GameSettings.own_marker or is_bot or is_dead or current_health <= 0.0 or not visible:
		return Color(0, 0, 0, 0)
	if Global.network_mode and player_index != Global.local_player_index:
		return Color(0, 0, 0, 0)
	var c := HUD.player_color(player_index)
	# Sehr dunkle Team-/Heldenfarben aufhellen, sonst geht der Ring unter.
	if c.get_luminance() < 0.45:
		c = c.lightened(0.35)
	c.a = 1.0
	return c

# Nur der Spieler, der an diesem Rechner spielt, hört seine eigenen Nachlade-Klicks.
func _is_local_human() -> bool:
	return not is_bot and not is_remote and not is_replica

func start_reload() -> void:
	if is_reloading:
		return
	is_reloading = true
	reload_timer = reload_time
	# Der letzte Schuss wurde bereits signalisiert, bevor der Nachladezustand
	# aktiv war. Ein zweites Signal aktualisiert die HUD-Anzeige auf "NACHLADEN".
	emit_signal("ammo_changed", current_ammo, max_ammo)
	_owner_sound("reload", 0.05, 0.0)

# Manuelles Nachladen per Taste. Ein volles Magazin wird nicht nachgeladen.
func manual_reload() -> void:
	if not can_control() or stun_timer > 0.0 or is_reloading:
		return
	if current_ammo >= max_ammo:
		return
	start_reload()

# target: gezielter Punkt (Vector2) vom Mausspieler oder vom Client. Ohne
# Ziel (Bots, Tastatur) landet die Fähigkeit in fester Entfernung in
# Zielrichtung. Der Punkt wird hier noch einmal auf Reichweite und freies
# Gelände geprüft, der Host vertraut also keiner Client-Position.
func use_ability(target = null) -> void:
	if not can_control() or stun_timer > 0.0:
		return
	# Erneutes Drücken, solange Kugelblitz bzw. Köder noch da ist (Evolutionen).
	if _try_ability_recast():
		return
	if ability_timer > 0.0:
		return
	# Blutgeschosse ohne Kugeln im Vorrat: nichts passiert, kein Cooldown.
	if Global.get_player_hero_id(player_index) == "vampire" and not is_replica \
			and vampire_orbs <= 0:
		_owner_sound("bounce", 0.1, -8.0)
		return
	_cast_has_target = false
	if target is Vector2 and has_targeted_ability():
		_cast_target = _resolve_cast_point(target)
		_cast_has_target = true
	ability_timer = ability_max_cooldown
	emit_signal("ability_cooldown_updated", ability_timer, ability_max_cooldown)
	_bush_reveal()
	
	var hero_id: String = Global.get_player_hero_id(player_index)
	match hero_id:
		"ignis":
			# Rocket Leap: Explosiver Katapultflug mit AOE-Einschlag
			_fx("sound", {"snd": ["explosion", 0.2, 1.0]})
			is_leaping = true
			is_invulnerable = true
			leap_timer = ROCKET_LEAP_DURATION * ability_range_mult
			leap_dir = aim_direction.normalized()
			# Gezielt: Flug zum Zielpunkt, höchstens bis zur vollen Weite.
			if _cast_has_target and _cast_target.distance_squared_to(global_position) > 16.0:
				leap_dir = (_cast_target - global_position).normalized()
				leap_timer = _rocket_leap_distance(_cast_target) / ROCKET_LEAP_SPEED
			if leap_dir.length_squared() < 0.1:
				leap_dir = Vector2.UP
		"volt":
			# Kugelblitz: langsame Blitzkugel, die Gegner in der Nähe schockt
			_spawn_ball_lightning()
		"spore":
			# Giftpilz: Falle, die bei Gegnern oder Kugeln aufplatzt
			_throw_shroom()
		"nova":
			# Gravitationsstoß: Kegel, der Gegner und Kugeln wegdrückt
			_gravity_push()
		"klinge":
			# Klingenbumerang: Schwert fliegt hin und zurück
			_throw_boomerang()
		"bastion":
			# Magnethaken: zieht den ersten Gegner heran
			_fire_hook()
		"phantom":
			# Köder: Doppelgänger läuft weiter, Phantom wird unsichtbar
			_spawn_decoy()
		"druid":
			# Wurzelwall: Rankenwand quer zur Zielrichtung
			_place_druid_wall()
		"vampire":
			# Blutgeschosse: der Kugel-Vorrat fliegt zu den Gegnern
			_vampire_fire_missiles()
		VAMP_MELEE_ID:
			# Blutbersten: der Schild explodiert. Ohne Schild verpufft nichts,
			# die Abklingzeit startet dann nicht.
			if not _vamp_melee_burst():
				ability_timer = 0.0
				emit_signal("ability_cooldown_updated", 0.0, ability_max_cooldown)
		"zeitschlaeger":
			# Zeitblase: Kuppel, in der Gegner und Kugeln langsam werden
			_spawn_time_bubble()
		FLOCKE_ID:
			# Gletscherlanze: Eisstrahl in Zielrichtung, endet in einer Eisnova
			_flocke_lance()

	# Turm-Talent: Die SpezialfÃƒÂ¤higkeit platziert zusÃƒÂ¤tzlich einen Turm.
	if tower_enabled:
		_spawn_tower()

# ============================================================
# Nahkampfwaffe (Taste E)
# ============================================================

# Läuft nur dort, wo der Eber simuliert wird (Offline, Host). Clients sehen
# den Schlag über melee_seq im Snapshot.
# aim_override (Auto-Angriff) zielt auf einen Gegner statt auf den Zeiger.
func melee_attack(aim_override: Vector2 = Vector2.ZERO) -> void:
	if not can_control() or stun_timer > 0.0 or is_replica or not is_melee:
		return
	if melee_cooldown_timer > 0.0:
		return
	# Klinge: Solange das Schwert als Bumerang fliegt, gibt es keinen Hieb.
	if is_instance_valid(active_boomerang) and active_boomerang.is_active():
		return
	melee_cooldown_timer = melee_cooldown
	if powerup_auto_attack_timer > 0.0:
		melee_cooldown_timer *= POWERUP_AUTO_ATTACK_COOLDOWN_MULT
	var dir := aim_direction.normalized()
	if aim_override.length_squared() > 0.01:
		dir = aim_override.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	melee_swing_dir = dir
	melee_swing_seq += 1
	_play_melee_swing(melee_weapon, dir)
	var power := 1.0
	# Klinge: jeder dritte Hieb in Folge ist ein starker Stoß.
	if Global.get_player_hero_id(player_index) == "klinge" and boar_timer <= 0.0:
		if klinge_combo >= 2:
			power = KLINGE_COMBO_MULT
			klinge_combo = 0
			_fx("sound", {"snd": ["slash", 0.1, 4.0]})
		else:
			klinge_combo += 1
		klinge_combo_timer = KLINGE_COMBO_WINDOW
	_melee_strike(dir, power)
	# Angriffe verraten Unsichtbare: in der Nachtjagd nur kurz, sonst ganz.
	_reveal_from_stealth(true)
	_bush_reveal()
	if melee_echo:
		melee_echo_timer = MELEE_ECHO_DELAY
		melee_echo_dir = dir

# Phantom-Passiv "Hinterhalt" und der erste Treffer der Nachtjagd.
func _melee_ambush_mult(target: Node2D, dir: Vector2) -> float:
	if Global.get_player_hero_id(player_index) != "phantom":
		return 1.0
	if not (target is Player):
		return 1.0 + (PHANTOM_BACKSTAB_BONUS if is_invisible() else 0.0)
	var mult := 1.0
	var from_behind: bool = target.aim_direction.dot(dir) > 0.3
	if is_invisible() or from_behind:
		mult += PHANTOM_BACKSTAB_BONUS
	# Der erste Nachtjagd-Treffer ersetzt den Hinterhalt-Bonus, er stapelt nicht.
	if hunt_timer > 0.0 and hunt_first_hit:
		mult = maxf(mult, PHANTOM_HUNT_FIRST_HIT_MULT)
	return mult

# Ein einzelner Schlag. power skaliert Schaden und Rückstoß (Nachschlag < 1.0).
func _melee_strike(dir: Vector2, power: float) -> void:
	var data := Global.get_melee_weapon_data(melee_weapon)
	var base_damage := float(data["damage"]) * melee_damage_mult * powerup_damage_mult * power
	var knockback := float(data["knockback"]) * melee_knockback_mult * power
	var wall_stun := float(data["wall_stun"]) + melee_wall_stun_bonus
	var thrust := float(data["arc_deg"]) <= 0.0
	if melee_parry:
		_melee_parry(dir)
	_melee_hit_objects(dir, base_damage, knockback)
	_melee_hit_pinatas(dir, base_damage, knockback)
	var targets := _melee_targets(dir)
	var dealt := 0.0
	for p in targets:
		# Stich stößt in Stichrichtung, Bögen und Flegel radial vom Eber weg.
		var push: Vector2 = dir if thrust else (p.global_position - global_position).normalized()
		if push.length_squared() < 0.01:
			push = dir
		push = (push + Vector2(0.0, -MELEE_KNOCKBACK_LIFT)).normalized()
		var damage := base_damage * _melee_ambush_mult(p, dir)
		# Bastion-Evolution "Kettenschlag": der Hieb nach dem Haken trifft doppelt.
		if chain_hit_timer > 0.0:
			damage *= BASTIONEVO_CHAIN_MULT
		# Gnadenstoß: Mehrschaden gegen angeschlagene Gegner.
		if melee_execute_bonus > 0.0 and p.max_health > 0.0 \
				and p.current_health / p.max_health <= MELEE_EXECUTE_THRESHOLD:
			damage *= 1.0 + melee_execute_bonus
		var was_blocking: bool = p.is_blocking
		var before: float = p.current_health + p.current_shield
		Player.damage_with_cause(p, damage, push * knockback, "melee", self)
		dealt += maxf(0.0, before - (maxf(p.current_health, 0.0) + p.current_shield))
		if hunt_timer > 0.0:
			if dealt > 0.0:
				hunt_first_hit = false
			# Evolution "Blutspur": ein Kill in der Nachtjagd verkürzt die Ulti-Abklingzeit.
			if p.current_health <= 0.0 and _has_ability_evolution("phantom_hunt_blood"):
				ult_timer = maxf(0.0, ult_timer - ult_max_cooldown * PHANTOM_BLOOD_REFUND)
		var landed: bool = not was_blocking and not p.is_invulnerable and p.current_health > 0.0
		if landed:
			if wall_stun > 0.0 or melee_wall_slam > 0.0:
				p.melee_wall_stun_timer = MELEE_WALL_STUN_WINDOW
				p.melee_wall_stun_duration = maxf(wall_stun, 0.2)
				p.wall_slam_damage = melee_wall_slam
				p.wall_slam_shield = 0.0
				p.wall_slam_source = self if melee_wall_slam > 0.0 else null
			if melee_freeze > 0.0:
				p.apply_freeze(melee_freeze, self)
			if melee_poison_stacks > 0:
				p.apply_poison(melee_poison_stacks, poison_damage_per_tick, self)
			if melee_burn_stacks > 0:
				p.apply_burn(melee_burn_stacks, burn_damage_per_tick, self)
			if melee_stun > 0.0:
				p.apply_stun(melee_stun, self)
			# Kältepanzer des Getroffenen: Der Angreifer wird verlangsamt.
			if p is Player and (p as Player).chill_on_melee_hit > 0.0:
				apply_freeze((p as Player).chill_on_melee_hit)
		if (landed or p.is_time_frozen()) and Global.get_player_hero_id(player_index) == "zeitschlaeger":
			_zeit_register_hit(p)
		_spawn_blade_hit_spark(p.global_position + lift_of(p))
	if not targets.is_empty():
		chain_hit_timer = 0.0
		_on_boar_hit()
	if melee_chain_lightning and not targets.is_empty():
		dealt += _melee_chain_lightning(targets, base_damage * MELEE_CHAIN_DAMAGE_MULT)
	# Match-Statistik: tatsächlich angekommener Nahkampfschaden (inkl. Kettenblitz).
	if dealt > 0.0:
		Global.add_match_stat(player_index, "melee_damage", dealt)
	if not targets.is_empty():
		Global.add_match_stat(player_index, "melee_hits", float(targets.size()))
	if dealt > 0.0 and melee_lifesteal > 0.0:
		heal(dealt * melee_lifesteal)
	if not targets.is_empty():
		_fx("sound", {"snd": ["hit", 0.15, 0.0], "shake": clampf(base_damage * 0.006, 0.08, 0.3), "ss": player_index})

# Hochspannung/Kettenblitz: vom ersten Treffer springt ein Blitz auf den nächsten
# weiteren Gegner. Mit Kettenblitz (melee_chain_return) chain_jumps Sprünge und
# ohne weiteren Gegner einmal zurück aufs getroffene Ziel.
func _melee_chain_lightning(hit_targets: Array, damage: float) -> float:
	var origin: Node2D = hit_targets[0]
	if not is_instance_valid(origin):
		return 0.0
	var jumps: int = maxi(1, chain_jumps) if melee_chain_return else 1
	var exclude: Array = hit_targets.duplicate()
	var from_pos: Vector2 = origin.global_position
	var returned := false
	var dealt := 0.0
	for _jump in range(jumps):
		var best = _nearest_chain_target(from_pos, MELEE_CHAIN_RADIUS, exclude)
		var is_return := false
		if best == null and melee_chain_return and not returned and _is_chain_target_alive(origin):
			best = origin
			returned = true
			is_return = true
		if best == null:
			break
		var target_pos: Vector2 = best.global_position
		var before: float = best.current_health + best.current_shield
		Player.damage_with_cause(best, damage, Vector2.ZERO, "chain", self)
		best.apply_stun(maxf(0.15, melee_stun), self)
		# Rücksprung aufs selbe Ziel: Bogen vom Eber aus, sonst wäre er unsichtbar.
		var arc_from: Vector2 = global_position if is_return else from_pos
		_spawn_lightning_arc(arc_from, target_pos)
		dealt += maxf(0.0, before - (maxf(best.current_health, 0.0) + best.current_shield))
		exclude.append(best)
		from_pos = target_pos
	return dealt

# Lebt ein Kettenblitz-Ziel (gegnerischer Eber oder Horden-Gegner) noch?
func _is_chain_target_alive(n) -> bool:
	if not is_instance_valid(n):
		return false
	if n is Player:
		return not (n as Player).is_dead and (n as Player).current_health > 0.0
	if n is HordeEnemy:
		return (n as HordeEnemy).is_alive()
	return false

# Nächstes Ziel für einen Kettenblitz: gegnerische Eber und im Horden-Modus
# auch Horden-Gegner (Wölfe, Bären …). exclude = schon getroffene Ziele.
func _nearest_chain_target(from_pos: Vector2, radius: float, exclude: Array) -> Node2D:
	var best: Node2D = null
	var best_dist := radius
	for p in get_tree().get_nodes_in_group("player"):
		if not (p is Player) or p == self or exclude.has(p) or not is_instance_valid(p):
			continue
		if p.team_id == team_id or p.current_health <= 0.0 or not p.visible:
			continue
		var d: float = from_pos.distance_to(p.global_position)
		if d < best_dist:
			best_dist = d
			best = p
	if HordeDirector.is_active():
		for node in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
			var e := node as HordeEnemy
			if e == null or exclude.has(e) or not e.is_alive() or e.is_replica:
				continue
			var d: float = from_pos.distance_to(e.global_position)
			if d < best_dist:
				best_dist = d
				best = e
	return best

# Parade: gegnerische Projektile im Schlagbereich fliegen zurück wie beim Block.
func _melee_parry(dir: Vector2) -> void:
	var reach := _melee_reach_px()
	var half_arc := deg_to_rad(_melee_arc_deg()) * 0.5
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		var to_b: Vector2 = b.global_position - global_position
		if to_b.length() > reach:
			continue
		if half_arc < PI and absf(dir.angle_to(to_b)) > maxf(half_arc, deg_to_rad(30.0)):
			continue
		b.shooter = self
		b.target_enemy = _homing_target()
		b.velocity = dir * maxf(b.velocity.length(), bullet_speed) * 1.2
		b.modulate = Color(1.0, 0.75, 0.4)
		_fx("sound", {"snd": ["bounce", 0.3, 3.0]})

# Parade (automatisch): Richtung zum nächsten gegnerischen Projektil, das in
# Schlagreichweite ist und auf den Eber zufliegt. ZERO = nichts zu parieren.
func _melee_parry_target_dir() -> Vector2:
	var reach := _melee_reach_px()
	var best_dir := Vector2.ZERO
	var best_dist := INF
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		var to_b: Vector2 = b.global_position - global_position
		var dist := to_b.length()
		if dist > reach or dist >= best_dist:
			continue
		# Nur Projektile, die sich nähern (wegfliegende ignorieren).
		if b.velocity.dot(-to_b) <= 0.0:
			continue
		best_dist = dist
		best_dir = to_b
	return best_dir

# Kisten, Fässer, zerstörbare Blöcke, Ranken, Herz-Blöcke und gegnerische
# Türme im Schlagbereich bekommen einen Treffer wie von einem Projektil.
func _melee_hit_objects(dir: Vector2, damage: float, knockback: float) -> void:
	var reach := _melee_reach_px()
	var arc_deg := _melee_arc_deg()
	var half_arc := deg_to_rad(arc_deg) * 0.5
	var thrust := arc_deg <= 0.0
	var thrust_half_width := _melee_thrust_half_width()
	var space := get_world_2d().direct_space_state
	var circle := CircleShape2D.new()
	# Halbes Feld Zuschlag, damit Objekte am Rand der Reichweite noch zählen.
	circle.radius = reach + MELEE_OBJECT_SLACK
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 1 | Companion.TOWER_COLLISION_LAYER
	query.exclude = [get_rid()]
	var proxy := MeleeHitProxy.new()
	proxy.shooter = self
	proxy.velocity = dir * 600.0
	proxy.damage = damage
	var done: Array = []
	# Voxel-Fels: Strahl in Schlagrichtung, Krater am Auftreffpunkt.
	var rock_ray := PhysicsRayQueryParameters2D.create(global_position, global_position + dir.normalized() * (reach + MELEE_OBJECT_SLACK), 1)
	rock_ray.exclude = [get_rid()]
	var rock_hit := space.intersect_ray(rock_ray)
	if not rock_hit.is_empty() and rock_hit.collider != null and rock_hit.collider.has_method("hit_rock"):
		rock_hit.collider.hit_rock(rock_hit.position, damage * 1.3, dir)
	for hit in space.intersect_shape(query, 64):
		var obj = hit.get("collider")
		if obj == null or not is_instance_valid(obj) or done.has(obj):
			continue
		if not (obj.has_method("hit_tile") or obj.has_method("hit_crate") or obj.has_method("hit_barrel") \
				or obj.has_method("hit_block") or obj.has_method("take_tower_damage")):
			continue
		var obj_pos: Vector2 = obj.global_position
		if obj is DruidWall:
			# Lange Rankenwand: zählt der nächste Punkt der Wand, nicht ihre Mitte.
			obj_pos = (obj as DruidWall).closest_point(global_position)
		var to_obj: Vector2 = obj_pos - global_position
		if thrust:
			var along := to_obj.dot(dir)
			if along < -MELEE_OBJECT_SLACK or along > reach + MELEE_OBJECT_SLACK \
					or absf(to_obj.cross(dir)) > thrust_half_width + MELEE_OBJECT_SLACK:
				continue
		else:
			if to_obj.length() > reach + MELEE_OBJECT_SLACK:
				continue
			if half_arc < PI and to_obj.length() > MELEE_OBJECT_SLACK * 2.0:
				var slack := atan2(MELEE_OBJECT_SLACK, maxf(1.0, to_obj.length()))
				if absf(dir.angle_to(to_obj)) > half_arc + slack:
					continue
		# Nur das vorderste Objekt: Was hinter einer Wand oder einem anderen
		# Block liegt, wird nicht getroffen.
		var ray := PhysicsRayQueryParameters2D.create(global_position, obj_pos, 1)
		ray.exclude = [get_rid(), obj.get_rid()]
		if not space.intersect_ray(ray).is_empty():
			continue
		done.append(obj)
		if obj.has_method("hit_tile_at"):
			# Rankenwand: das Segment, das dem Schlag am nächsten liegt.
			obj.hit_tile_at(damage, obj_pos)
		elif obj.has_method("hit_tile"):
			obj.hit_tile(damage)
		elif obj.has_method("hit_crate"):
			obj.hit_crate(proxy)
			if obj is RigidBody2D:
				obj.apply_impulse(to_obj.normalized() * knockback * 0.25 + Vector2(0.0, -60.0), Vector2.ZERO)
		elif obj.has_method("hit_barrel"):
			proxy.velocity = to_obj.normalized() * 600.0
			obj.hit_barrel(proxy)
			if obj is RigidBody2D:
				obj.apply_impulse(to_obj.normalized() * knockback * 0.25, Vector2.ZERO)
		elif obj.has_method("hit_block"):
			obj.hit_block(self)
		elif obj.has_method("take_tower_damage"):
			obj.take_tower_damage(damage, self)
		_spawn_blade_hit_spark(obj_pos)
	proxy.free()

# Reichweite des Schlags ab dem eigenen Mittelpunkt (ohne Zielradius).
func _melee_reach_px() -> float:
	var data := Global.get_melee_weapon_data(melee_weapon)
	return MELEE_BODY_RADIUS * scale.x \
		+ (float(data["range_tiles"]) + melee_range_bonus) * melee_range_mult * Global.MELEE_TILE_SIZE \
		* _melee_size_factor()

# Größere Eber (Karten, Mini-Chaos) schlagen weiter, kleinere kürzer.
# 1.0 bei normaler Größe (BASE_CHARACTER_SCALE).
func _melee_size_factor() -> float:
	return maxf(0.1, scale.x / BASE_CHARACTER_SCALE)

func _melee_thrust_half_width() -> float:
	return (MELEE_THRUST_HALF_WIDTH + melee_arc_bonus * 0.4) * _melee_size_factor()

# Voller Schlagbogen in Grad; 0 = Stich.
func _melee_arc_deg() -> float:
	var arc := float(Global.get_melee_weapon_data(melee_weapon)["arc_deg"])
	if arc <= 0.0:
		return 0.0
	return minf(360.0, arc + melee_arc_bonus)

# Alle gegnerischen Eber, die Reichweite und Winkel der Waffe treffen und
# nicht hinter einer Wand stehen.
func _melee_targets(dir: Vector2) -> Array:
	var result: Array = []
	var arc_deg := _melee_arc_deg()
	var half_arc := deg_to_rad(arc_deg) * 0.5
	var thrust := arc_deg <= 0.0
	# Breiter Schwung verbreitert beim Stich den Stoßkanal.
	var thrust_half_width := _melee_thrust_half_width()
	var own_radius := MELEE_BODY_RADIUS * scale.x
	var own_reach := _melee_reach_px()
	var space := get_world_2d().direct_space_state
	for p in get_tree().get_nodes_in_group("player"):
		if p == self or not is_instance_valid(p) or p.current_health <= 0.0 or not p.visible:
			continue
		if p.team_id == team_id:
			continue
		var target_radius: float = MELEE_BODY_RADIUS * p.scale.x
		if not _melee_zone_contains(dir, p.global_position - global_position, target_radius,
				own_reach, half_arc, thrust, thrust_half_width, own_radius):
			continue
		# Wände blockieren den Schlag.
		var query := PhysicsRayQueryParameters2D.create(global_position, p.global_position, 1)
		query.exclude = [get_rid(), p.get_rid()]
		if not space.intersect_ray(query).is_empty():
			continue
		result.append(p)
	# Horden-Modus: Gegner (Wölfe, Bären …) treffen wie gegnerische Eber.
	if HordeDirector.is_active():
		for node in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
			var e := node as HordeEnemy
			if e == null or not e.is_alive() or e.is_replica:
				continue
			if not _melee_zone_contains(dir, e.global_position - global_position, e.radius,
					own_reach, half_arc, thrust, thrust_half_width, own_radius):
				continue
			var ray := PhysicsRayQueryParameters2D.create(global_position, e.global_position, 1)
			ray.exclude = [get_rid()]
			if not space.intersect_ray(ray).is_empty():
				continue
			result.append(e)
	return result

# Liegt ein Ziel (Abstand to_target, Radius target_radius) in der Schlagfläche?
func _melee_zone_contains(dir: Vector2, to_target: Vector2, target_radius: float, own_reach: float,
		half_arc: float, thrust: bool, thrust_half_width: float, own_radius: float) -> bool:
	var reach := own_reach + target_radius
	if thrust:
		# Gerader Stich: entlang der Zielrichtung, schmaler Streifen.
		var along := to_target.dot(dir)
		var side := absf(to_target.cross(dir))
		return along >= -target_radius and along <= reach and side <= thrust_half_width + target_radius
	if to_target.length() > reach:
		return false
	# Sehr nahe Ziele zählen immer, sonst entscheidet der Winkel.
	if half_arc < PI and to_target.length() > own_radius + target_radius:
		# Der Körperradius verbreitert den Winkel etwas, damit Treffer am
		# Bogenrand nicht vom Mittelpunkt abhängen.
		var slack := atan2(target_radius, maxf(1.0, to_target.length()))
		if absf(dir.angle_to(to_target)) > half_arc + slack:
			return false
	return true

# Piñata-Lama (Modifier): bekommt Nahkampfschaden wie von einem Schuss,
# zählt damit auch für die Extrakarte. Wände blockieren wie bei Ebern.
func _melee_hit_pinatas(dir: Vector2, damage: float, knockback: float) -> void:
	var arc_deg := _melee_arc_deg()
	var thrust := arc_deg <= 0.0
	var own_reach := _melee_reach_px()
	var own_radius := MELEE_BODY_RADIUS * scale.x
	var space := get_world_2d().direct_space_state
	for lama in get_tree().get_nodes_in_group("pinata"):
		if not is_instance_valid(lama) or not lama.visible or not lama.has_method("take_damage"):
			continue
		var center: Vector2 = lama.get_hit_center() if lama.has_method("get_hit_center") else lama.global_position
		var to_target := center - global_position
		if not _melee_zone_contains(dir, to_target, PINATA_HIT_RADIUS, own_reach,
				deg_to_rad(arc_deg) * 0.5, thrust, _melee_thrust_half_width(), own_radius):
			continue
		var query := PhysicsRayQueryParameters2D.create(global_position, center, 1)
		query.exclude = [get_rid(), lama.get_rid()]
		if not space.intersect_ray(query).is_empty():
			continue
		var push: Vector2 = dir if thrust else to_target.normalized()
		if push.length_squared() < 0.01:
			push = dir
		push = (push + Vector2(0.0, -MELEE_KNOCKBACK_LIFT)).normalized()
		lama.take_damage(damage, push * knockback, self)
		_spawn_blade_hit_spark(center)

# Reichweite bis zum Mittelpunkt eines Gegners (für Bots).
func get_melee_reach() -> float:
	return _melee_reach_px() + MELEE_BODY_RADIUS * scale.x

# Auto-Angriff-Powerup: nächster Gegner in Reichweite mit freier Sicht.
# Bogen und Zeiger spielen keine Rolle, geschlagen wird in seine Richtung.
func _melee_auto_target_dir() -> Vector2:
	var best_dir := Vector2.ZERO
	var best_dist := INF
	var own_reach := _melee_reach_px()
	var space := get_world_2d().direct_space_state
	for p in get_tree().get_nodes_in_group("player"):
		# Auto-Angriff zielt nicht auf Unsichtbare (Powerup).
		if p == self or not is_instance_valid(p) or p.current_health <= 0.0 or not p.visible or p.is_invisible():
			continue
		if p.team_id == team_id:
			continue
		var to_target: Vector2 = p.global_position - global_position
		var dist := to_target.length()
		if dist > own_reach + MELEE_BODY_RADIUS * p.scale.x or dist >= best_dist:
			continue
		var query := PhysicsRayQueryParameters2D.create(global_position, p.global_position, 1)
		query.exclude = [get_rid(), p.get_rid()]
		if not space.intersect_ray(query).is_empty():
			continue
		best_dist = dist
		best_dir = to_target
	return best_dir

## Läuft gerade ein Nahkampf-Schlag-Effekt? Dann blendet die Voxel-Figur
## ihre gehaltene Waffe aus, weil der Effekt sie in Bewegung zeichnet.
func is_melee_swinging() -> bool:
	return Time.get_ticks_msec() < _melee_swing_visual_until_ms

func _play_melee_swing(weapon_id: String, dir: Vector2) -> void:
	if not is_inside_tree():
		return
	var fx = MELEE_SWING_SCRIPT.new()
	fx.weapon = Global.normalize_melee_weapon(weapon_id)
	fx.direction = dir
	fx.reach = _melee_reach_px()
	fx.arc_deg = _melee_arc_deg()
	fx.thrust_half_width = _melee_thrust_half_width()
	fx.glow_color = wand_tip_color
	fx.follow = self
	_add_round_effect(fx)
	fx.global_position = global_position
	SoundManager.play_sound("slash", 0.15, -2.0 if weapon_id == "hammer" else 0.0)
	# Die gehaltene Waffe verschwindet, solange der Schlag-Effekt sie zeigt
	# (2D-Lötkolben hier, Voxel-Waffe über is_melee_swinging()).
	_melee_swing_visual_until_ms = Time.get_ticks_msec() + int(fx.duration * 1000.0)
	# In der Arena bleibt der 2D-Lötkolben immer aus (_setup_arena_body),
	# sonst schwebt er nach dem ersten Schlag neben dem Voxel-Eber herum.
	if wand != null and is_instance_valid(wand) and not ArenaMode.active:
		wand.visible = false
		var tw := create_tween()
		tw.tween_interval(fx.duration)
		tw.tween_callback(func():
			if is_instance_valid(wand) and not ArenaMode.active:
				wand.visible = true
		)

# Hammer: Wer kurz nach dem Treffer gegen eine Wand oder Decke prallt, ist betäubt.
func _check_melee_wall_stun() -> void:
	if melee_wall_stun_timer <= 0.0:
		return
	if not (is_on_wall() or is_on_ceiling()):
		return
	melee_wall_stun_timer = 0.0
	apply_stun(melee_wall_stun_duration)
	# Wandschlag (Nova) und Prellbock (Bastion): Schaden bzw. Schild für den Verursacher.
	var source := wall_slam_source
	if is_instance_valid(source) and source is Player:
		if wall_slam_damage > 0.0:
			source._ability_hit(self, wall_slam_damage, Vector2.ZERO)
		if wall_slam_shield > 0.0 and source.current_health > 0.0:
			source.current_shield = minf(source.current_shield + wall_slam_shield, maxf(source.max_shield, wall_slam_shield))
			source.emit_signal("health_changed", source.current_health, source.max_health, source.current_shield, source.max_shield)
	wall_slam_damage = 0.0
	wall_slam_shield = 0.0
	wall_slam_source = null
	velocity.x *= -0.15
	_fx("sound", {"snd": ["bounce", 0.1, -3.0], "shake": 0.2, "ss": player_index})
	_spawn_blade_hit_spark(global_position)

# ============================================================
# Standard-Block (Taste Q)
# ============================================================

func start_block() -> void:
	if not can_control() or stun_timer > 0.0:
		return
	if is_blocking or block_cooldown_timer > 0.0:
		return

	is_blocking = true
	block_timer = block_duration
	block_cooldown_timer = 0.0
	block_cd_display_tenths = -1
	block_hits_left = block_max_hits
	_block_last_hit_ms = -1000
	_block_last_hit_source = 0
	if shield_dome_node:
		shield_dome_node.show_dome(_block_dome_color())
	_fx("sound", {"snd": ["shield", 0.2, 0.0]})
	_trigger_block_effects()
	emit_signal("block_state_changed", true, block_cooldown_timer, block_cooldown)

func _end_block() -> void:
	is_blocking = false
	block_timer = 0.0
	# Der Cooldown beginnt erst nach dem Block, nicht schon beim Aktivieren.
	block_cooldown_timer = block_cooldown
	block_cd_display_tenths = -1
	if shield_dome_node:
		shield_dome_node.hide_dome()
	emit_signal("block_state_changed", false, block_cooldown_timer, block_cooldown)

# Ein Treffer auf die aktive Barriere (Schaden oder abgewehrte Kugel).
# Zählt die Haltbarkeit herunter; beim letzten Treffer zerbricht sie.
# Nur dort, wo simuliert wird; Clients sehen Puls und Bruch über NetFx.
# source bleibt untypisiert: Schütze/Angreifer kann schon freigegeben sein
# (z. B. Drohne oder Spieler nach Rundenende), und ein freigegebenes Objekt
# an einem typisierten Object-Parameter bricht den Aufruf ab.
func _barrier_absorb_hit(from_pos: Vector2, source, amount: float) -> void:
	if not is_blocking:
		return
	var dir := from_pos - global_position
	var now := Time.get_ticks_msec()
	var source_id: int = source.get_instance_id() if is_instance_valid(source) else 0
	var counts := amount >= BLOCK_HIT_MIN_DAMAGE \
		and not (source_id == _block_last_hit_source and now - _block_last_hit_ms < BLOCK_HIT_MERGE_MS)
	if counts:
		_block_last_hit_ms = now
		_block_last_hit_source = source_id
		block_hits_left -= 1
	if block_hits_left <= 0:
		_break_barrier(dir)
		return
	var left := float(block_hits_left) / float(maxi(1, block_max_hits))
	_pulse_block_shield(0.16, dir, left)

func _break_barrier(dir: Vector2) -> void:
	_fx("barrier_break", NetFx.with_sound({"p": global_position, "c": _block_dome_color(),
		"d": dir.normalized() if dir.length_squared() > 0.01 else Vector2.ZERO, "s": player_index,
		"shake": 0.3, "ss": player_index}, "barrier_break", 0.12, 1.0))
	if shield_dome_node:
		shield_dome_node.hide_dome(true)
	_end_block()

# Barrieren-Kugel an is_blocking angleichen (auch auf Replikas per Snapshot).
func _sync_barrier_dome() -> void:
	if shield_dome_node == null:
		return
	if not is_blocking:
		_barrier_broken_hold = false
	if is_blocking and not _barrier_broken_hold:
		if not shield_dome_node.active:
			shield_dome_node.show_dome(_block_dome_color())
		else:
			shield_dome_node.color = _block_dome_color()
	elif shield_dome_node.active:
		shield_dome_node.hide_dome(_barrier_broken_hold)

# Client: der Host meldet den Bruch (NetFx "barrier_break").
func on_network_barrier_break() -> void:
	if not is_replica:
		return
	_barrier_broken_hold = true
	if shield_dome_node:
		shield_dome_node.hide_dome(true)

# Karten-Effekte, die beim Aktivieren des Blocks ausgelÃƒÂ¶st werden.
func _trigger_block_effects() -> void:
	if block_knockback_radius > 0.0 and block_knockback_force > 0.0:
		for p in _opponents_within(global_position, block_knockback_radius):
			var dir: Vector2 = (p.global_position - global_position).normalized()
			p.apply_knockback(dir * block_knockback_force)
	if block_bomb:
		_spawn_block_bomb()
	if block_heal_zone:
		_spawn_block_heal_zone()
	if block_mine:
		_spawn_block_mine()

# Minenleger: Mine fällt vom Spieler zu Boden. Nur der Host simuliert sie,
# Clients bekommen sie über den Snapshot.
func _spawn_block_mine() -> void:
	if is_replica or get_parent() == null:
		return
	var own: Array = []
	for m in get_tree().get_nodes_in_group("block_mine"):
		if is_instance_valid(m) and not m.is_queued_for_deletion() and m.owner_player == self:
			own.append(m)
	# Älteste Minen verschwinden, damit niemand das Feld zupflastert.
	while own.size() >= BLOCK_MINE_MAX_ACTIVE:
		own.pop_front().discard()
	var mine := BlockMine.new()
	mine.setup(self, block_mine_damage, block_mine_radius, block_mine_instant)
	mine.position = global_position
	mine.ground_z = _arena_ground_at(global_position)
	get_parent().add_child(mine)
	mine.global_position = global_position

func _spawn_block_bomb() -> void:
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.55, 0.15, 0.9),
		1.0, 7.0, 0.25, 0.3), "explosion", 0.2, 1.0))
	Seesaw.blast_all(get_tree(), global_position, 130.0, 1.0)
	for p in _opponents_within(global_position, 130.0):
		var dir: Vector2 = (p.global_position - global_position).normalized()
		Player.deal_side_damage(p, block_bomb_damage, dir * 480.0, self)

func _spawn_block_heal_zone() -> void:
	block_heal_pos = global_position
	block_heal_timer = 2.5
	block_heal_tick = 0.0
	# Radius entspricht der Heilreichweite (110) im Block-Heil-Tick.
	spawn_effect_zone(EffectZone.Kind.HEAL, block_heal_pos, 110.0, block_heal_timer, {"visual_only": true})

# Wird auch von Rückstoß-Karten genutzt; ein aktiver Block dämpft den Stoß.
func apply_knockback(force: Vector2) -> void:
	if is_blocking:
		force *= 0.2
	if force.length_squared() > 1.0:
		var control_time := clampf(
			force.length() / KNOCKBACK_TIMER_FORCE_DIVISOR,
			KNOCKBACK_TIMER_MIN,
			KNOCKBACK_TIMER_MAX
		)
		knockback_timer = maxf(knockback_timer, control_time)
	velocity += force

func _block_dome_color() -> Color:
	if block_reflect_damage_add > 0.0:
		return Color(0.75, 0.45, 1.0, 0.75)
	if block_bomb:
		return Color(1.0, 0.55, 0.2, 0.75)
	if block_knockback_radius > 0.0:
		return Color(0.4, 0.9, 1.0, 0.75)
	return Color(0.3, 0.8, 1.0, 0.7)

# shake > 0: Clients wackeln mit der Kamera wie der Host.
# dir = Richtung zum Einschlag, hits_left = verbleibende Haltbarkeit 0..1.
func _pulse_block_shield(shake: float = 0.0, dir: Vector2 = Vector2.ZERO, hits_left: float = 1.0) -> void:
	_net_player_fx("_pulse_block_shield", [0.0, dir, hits_left], {"shake": shake, "ss": player_index})
	SoundManager.play_sound("bounce", 0.2, 2.0)
	if shield_dome_node and not _barrier_broken_hold:
		if not shield_dome_node.active:
			shield_dome_node.show_dome(_block_dome_color())
		shield_dome_node.hit(dir, hits_left)

# Liefert nur einen gÃƒÂ¼ltigen, lebenden Gegner. Verhindert Zuweisungen an
# bereits freigegebene Player-Objekte (z. B. nach einem Tod).
func _valid_opponent() -> Player:
	if is_instance_valid(opponent) and opponent.current_health > 0.0 and opponent.team_id != team_id:
		return opponent
	return null

# Ziel für zielsuchende Kugeln: ein aktiver Köder des Gegners lockt sie an.
func _homing_target() -> Node2D:
	if HordeDirector.is_active():
		return HordeDirector.current.nearest_enemy_to(global_position + aim_direction.normalized() * 220.0, 900.0)
	var target := _valid_opponent()
	return target.get_lure_target() if target != null else null

func _trigger_rocket_impact() -> void:
	var radius := ROCKET_IMPACT_RADIUS * ability_radius_mult
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.4, 0.1, 0.9),
		1.0, 9.0 * ability_radius_mult, 0.3, 0.3), "explosion", 0.2, -2.0))
	Seesaw.blast_all(get_tree(), global_position, radius, 1.4)

	if (opponent and is_instance_valid(opponent)) or HordeDirector.is_active():
		for p in _opponents_within(global_position, radius):
			var dist = global_position.distance_to(p.global_position)
			var falloff = 1.0 - (dist / radius)
			_ability_hit(p, ROCKET_IMPACT_DAMAGE * ability_damage_mult * falloff, (p.global_position - global_position).normalized() * ROCKET_IMPACT_KNOCKBACK)

	# Evolution "Napalm-Landung": große Feuerfläche am Einschlagsort.
	if _has_ability_evolution("ignis_napalm"):
		spawn_effect_zone(EffectZone.Kind.FIRE, global_position, IGNIS_NAPALM_RADIUS * ability_radius_mult, IGNIS_NAPALM_DURATION * ability_duration_mult, {
			"tick_interval": 0.45,
			"burn_stacks": 2,
			"burn_damage": burn_damage_per_tick * ability_damage_mult,
		})
	# Evolution "Splitterlandung": Splitterbomben fliegen in alle Richtungen.
	if _has_ability_evolution("ignis_splitter"):
		spawn_cluster_bomblets(global_position, true)

# --- Volt: Blitzschritt (Dash), Kugelblitz (Fähigkeit), Überladung (Ulti) ---

# Dash als kurzer Teleport. Gelände stoppt ihn vor der Wand.
func _volt_blink_dash() -> void:
	var start := global_position
	var wish := _clamp_to_map(start + dash_dir * VOLT_DASH_DISTANCE * ability_range_mult)
	var target := _free_teleport_target(start, wish)
	_fx("zap", NetFx.with_sound(NetFx.zap_args(start, target, Color(1.0, 1.0, 0.3, 0.9),
		3.0, 0.18, 2, 10.0), "teleport", 0.1, -2.0))
	global_position = target
	# Schwung in Blinkrichtung mitnehmen, aber nicht fallen wie ein Stein.
	velocity = Vector2(dash_dir.x * move_speed, minf(velocity.y, 0.0) * 0.3)
	is_invulnerable = true
	ability_invuln_timer = maxf(ability_invuln_timer, VOLT_DASH_INVULN)
	# Evolution "Kettenblink": Blitz auf den nächsten Gegner am Ziel.
	if _has_ability_evolution("volt_chain"):
		var nearest: Player = null
		var best := INF
		for p in _opponents_within(target, VOLTEVO_CHAIN_RADIUS * ability_radius_mult):
			var d: float = target.distance_to(p.global_position)
			if d < best:
				best = d
				nearest = p
		if nearest != null:
			_ability_hit(nearest, bullet_damage * 0.45 * _ability_mult_no_weapon(), Vector2.ZERO)
			nearest.apply_stun(0.1)
			_spawn_lightning_arc(target, nearest.global_position)
	# Evolution "Gewitterspur": der Ankunftspunkt wird zur Blitzzone.
	if _has_ability_evolution("volt_storm"):
		spawn_lightning_zone(target, true)

func _spawn_ball_lightning() -> void:
	if is_replica or get_parent() == null:
		return
	var dir := aim_direction.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	var orb := BallLightning.new()
	orb.owner_player = self
	orb.team_id = team_id
	orb.velocity = dir * VOLT_ORB_SPEED
	orb.duration = VOLT_ORB_DURATION * ability_duration_mult
	orb.radius = VOLT_ORB_RADIUS * ability_radius_mult
	orb.tick_interval = VOLT_ORB_TICK
	orb.damage = VOLT_ORB_DAMAGE * ability_damage_mult
	orb.slow = VOLT_ORB_SLOW * ability_duration_mult
	orb.burst = _has_ability_evolution("volt_orb_burst")
	orb.burst_radius = VOLTEVO_BURST_RADIUS * ability_radius_mult
	orb.burst_damage = VOLTEVO_BURST_DAMAGE * ability_damage_mult
	orb.burst_stun = VOLTEVO_BURST_STUN
	if ArenaMode.active:
		orb.arena_z = arena_z
	orb.position = muzzle.global_position
	get_parent().add_child(orb)
	orb.global_position = muzzle.global_position
	active_orb = orb
	_fx("sound", {"snd": ["teleport", 0.2, -3.0]})

# Evolution "Entladung": Explosion am Ende des Kugelblitzes.
func volt_orb_burst(pos: Vector2, radius: float, damage: float, stun: float) -> void:
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(1.0, 1.0, 0.3, 0.9),
		1.0, radius / 8.0, 0.25, 0.3), "explosion", 0.2, -2.0))
	Seesaw.blast_all(get_tree(), pos, radius, 0.8)
	for p in _opponents_within(pos, radius):
		_ability_hit(p, damage, (p.global_position - pos).normalized() * 200.0)
		p.apply_stun(stun)

func _start_overcharge() -> void:
	overcharge_timer = VOLT_OVERCHARGE_DURATION * ult_duration_mult
	# Sofort feuerbereit: laufendes Nachladen endet.
	is_reloading = false
	reload_timer = 0.0
	current_ammo = max_ammo
	emit_signal("ammo_changed", current_ammo, max_ammo)
	_flash_powerup(Color(1.0, 0.95, 0.35, 1.0))
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 1.0, 0.3, 0.9),
		1.0, 7.0, 0.25, 0.25), "powerup", 0.1, 0.0))

func _end_overcharge() -> void:
	overcharge_timer = 0.0
	# Evolution "Schockring": Entladung am Ende der Überladung.
	if _has_ability_evolution("volt_ult_ring") and current_health > 0.0:
		var radius := VOLTEVO_RING_RADIUS * ability_radius_mult
		_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 1.0, 0.2, 0.9),
			1.0, radius / 8.0, 0.25, 0.25), "explosion", 0.2, 0.0))
		Seesaw.blast_all(get_tree(), global_position, radius, 1.0)
		for p in _opponents_within(global_position, radius):
			_ability_hit(p, VOLTEVO_RING_DAMAGE * ability_damage_mult,
				(p.global_position - global_position).normalized() * VOLTEVO_RING_KNOCKBACK)
			p.apply_freeze(VOLTEVO_RING_FREEZE * ability_duration_mult)

func _spawn_fire_sparks() -> void:
	# Kleiner Glutschwall (Brocken + Funken) statt eines verpixelten Kreises.
	var spark: Node2D = NetFx.FX_BURST.new()
	var args := NetFx.ring_args(Vector2.ZERO, Color(1.0, 0.45, 0.1, 0.7), 0.6, 2.0, 0.3, 0.3, 0, true)
	args["m"] = true
	spark.setup(args)
	_add_round_effect(spark)
	spark.global_position = global_position + arena_lift()

# Giftwolke von Sporenstoß (Dash) und Giftpilz. Ätzender Nebel wirkt nur bei
# Pilzwolken, Symbiose nur bei der Dash-Wolke.
func _spawn_spore_cloud(pos: Vector2, radius: float, duration: float, dps: float, from_shroom := false, ground_z := -1.0) -> void:
	var corrosive := from_shroom and _has_ability_evolution("spore_corrosive")
	var symbiosis := not from_shroom and _has_ability_evolution("spore_symbiosis")
	var cloud = Area2D.new()
	cloud.collision_layer = 4
	cloud.collision_mask = 2
	var col = CollisionShape2D.new()
	var shape = CircleShape2D.new()
	shape.radius = radius
	col.shape = shape
	cloud.add_child(col)

	_add_round_effect(cloud)
	cloud.global_position = pos
	# Wolken-Optik als Zone, damit sie auch auf Clients erscheint.
	var cloud_params := {"visual_only": true}
	if ground_z >= 0.0:
		cloud_params["gz"] = ground_z
	spawn_effect_zone(EffectZone.Kind.POISON, pos, radius, duration, cloud_params)

	# Schaden pro Sekunde statt pro Frame, damit er nicht von der Bildrate abhängt.
	# progress[1] zählt bis zum nächsten Gift-Tick von "Ätzender Nebel".
	var progress := [0.0, 0.0]
	# Die Wolke kann den Spieler überleben (Respawn in Challenges/Horde ersetzt
	# den Knoten): über die Instanz-ID prüfen, nicht über self.
	var owner_id := get_instance_id()
	var t = cloud.create_tween()
	t.tween_method(func(val: float):
		var dt: float = (val - progress[0]) * duration
		progress[0] = val
		var me := instance_from_id(owner_id) as Player
		if dt <= 0.0 or me == null or not me.is_inside_tree():
			return
		var poison_now := false
		if corrosive:
			progress[1] -= dt
			if progress[1] <= 0.0:
				progress[1] = SPORE_CORROSIVE_INTERVAL
				poison_now = true
		for p in me._opponents_within(cloud.global_position, radius):
			me._ability_hit(p, dps * dt, Vector2.ZERO)
			if poison_now:
				p.apply_poison(SPORE_CORROSIVE_STACKS, me.poison_damage_per_tick * me.ability_damage_mult, null, me)
		# Evolution "Symbiose": Spore heilt sich in der eigenen Wolke.
		if symbiosis and me.current_health > 0.0 and me.global_position.distance_to(cloud.global_position) <= radius:
			me.heal(SPORE_SYMBIOSIS_HPS * dt)
	, 0.0, 1.0, duration)
	t.tween_callback(cloud.queue_free)

# Liefert alle lebenden Gegner im Umkreis. Wichtig fÃƒÂ¼r FFA-Runden mit bis zu 6
# Spielern, damit FlÃƒÂ¤chenfÃƒÂ¤higkeiten nicht nur den ersten Gegner treffen.
func _opponents_within(pos: Vector2, radius: float, include_pinata: bool = true) -> Array:
	var result: Array = []
	for p in get_tree().get_nodes_in_group("player"):
		if p == self or not is_instance_valid(p) or p.current_health <= 0.0:
			continue
		if p.team_id == team_id:
			continue
		if pos.distance_to(p.global_position) <= radius:
			result.append(p)
	if HordeDirector.is_active():
		for node in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
			var e := node as HordeEnemy
			if e != null and e.is_alive() and not e.is_replica and pos.distance_to(e.global_position) <= radius + e.radius:
				result.append(e)
	# Piñata-Lama (Modifier): Flächenschaden trifft es wie einen Gegner und
	# zählt für die Extrakarte. Zielsuchen (Fledermaus, Blutgeschoss) übergeben
	# include_pinata = false, damit sie nicht dem Lama hinterherfliegen.
	if include_pinata:
		for lama in get_tree().get_nodes_in_group("pinata"):
			if lama is PinataLama and lama.is_alive() \
					and pos.distance_to(lama.get_hit_center()) <= radius + lama.radius:
				result.append(lama)
	return result

# --- Nova: SingularitÃƒÂ¤t ---
func _ult_cast_point(target) -> Vector2:
	if target is Vector2:
		return _clamp_ult_point(target)
	return _clamp_to_map(global_position + aim_direction.normalized() * _ult_default_distance())

# Mittelpunkte der Singularität für einen Zielpunkt. Evolution "Doppelstern":
# zwei Kerne nebeneinander, quer zur Linie Nova → Ziel.
func _singularity_centers(point: Vector2) -> Array:
	if not _has_ability_evolution("nova_binary"):
		return [point]
	var dir := point - global_position
	if dir.length_squared() < 16.0:
		dir = aim_direction
	var side := dir.normalized().orthogonal()
	if side.length_squared() < 0.01:
		side = Vector2.RIGHT
	return [_clamp_to_map(point + side * NOVA_BINARY_OFFSET), _clamp_to_map(point - side * NOVA_BINARY_OFFSET)]

func _add_gravity_well(center: Vector2) -> void:
	var duration := SINGULARITY_DURATION * ability_duration_mult * ult_duration_mult
	# Schwarzes Loch als reine Optik-Zone, damit es auch Clients sehen.
	spawn_effect_zone(EffectZone.Kind.VOID, center, 70.0 * _ult_size(), duration, {"visual_only": true})
	gravity_wells.append({"pos": center, "time": duration, "tick": 0.0})

# Ein Wirbel des Klingensturms. damage_mult skaliert auf den Kugelschaden,
# knockback ist der Rückstoß in Pixeln pro Sekunde.
func _blade_storm_strike(damage_mult: float, knockback: float, quiet := false) -> void:
	var radius := BLADE_STORM_RADIUS * _ult_size()
	var power := clampf(knockback / BLADE_STORM_KNOCKBACK, 0.3, 1.0)
	_fx("blade_storm", {
		"p": global_position,
		"r": BLADE_STORM_RADIUS,
		"rm": _ult_size(),
		"snd": ["slash", 0.15, 0.0],
		"shake": 0.22 * power,
	})
	Seesaw.blast_all(get_tree(), global_position, radius, 0.8 * power)

	var hit_any := false
	var dealt := 0.0
	for p in _opponents_within(global_position, radius):
		hit_any = true
		var dir: Vector2 = p.global_position - global_position
		if dir.length_squared() < 1.0:
			dir = aim_direction if aim_direction.length_squared() > 0.01 else Vector2.RIGHT
		var before: float = p.current_health + p.current_shield
		_ability_hit(p, bullet_damage * damage_mult * _ult_power_no_weapon(), dir.normalized() * knockback)
		dealt += maxf(0.0, before - (p.current_health + p.current_shield))
		_spawn_blade_hit_spark(p.global_position + lift_of(p))
	# Evolution "Blutrausch": heilt um einen Teil des tatsächlich verursachten Schadens.
	if dealt > 0.0 and _has_ability_evolution("klinge_bloodlust"):
		heal(dealt * BLADE_BLOODLUST_HEAL)
	# Auch ohne Treffer bleibt der Wirbel sichtbar; ein leiser Bounce-Ton
	# bestätigt, dass die Fähigkeit ausgelöst wurde.
	if not hit_any and not quiet:
		_fx("sound", {"snd": ["bounce", 0.15, 4.0]})

func _spawn_blade_hit_spark(pos: Vector2) -> void:
	_fx("ring", NetFx.ring_args(pos, Color(1.0, 0.8, 0.9, 0.95), 0.7, 3.6, 0.2, 0.2, 8, true))

# --- Phantom: Schattenschritt (Dash), Köder (Fähigkeit), Nachtjagd (Ulti) ---

var _dash_cut_from: Vector2 = Vector2.ZERO

func _start_stealth(duration: float) -> void:
	stealth_timer = maxf(stealth_timer, duration)
	stealth_flicker_timer = 0.0

# Angriff oder Treffer: In der Nachtjagd flackert Phantom nur kurz auf, die
# kurze Unsichtbarkeit von Dash und Köder endet bei einem eigenen Angriff ganz.
func _reveal_from_stealth(by_attack: bool) -> void:
	if stealth_timer <= 0.0:
		return
	if hunt_timer > 0.0 or not by_attack:
		stealth_flicker_timer = PHANTOM_STEALTH_FLICKER
	else:
		stealth_timer = 0.0

func _spawn_decoy() -> void:
	if is_replica or get_parent() == null:
		return
	if is_instance_valid(active_decoy) and active_decoy.is_active():
		active_decoy.pop(false)
	var dir := aim_direction.normalized()
	if not ArenaMode.active:
		# Seitenansicht: der Köder läuft weiter in Lauf- bzw. Blickrichtung.
		var side := signf(velocity.x) if absf(velocity.x) > 30.0 else signf(dir.x)
		dir = Vector2(side if side != 0.0 else 1.0, 0.0)
	elif velocity.length() > 30.0:
		dir = velocity.normalized()
	var decoy := PhantomDecoy.new()
	decoy.setup(self)
	decoy.run_dir = dir
	decoy.aim_direction = dir
	decoy.max_hp = PHANTOM_DECOY_HP * ability_damage_mult
	decoy.hp = decoy.max_hp
	decoy.duration = PHANTOM_DECOY_DURATION * ability_duration_mult
	decoy.bomb = _has_ability_evolution("phantom_decoy_bomb")
	if _has_ability_evolution("phantom_mark"):
		decoy.stun_on_hit = PHANTOM_MARK_STUN
	decoy.position = global_position
	decoy.velocity = velocity
	get_parent().add_child(decoy)
	decoy.global_position = global_position
	active_decoy = decoy
	_start_stealth(PHANTOM_STEALTH_DECOY * ability_duration_mult)
	# Zielsuchende Kugeln, die schon unterwegs sind, schwenken auf den Köder.
	for b in get_tree().get_nodes_in_group("bullet"):
		if is_instance_valid(b) and b.target_enemy == self:
			b.target_enemy = decoy
	_owner_sound("teleport", 0.08, -4.0)

# Evolution "Sprengköder".
func phantom_decoy_explode(pos: Vector2) -> void:
	var radius := PHANTOM_BOMB_RADIUS * ability_radius_mult
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(0.6, 0.5, 0.9, 0.9),
		1.0, radius / 8.0, 0.25, 0.3), "explosion", 0.2, -1.0))
	Seesaw.blast_all(get_tree(), pos, radius, 1.0)
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, PHANTOM_BOMB_DAMAGE * ability_damage_mult, dir.normalized() * PHANTOM_BOMB_KNOCKBACK)

# Ziel für Zielsuche, Türme und Bots: ein aktiver Köder ersetzt den Eber.
func get_lure_target() -> Node2D:
	if is_instance_valid(active_decoy) and active_decoy.is_active():
		return active_decoy
	return self

func _start_hunt() -> void:
	hunt_timer = PHANTOM_HUNT_DURATION * ult_duration_mult
	hunt_first_hit = true
	_start_stealth(hunt_timer)
	_owner_sound("teleport", 0.05, 0.0)
	_fx("ring", NetFx.ring_args(global_position, Color(0.45, 0.45, 0.7, 0.8), 3.0, 0.6, 0.3, 0.3))

# Erneutes Drücken der Fähigkeit, solange ihr Objekt lebt:
# Volt "Sprungziel" teleportiert zum Kugelblitz, Phantom "Platztausch"
# tauscht den Platz mit dem Köder. true = die Eingabe ist verbraucht.
func _try_ability_recast() -> bool:
	if _has_ability_evolution("volt_orb_jump") and is_instance_valid(active_orb) and active_orb.is_active():
		var start := global_position
		var target := _free_teleport_target(start, active_orb.global_position)
		_fx("zap", NetFx.with_sound(NetFx.zap_args(start, target, Color(1.0, 1.0, 0.3, 0.9),
			4.0, 0.2, 2, 15.0), "teleport", 0.1, 0.0))
		global_position = target
		velocity = Vector2.ZERO
		is_invulnerable = true
		ability_invuln_timer = maxf(ability_invuln_timer, VOLT_DASH_INVULN)
		active_orb.finish()
		active_orb = null
		return true
	if _has_ability_evolution("phantom_decoy_swap") and is_instance_valid(active_decoy) and active_decoy.is_active() \
			and not active_decoy.swapped:
		var own_pos := global_position
		var decoy_pos := active_decoy.global_position
		global_position = _free_teleport_target(own_pos, decoy_pos)
		active_decoy.global_position = own_pos
		active_decoy.swapped = true
		velocity = Vector2.ZERO
		_owner_sound("teleport", 0.06, -2.0)
		return true
	return false

# Evolution "Schattenschnitt": der Schattenschritt sticht alle Gegner, an
# denen Phantom vorbeidasht. Wird am Ende des Dashs ausgewertet.
func _dash_cut() -> void:
	if not _has_ability_evolution("phantom_cut") or not is_melee:
		return
	var from := _dash_cut_from
	var to := global_position
	if from.distance_squared_to(to) < 16.0:
		return
	var width := PHANTOM_CUT_WIDTH * ability_radius_mult
	var data := Global.get_melee_weapon_data(melee_weapon)
	var damage := float(data["damage"]) * melee_damage_mult * powerup_damage_mult * PHANTOM_CUT_DAMAGE_MULT
	var mid := from.lerp(to, 0.5)
	for p in _opponents_within(mid, from.distance_to(to) * 0.5 + width):
		var closest := Geometry2D.get_closest_point_to_segment(p.global_position, from, to)
		if closest.distance_to(p.global_position) > width:
			continue
		_ability_hit(p, damage, (to - from).normalized() * 180.0)
		_spawn_blade_hit_spark(p.global_position + lift_of(p))

# --- Blutritter (Nahkampf-Vampir): Blutsturm (Dash), Blutbersten (Fähigkeit),
# Blutruf (Ulti). Passiv: Blutkugeln laden Schild auf. Die Blutkugeln selbst
# (BloodOrb) teilen sich alle Vampire. ---

const VAMP_MELEE_ID: String = "vampire_melee"

# Passiv: eine Blutkugel lädt VAMP_MELEE_ORB_SHIELD Schild auf, höchstens bis
# VAMP_MELEE_SHIELD_CAP x Max-HP. Der Schild darf dabei über max_shield
# steigen; die normale Aufladung füllt weiter nur bis max_shield nach.
# Bei vollem Blutschild bleibt die Kugel liegen. true = Kugel verbraucht.
func _vamp_melee_absorb_orb() -> bool:
	var cap := max_health * VAMP_MELEE_SHIELD_CAP
	if current_shield >= cap - 0.5:
		return false
	var gain := VAMP_MELEE_ORB_SHIELD
	if _has_ability_evolution("vampm_thick_blood"):
		gain *= VAMPMEVO_THICK_BLOOD_MULT
	current_shield = minf(current_shield + gain, cap)
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	return true

func _vamp_melee_dash_start() -> void:
	dash_timer = dash_duration * VAMP_MELEE_DASH_DURATION_MULT
	if is_replica:
		return
	# Die Kugel bleibt an der Startstelle liegen (z. B. für den Blutruf).
	# Durch Gegner hindurch geht es wie bei allen Vampiren (_vampire_dash_ghost).
	spawn_blood_orb(global_position)
	_fx("ring", NetFx.ring_args(global_position + arena_lift(), Color(0.75, 0.05, 0.12, 0.8), 0.6, 3.0, 0.16, 0.25))

# Evolution "Blutschneise": jeder Gegner, den der Blutsturm berührt, nimmt
# einmal pro Dash einen Teil des Nahkampfschadens.
func _vamp_melee_dash_cut() -> void:
	var data := Global.get_melee_weapon_data(melee_weapon)
	var damage := float(data["damage"]) * melee_damage_mult * powerup_damage_mult * VAMPMEVO_DASH_CUT_DAMAGE_MULT
	for p in _opponents_within(global_position, VAMPMEVO_DASH_CUT_RADIUS):
		if _vampire_dash_hits.has(p):
			continue
		_vampire_dash_hits.append(p)
		_ability_hit(p, damage, dash_dir * 140.0)
		_spawn_blade_hit_spark(p.global_position + lift_of(p))

# Fähigkeit "Blutbersten": der gesamte Schild explodiert und macht
# VAMP_MELEE_BURST_DAMAGE_PER_SHIELD Schaden je Schildpunkt an allen Gegnern
# im Radius. false = kein Schild, nichts passiert.
func _vamp_melee_burst() -> bool:
	if is_replica or current_shield < 1.0:
		return false
	var shield := current_shield
	current_shield = 0.0
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	var radius := VAMP_MELEE_BURST_RADIUS * ability_radius_mult
	var damage := shield * VAMP_MELEE_BURST_DAMAGE_PER_SHIELD * ability_damage_mult
	var pos := global_position
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(0.85, 0.06, 0.16, 0.9),
		1.0, radius / 8.0, 0.22, 0.32), "explosion", 0.2, 0.0))
	Seesaw.blast_all(get_tree(), pos, radius, 1.0)
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, damage, dir.normalized() * VAMP_MELEE_BURST_KNOCKBACK)
		# Evolution "Blutregen": jeder Getroffene lässt eine Blutkugel fallen.
		if _has_ability_evolution("vampm_burst_orbs"):
			spawn_blood_orb(p.global_position)
	# Evolution "Blutspende": ein Teil des Schilds kommt als Leben zurück.
	if _has_ability_evolution("vampm_burst_heal"):
		heal(shield * VAMPMEVO_BURST_HEAL)
	return true

# Ulti "Blutruf": die nächsten freien Blutkugeln im Radius fliegen als
# BloodBolt zum Blutritter. false = keine Kugel in Reichweite.
func _vamp_melee_call_orbs() -> bool:
	if is_replica or get_parent() == null:
		return false
	var more := _has_ability_evolution("vampm_ult_more")
	var radius := VAMP_MELEE_ULT_RADIUS * (VAMPMEVO_ULT_RADIUS_MULT if more else 1.0)
	var max_orbs := VAMPMEVO_ULT_MAX_ORBS if more else VAMP_MELEE_ULT_MAX_ORBS
	var found: Array = []
	for o in get_tree().get_nodes_in_group("blood_orb"):
		if not is_instance_valid(o) or o.is_queued_for_deletion() or not o.is_free():
			continue
		var d := global_position.distance_to(o.global_position)
		if d <= radius:
			found.append([d, o])
	if found.is_empty():
		return false
	found.sort_custom(func(a, b): return a[0] < b[0])
	for i in range(mini(found.size(), max_orbs)):
		var pos: Vector2 = found[i][1].take()
		var bolt := BloodBolt.new()
		bolt.setup(self, VAMP_MELEE_ULT_SPEED, VAMP_MELEE_ULT_HIT_RADIUS)
		bolt.arena_z = arena_z
		bolt.position = pos
		get_parent().add_child(bolt)
		bolt.global_position = pos
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(0.8, 0.05, 0.15, 0.7),
		radius / 8.0, 0.5, 0.35, 0.2), "teleport", 0.08, -2.0))
	return true

# Fähigkeitenleiste: wie viele Blutkugeln der Blutruf gerade erreichen würde
# (höchstens so viele, wie er heranzieht). Läuft auch auf Clients, dort sind
# die Kugeln Replikate und zählen, solange sie nicht verschwunden sind.
func vamp_melee_orbs_in_range() -> int:
	if not is_inside_tree():
		return 0
	var more := _has_ability_evolution("vampm_ult_more")
	var radius := VAMP_MELEE_ULT_RADIUS * (VAMPMEVO_ULT_RADIUS_MULT if more else 1.0)
	var max_orbs := VAMPMEVO_ULT_MAX_ORBS if more else VAMP_MELEE_ULT_MAX_ORBS
	var count := 0
	for o in get_tree().get_nodes_in_group(BloodOrb.GROUP):
		var orb := o as BloodOrb
		if orb == null or orb.is_queued_for_deletion():
			continue
		if not orb.is_free() and not orb.is_replica:
			continue
		if global_position.distance_to(orb.global_position) <= radius:
			count += 1
			if count >= max_orbs:
				break
	return count

# Fähigkeitenleiste: Schaden, den Blutbersten mit dem aktuellen Schild macht.
func vamp_melee_burst_preview() -> float:
	return current_shield * VAMP_MELEE_BURST_DAMAGE_PER_SHIELD * ability_damage_mult

# Ein herangezogener Blutstropfen trifft einen Gegner: kleine Explosion,
# der Blutritter heilt sich.
func vamp_melee_bolt_hit(pos: Vector2) -> void:
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(0.9, 0.08, 0.18, 0.9),
		0.8, VAMP_MELEE_ULT_BLAST_RADIUS / 8.0, 0.14, 0.22), "hit", 0.2, -2.0))
	for p in _opponents_within(pos, VAMP_MELEE_ULT_BLAST_RADIUS):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, VAMP_MELEE_ULT_DAMAGE * ability_damage_mult, dir.normalized() * VAMP_MELEE_ULT_KNOCKBACK)
	if current_health > 0.0:
		heal(VAMP_MELEE_ULT_HEAL)

# Ein Tropfen erreicht den Blutritter ohne Treffer: er zählt wie eine
# aufgesammelte Blutkugel.
func vamp_melee_bolt_return() -> void:
	if current_health > 0.0:
		_vamp_melee_absorb_orb()

# ============================================================
# Helden-Kits Teil 2: Ignis, Spore, Nova, Druide, Klinge, Bastion
# ============================================================

# Ulti-Werte: allgemeine Fähigkeitskarten wirken mit, Ulti-Klassenkarten
# zusätzlich (CardData.ult_damage_mult / ult_radius_mult).
func _ult_power() -> float:
	return ability_damage_mult * ult_damage_mult

# Für Schaden, der schon auf bullet_damage bzw. melee_damage_mult aufbaut:
# ohne den Horden-Waffenschadensanteil, sonst zählt der Waffenschaden doppelt.
func _ability_mult_no_weapon() -> float:
	return ability_damage_mult / maxf(0.01, ability_weapon_scale)

func _ult_power_no_weapon() -> float:
	return _ability_mult_no_weapon() * ult_damage_mult

func _ult_size() -> float:
	return ability_radius_mult * ult_radius_mult

func _reset_kit_state() -> void:
	glide_timer = 0.0
	blade_storm_timer = 0.0
	blade_storm_tick = 0.0
	klinge_combo = 0
	klinge_combo_timer = 0.0
	klinge_reset_lock = 0.0
	mark_timer = 0.0
	mark_source = null
	chain_hit_timer = 0.0
	heal_block_timer = 0.0
	wall_slam_damage = 0.0
	wall_slam_source = null
	wall_slam_shield = 0.0
	boar_timer = 0.0
	_boar_saved.clear()
	_boar_hp_bonus = 0.0
	_dash_kind = ""
	_dash_hit.clear()
	_remove_dash_exceptions()

# --- Dash-Varianten ---

# Klinge und Urkeiler laufen durch Gegner hindurch.
func _add_dash_exceptions() -> void:
	_remove_dash_exceptions()
	for p in get_tree().get_nodes_in_group("player"):
		if p is Player and p != self and is_instance_valid(p) and p.team_id != team_id:
			add_collision_exception_with(p)
			_dash_exceptions.append(p)

func _remove_dash_exceptions() -> void:
	for p in _dash_exceptions:
		if is_instance_valid(p):
			remove_collision_exception_with(p)
	_dash_exceptions.clear()

# Läuft jeden Physik-Frame des Dashs (nur Host bzw. offline).
func _dash_tick() -> void:
	if dash_stun > 0.0:
		_dash_stun_tick()
	match _dash_kind:
		"klinge":
			_klinge_dash_tick()
		"bastion":
			_bastion_ram_tick()
		"boar":
			_boar_charge_tick()
		"druid_vine":
			# Am Ziel angekommen oder an etwas hängen geblieben: Zug endet.
			if global_position.distance_to(_dash_target) < 14.0 or (get_slide_collision_count() > 0 and velocity.length() < 40.0):
				dash_timer = minf(dash_timer, 0.001)

# Ende eines Dashs (Ablauf oder Gummiwand). Nur Host bzw. offline.
func _on_dash_end() -> void:
	match _dash_kind:
		"ignis":
			if _has_ability_evolution("ignis_dash_blast"):
				_ignis_dash_blast()
		"bastion":
			_bastion_ram_release()
		"druid_vine":
			# Etwas Schwung mitnehmen, nach oben ein kleiner Hüpfer auf die Kante.
			velocity = dash_dir * move_speed * 0.6
			if not ArenaMode.active and dash_dir.y < -0.3:
				velocity.y = minf(velocity.y, -260.0)
	_remove_dash_exceptions()
	_dash_hit.clear()
	_dash_kind = ""

# Ignis-Evolution "Zündung": Explosion am Ende des Nachbrenners.
func _ignis_dash_blast() -> void:
	var radius := IGNISEVO_DASH_BLAST_RADIUS
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.5, 0.15, 0.9),
		1.0, radius / 8.0, 0.22, 0.28), "explosion", 0.2, -3.0))
	Seesaw.blast_all(get_tree(), global_position, radius, 1.0)
	for p in _opponents_within(global_position, radius):
		var dir: Vector2 = p.global_position - global_position
		if dir.length_squared() < 1.0:
			dir = dash_dir
		Player.damage_with_cause(p, IGNISEVO_DASH_BLAST_DAMAGE * powerup_damage_mult, dir.normalized() * IGNISEVO_DASH_BLAST_KNOCKBACK, "dash", self)

# Spore/Ignis-Spuren und Dash-Effekte lesen dash_effect_mult; Ignis nutzt ihn
# für die Dauer der Feuerspur.
func _afterburner_duration() -> float:
	return AFTERBURNER_ZONE_DURATION * dash_effect_mult

# Nova "Phasengleiten".
func _start_glide() -> void:
	glide_timer = NOVA_GLIDE_DURATION * dash_effect_mult
	is_invulnerable = true
	velocity = dash_dir * NOVA_GLIDE_SPEED
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(0.7, 0.55, 1.0, 0.7),
		1.0, 4.5, 0.18, 0.25), "dash", 0.12, -3.0))

func _glide_step(delta: float) -> void:
	glide_timer -= delta
	var steer := _glide_input()
	if steer.length_squared() > 0.01:
		dash_dir = dash_dir.lerp(steer.normalized(), clampf(8.0 * delta, 0.0, 1.0)).normalized()
	velocity = dash_dir * NOVA_GLIDE_SPEED
	move_and_slide()
	if not is_replica and _has_ability_evolution("nova_phase"):
		_phase_through_bullets()
	if glide_timer <= 0.0:
		glide_timer = 0.0
		velocity *= 0.6
		is_invulnerable = _has_temporary_invulnerability()

func _glide_input() -> Vector2:
	if is_bot or is_replica:
		return Vector2.ZERO
	if is_remote:
		return Vector2(remote_input.move_x, remote_input.move_y)
	if GameSettings.gameplay_input_blocked:
		return Vector2.ZERO
	return Vector2(Input.get_axis(_act("left"), _act("right")), Input.get_axis(_act("up"), _act("down")))

# Nova-Evolution "Phasenhülle": gegnerische Kugeln fliegen durch Nova und
# werden dabei abgebremst.
func _phase_through_bullets() -> void:
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.is_replica or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		if b.has_meta("nova_phased") or global_position.distance_to(b.global_position) > 46.0:
			continue
		b.set_meta("nova_phased", true)
		b.add_collision_exception_with(self)
		b.velocity *= NOVAEVO_PHASE_BULLET_SLOW

# Druide "Rankenschwung". true = die Ranke hat gegriffen und zieht.
func _try_vine_swing() -> bool:
	var dir := aim_direction.normalized()
	if dir.length_squared() < 0.01:
		return false
	var from := global_position
	var reach := DRUID_VINE_RANGE * dash_effect_mult
	var to := from + dir * reach
	# Evolution "Fesselranke": Gegner auf der Linie werden festgehalten.
	if _has_ability_evolution("druid_vine_snare"):
		for p in _opponents_within(from.lerp(to, 0.5), reach * 0.5 + 24.0):
			var closest := Geometry2D.get_closest_point_to_segment(p.global_position, from, to)
			if closest.distance_to(p.global_position) <= 24.0:
				p.apply_stun(DRUIDEVO_VINE_SNARE)
				_fx("zap", NetFx.zap_args(from, p.global_position, Color(0.4, 0.85, 0.3, 0.95), 2.5, 0.4, 5, 5.0))
	var mask := 1
	if ArenaMode.active:
		mask = ArenaMode.point_band_mask(arena_z)
	var query := PhysicsRayQueryParameters2D.create(from, to, mask)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		_fx("zap", NetFx.zap_args(from, to, Color(0.4, 0.75, 0.3, 0.6), 2.0, 0.2, 5, 4.0))
		return false
	var point: Vector2 = hit["position"]
	var normal: Vector2 = hit.get("normal", -dir)
	var target := _free_teleport_target(from, _clamp_to_map(point + normal * 16.0))
	if from.distance_to(target) < 28.0:
		return false
	# Evolution "Rankenkletterer": an der eigenen Wand gibt es die Ladung zurück.
	var collider = hit.get("collider")
	if _has_ability_evolution("druid_vine_wall") and collider is DruidWall and collider.owner_player == self:
		dash_charges = mini(dash_charges_max, dash_charges + 1)
		if dash_charges >= dash_charges_max:
			dash_cooldown_timer = 0.0
	_fx("zap", NetFx.with_sound(NetFx.zap_args(from, point, Color(0.45, 0.85, 0.3, 0.95), 3.0, 0.35, 6, 4.0),
		"slash", 0.2, -4.0))
	_dash_kind = "druid_vine"
	_dash_target = target
	dash_dir = (target - from).normalized()
	_dash_speed_now = DRUID_VINE_PULL_SPEED
	is_dashing = true
	is_invulnerable = true
	dash_timer = from.distance_to(target) / DRUID_VINE_PULL_SPEED + 0.05
	ghost_timer.start(0.04)
	return true

# Klinge "Durchstoß": trifft jeden Gegner auf dem Weg einmal.
func _klinge_dash_tick() -> void:
	var radius := KLINGE_DASH_HIT_RADIUS * _melee_size_factor() + MELEE_BODY_RADIUS
	for p in _opponents_within(global_position, radius):
		if _dash_hit.has(p):
			continue
		_dash_hit.append(p)
		var data := Global.get_melee_weapon_data(melee_weapon)
		var dmg := float(data["damage"]) * melee_damage_mult * powerup_damage_mult * KLINGE_DASH_DAMAGE_MULT * dash_effect_mult
		Player.damage_with_cause(p, dmg, dash_dir * 160.0, "dash", self)
		_spawn_blade_hit_spark(p.global_position + lift_of(p))
		if _dash_hit.size() == 1:
			_klinge_dash_refund()

func _klinge_dash_refund() -> void:
	# Evolution "Klingenfluss": Treffer setzt den Dash ganz zurück.
	if _has_ability_evolution("klinge_dash_reset") and klinge_reset_lock <= 0.0:
		klinge_reset_lock = KLINGEEVO_RESET_LOCK
		dash_charges = dash_charges_max
		dash_cooldown_timer = 0.0
		_fx("ring", NetFx.ring_args(global_position, Color(1.0, 0.4, 0.6, 0.8), 1.0, 3.5, 0.15, 0.2))
	elif dash_cooldown_timer > 0.0:
		dash_cooldown_timer *= KLINGE_DASH_REFUND

# Bastion "Rammbock": Kugeln von vorn prallen am Schild ab, Gegner werden
# mitgeschoben.
func _bastion_ram_tick() -> void:
	var size := _melee_size_factor()
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.is_replica or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		var to_b: Vector2 = b.global_position - global_position
		if to_b.length() > BASTION_RAM_FRONT * size or to_b.dot(dash_dir) <= 0.0:
			continue
		if b.block_by_drone():
			_fx("sound", {"snd": ["bounce", 0.3, 2.0]})
	var front := global_position + dash_dir * 18.0 * size
	for p in _opponents_within(front, 34.0 * size + MELEE_BODY_RADIUS):
		if not _dash_hit.has(p):
			_dash_hit.append(p)
			Player.damage_with_cause(p, BASTION_RAM_DAMAGE * powerup_damage_mult * dash_effect_mult, Vector2.ZERO, "dash", self)
			_spawn_blade_hit_spark(p.global_position + lift_of(p))
		p.velocity = dash_dir * _dash_speed_now
		p.knockback_timer = maxf(p.knockback_timer, 0.12)

# Am Ende des Rammbocks fliegen die mitgeschobenen Gegner weg.
func _bastion_ram_release() -> void:
	var lift := Vector2.ZERO if ArenaMode.active else Vector2(0.0, -0.25)
	var push := (dash_dir + lift).normalized()
	var slam := _has_ability_evolution("bastion_ram_wall")
	for p in _dash_hit:
		if not is_instance_valid(p) or p.current_health <= 0.0:
			continue
		p.apply_knockback(push * BASTION_RAM_KNOCKBACK * dash_effect_mult * knockback_mult)
		# Evolution "Prellbock": Aufprall an der Wand betäubt, Bastion bekommt Schild.
		if slam:
			p.melee_wall_stun_timer = MELEE_WALL_STUN_WINDOW
			p.melee_wall_stun_duration = BASTIONEVO_RAM_STUN
			p.wall_slam_damage = 0.0
			p.wall_slam_source = self
			p.wall_slam_shield = BASTIONEVO_RAM_SHIELD
	if not _dash_hit.is_empty():
		_fx("sound", {"snd": ["hit", 0.15, 0.0], "shake": 0.2, "ss": player_index})

# Urkeiler-Ansturm: schleudert Gegner weg und bricht zerstörbares Gelände.
func _boar_charge_tick() -> void:
	var lift := Vector2.ZERO if ArenaMode.active else Vector2(0.0, -0.35)
	for p in _opponents_within(global_position, 16.0 * scale.x):
		if _dash_hit.has(p):
			continue
		_dash_hit.append(p)
		_ability_hit(p, DRUID_BOAR_CHARGE_DAMAGE * _ult_power(), (dash_dir + lift).normalized() * DRUID_BOAR_CHARGE_KNOCKBACK)
		_spawn_blade_hit_spark(p.global_position + lift_of(p))
		_on_boar_hit()
	_melee_hit_objects(dash_dir, 60.0 * _ult_power(), 500.0)

# --- Ignis: Meteorschauer (Ulti) ---

func _start_meteor_shower(target) -> void:
	if is_replica or get_parent() == null:
		return
	var center := _ult_cast_point(target)
	_fx("sound", {"snd": ["explosion", 0.2, -6.0]})
	for m in _meteor_plan(center):
		var meteor := IgnisMeteor.new()
		meteor.setup(self, m["pos"], m["delay"], m["radius"], m["damage"], m["knockback"])
		meteor.ground_z = _arena_ground_at(m["pos"])
		get_parent().add_child(meteor)
		meteor.global_position = m["pos"]

# Wo und wann die Meteore einschlagen. Die Vorschau zeigt dieselben Punkte.
func _meteor_plan(center: Vector2) -> Array:
	var plan: Array = []
	var radius := IGNIS_METEOR_RADIUS * _ult_size()
	var damage := IGNIS_METEOR_DAMAGE * _ult_power()
	var count := IGNIS_METEOR_COUNT + ult_count_add
	# Evolution "Komet": ein einziger riesiger Einschlag.
	if _has_ability_evolution("ignis_comet"):
		plan.append({
			"pos": _meteor_ground(center), "delay": IGNIS_METEOR_WARN,
			"radius": radius * IGNISEVO_COMET_RADIUS_MULT,
			"damage": damage * float(count) * IGNISEVO_COMET_DAMAGE_SHARE,
			"knockback": IGNISEVO_COMET_KNOCKBACK,
		})
		return plan
	# Seitenansicht: waagerecht über den Boden. Arena: quer zur Zielrichtung.
	var along := Vector2.RIGHT
	if ArenaMode.active:
		var to_c := center - global_position
		along = to_c.normalized().orthogonal() if to_c.length_squared() > 16.0 else aim_direction.orthogonal()
	for i in range(count):
		var offset := (float(i) - float(count - 1) * 0.5) * IGNIS_METEOR_SPACING * _ult_size()
		plan.append({
			"pos": _meteor_ground(_clamp_to_map(center + along * offset)),
			"delay": IGNIS_METEOR_WARN + float(i) * IGNIS_METEOR_INTERVAL,
			"radius": radius, "damage": damage, "knockback": IGNIS_METEOR_KNOCKBACK,
		})
	return plan

# Seitenansicht: Meteore schlagen auf dem Boden unter dem Zielpunkt ein.
func _meteor_ground(pos: Vector2) -> Vector2:
	if ArenaMode.active or not is_inside_tree():
		return pos
	var query := PhysicsRayQueryParameters2D.create(pos + Vector2(0.0, -20.0), pos + Vector2(0.0, 600.0), 1)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return pos
	return (hit["position"] as Vector2) + Vector2(0.0, -6.0)

func ignis_meteor_impact(pos: Vector2, radius: float, damage: float, knockback: float, ground_z := 0.0) -> void:
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos + ArenaMode.height_offset(ground_z) if ArenaMode.active else pos, Color(1.0, 0.45, 0.1, 0.95),
		1.0, radius / 8.0, 0.22, 0.3), "explosion", 0.2, -1.0))
	_fx("sound", {"snd": ["hit", 0.2, -8.0], "shake": clampf(radius / 400.0, 0.12, 0.4)})
	Seesaw.blast_all(get_tree(), pos, radius, 1.2)
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		var falloff := 1.0 - 0.5 * clampf(dir.length() / maxf(1.0, radius), 0.0, 1.0)
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, damage * falloff, dir.normalized() * knockback)
	var wildfire := _has_ability_evolution("ignis_wildfire")
	var fire_radius := IGNIS_METEOR_FIRE_RADIUS * _ult_size() * (IGNISEVO_WILDFIRE_RADIUS_MULT if wildfire else 1.0)
	if radius > IGNIS_METEOR_RADIUS * _ult_size() * 1.5:
		fire_radius *= 1.8
	spawn_effect_zone(EffectZone.Kind.FIRE, pos, fire_radius,
		IGNIS_METEOR_FIRE_DURATION * ult_duration_mult * (IGNISEVO_WILDFIRE_DURATION_MULT if wildfire else 1.0), {
		"tick_interval": 0.45,
		"burn_stacks": 2,
		"burn_damage": burn_damage_per_tick * _ult_power(),
		"gz": ground_z,
	})

# --- Spore: Giftpilz (Fähigkeit), Seuchennebel (Ulti) ---

func _throw_shroom() -> void:
	if is_replica or get_parent() == null:
		return
	var point := _cast_target if _cast_has_target \
		else _clamp_to_map(global_position + aim_direction.normalized() * SPORE_SHROOM_RANGE * 0.6 * ability_range_mult)
	point = _shroom_landing(point)
	var own: Array = []
	for s in get_tree().get_nodes_in_group("spore_shroom"):
		if is_instance_valid(s) and s.is_active() and s.owner_player == self:
			own.append(s)
	while own.size() >= spore_max_shrooms:
		own.pop_front().discard()
	var shroom := SporeShroom.new()
	shroom.setup(self, SPORE_SHROOM_LIFETIME, SPORE_SHROOM_ARM, SPORE_SHROOM_TRIGGER, _has_ability_evolution("spore_bounce"))
	if ArenaMode.active:
		shroom.arena_z = _arena_ground_at(point)
	get_parent().add_child(shroom)
	shroom.global_position = point
	_fx("zap", NetFx.with_sound(NetFx.zap_args(muzzle.global_position + arena_lift(), point + arena_ground_lift(point), Color(0.5, 0.95, 0.35, 0.7), 2.0, 0.25, 4, 6.0),
		"poison", 0.25, -4.0))

# Seitenansicht: Der Pilz fällt auf den Boden unter dem Zielpunkt.
func _shroom_landing(point: Vector2) -> Vector2:
	if ArenaMode.active or not is_inside_tree():
		return point
	var query := PhysicsRayQueryParameters2D.create(point, point + Vector2(0.0, 500.0), 1)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return point
	return (hit["position"] as Vector2) + Vector2(0.0, -7.0)

func spore_shroom_pop(pos: Vector2, ground_z := 0.0) -> void:
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos + ArenaMode.height_offset(ground_z) if ArenaMode.active else pos,
		Color(0.5, 1.0, 0.35, 0.85), 1.0, 7.0 * ability_radius_mult, 0.2, 0.3), "poison", 0.3, 0.0))
	_spawn_spore_cloud(pos, SPORE_SHROOM_CLOUD_RADIUS * ability_radius_mult,
		SPORE_SHROOM_CLOUD_DURATION * ability_duration_mult, SPORE_SHROOM_CLOUD_DPS * ability_damage_mult, true, ground_z)
	# Evolution "Klebsporen": Gegner in der Wolke kleben kurz fest.
	if _has_ability_evolution("spore_sticky"):
		for p in _opponents_within(pos, SPORE_SHROOM_CLOUD_RADIUS * ability_radius_mult):
			p.apply_freeze(SPOREEVO_STICKY_FREEZE)
			p.apply_stun(SPOREEVO_STICKY_FREEZE * 0.4)

# Evolution "Sprungpilz": Spore springt vom eigenen Pilz hoch.
func spore_shroom_bounce() -> void:
	velocity.y = SPOREEVO_BOUNCE_FORCE
	jumps_remaining = max_jumps
	_fx("sound", {"snd": ["spring", 0.18, -1.0]})

func _start_plague() -> void:
	if is_replica or get_parent() == null:
		return
	if is_instance_valid(active_fog) and active_fog.is_active():
		active_fog.finish()
	var fog := PlagueFog.new()
	fog.setup(self, SPORE_FOG_RADIUS * _ult_size(), SPORE_FOG_DURATION * ult_duration_mult, SPORE_FOG_TICK)
	fog.ground_z = _arena_ground_at(global_position)
	get_parent().add_child(fog)
	fog.global_position = global_position
	active_fog = fog
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position + arena_ground_lift(global_position), Color(0.45, 0.95, 0.3, 0.6),
		1.0, fog.radius / 8.0, 0.35, 0.4), "poison", 0.2, 2.0))

# Ein Tick des Seuchennebels: vergiftet und bremst, Spore regeneriert.
func plague_tick(pos: Vector2, radius: float, tick: float) -> void:
	var decay := _has_ability_evolution("spore_decay")
	for p in _opponents_within(pos, radius):
		p.apply_poison(SPORE_FOG_POISON_STACKS, poison_damage_per_tick * _ult_power(), null, self)
		p.apply_freeze(SPORE_FOG_SLOW)
		# Evolution "Verwesung": keine Heilung und kein Schildaufbau.
		if decay:
			p.heal_block_timer = maxf(p.heal_block_timer, SPOREEVO_DECAY_TIME)
	# Evolution "Pandemie": Vergiftete Gegner stecken andere an.
	if _has_ability_evolution("spore_pandemic"):
		for node in get_tree().get_nodes_in_group("player"):
			var carrier := node as Player
			if carrier == null or carrier == self or carrier.team_id == team_id or carrier.current_health <= 0.0 \
					or not carrier.is_poisoned():
				continue
			for q in _opponents_within(carrier.global_position, SPOREEVO_PANDEMIC_RADIUS):
				if q == carrier or q.is_poisoned():
					continue
				q.apply_poison(SPORE_FOG_POISON_STACKS, poison_damage_per_tick * _ult_power(), null, self)
				_fx("zap", NetFx.zap_args(carrier.global_position, q.global_position, Color(0.5, 1.0, 0.3, 0.8), 2.0, 0.3, 4, 6.0))
	if current_health > 0.0:
		heal(SPORE_FOG_HEAL * tick)

# --- Nova: Gravitationsstoß (Fähigkeit) ---

func _gravity_push() -> void:
	var dir := aim_direction.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	var reach := NOVA_PUSH_RANGE * ability_range_mult
	var half := minf(deg_to_rad(NOVA_PUSH_ANGLE_DEG * 0.5) * ability_radius_mult, PI * 0.5)
	for i in range(3):
		var t := 0.3 + 0.3 * float(i)
		_fx("ring", NetFx.ring_args(global_position + dir * reach * t, Color(0.7, 0.5, 1.0, 0.55 - 0.12 * float(i)),
			1.0, reach * (0.25 + 0.25 * float(i)) / 8.0, 0.16 + 0.05 * float(i), 0.22))
	_fx("sound", {"snd": ["explosion", 0.25, -4.0], "shake": 0.12})
	Seesaw.blast_all(get_tree(), global_position + dir * reach * 0.5, reach * 0.6, 0.9)
	var lift := Vector2.ZERO if ArenaMode.active else Vector2(0.0, -0.25)
	var wallslam := _has_ability_evolution("nova_wallslam")
	for p in _opponents_within(global_position, reach + MELEE_BODY_RADIUS * p_scale_hint()):
		var to_p: Vector2 = p.global_position - global_position
		if to_p.length() > 14.0 and absf(dir.angle_to(to_p)) > half:
			continue
		var push := to_p.normalized() if to_p.length() > 4.0 else dir
		_ability_hit(p, 0.0, (push + lift).normalized() * NOVA_PUSH_KNOCKBACK)
		# Evolution "Wandschlag": Aufprall an der Wand macht Schaden und betäubt.
		if wallslam:
			p.melee_wall_stun_timer = MELEE_WALL_STUN_WINDOW
			p.melee_wall_stun_duration = NOVAEVO_WALLSLAM_STUN
			p.wall_slam_damage = NOVAEVO_WALLSLAM_DAMAGE * ability_damage_mult
			p.wall_slam_source = self
			p.wall_slam_shield = 0.0
	var reverse := _has_ability_evolution("nova_reverse")
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.is_replica or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		var to_b: Vector2 = b.global_position - global_position
		if to_b.length() > reach or (to_b.length() > 14.0 and absf(dir.angle_to(to_b)) > half):
			continue
		var away := to_b.normalized() if to_b.length() > 4.0 else dir
		b.velocity = away * maxf(b.velocity.length(), bullet_speed * 0.8)
		# Evolution "Umkehr": abgelenkte Kugeln gehören danach Nova.
		if reverse:
			b.shooter = self
			b.target_enemy = _homing_target()
			b.modulate = Color(0.8, 0.6, 1.0)
	# Nach unten gezielt: Nova schleudert sich selbst nach oben.
	if not ArenaMode.active and dir.y > 0.7:
		velocity.y = -NOVA_PUSH_SELF_LAUNCH
		knockback_timer = maxf(knockback_timer, 0.1)

# Körpergröße-Zuschlag für Treffer am Rand (Gegner sind meist normal groß).
func p_scale_hint() -> float:
	return BASE_CHARACTER_SCALE

# --- Nova: Singularität (Ulti) ---

func _cast_singularity_ult(target) -> void:
	var point := _ult_cast_point(target)
	_fx("sound", {"snd": ["explosion", 0.2, 2.0]})
	for center in _singularity_centers(point):
		_add_gravity_well(center)

# --- Klinge: Klingenbumerang (Fähigkeit), Klingensturm (Ulti) ---

func _throw_boomerang() -> void:
	if is_replica or get_parent() == null:
		return
	var dir := aim_direction.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	var data := Global.get_melee_weapon_data(melee_weapon)
	var boomerang := BladeBoomerang.new()
	boomerang.setup(self, dir, KLINGE_BOOMERANG_RANGE * ability_range_mult, KLINGE_BOOMERANG_SPEED,
		float(data["damage"]) * melee_damage_mult * KLINGE_BOOMERANG_DAMAGE_MULT * _ability_mult_no_weapon(),
		KLINGE_BOOMERANG_RADIUS * ability_radius_mult)
	if ArenaMode.active:
		boomerang.arena_z = arena_z
	get_parent().add_child(boomerang)
	boomerang.global_position = global_position
	active_boomerang = boomerang
	_fx("sound", {"snd": ["slash", 0.2, 0.0]})

func boomerang_hit(p, damage: float, dir: Vector2) -> void:
	_ability_hit(p, damage * powerup_damage_mult, dir * 220.0)
	_spawn_blade_hit_spark(p.global_position + lift_of(p))
	# Evolution "Blutung": Treffer bluten und markieren den Gegner.
	if _has_ability_evolution("klinge_bleed"):
		p.apply_burn(KLINGEEVO_BLEED_STACKS, KLINGEEVO_BLEED_DAMAGE * ability_damage_mult, null, self)
		p.mark_timer = KLINGEEVO_MARK_TIME
		p.mark_source = self

# Das Schwert ist zurück. Evolution "Fangen": im Dash gefangen = sofort bereit.
func boomerang_caught() -> void:
	active_boomerang = null
	if _has_ability_evolution("klinge_catch") and is_dashing:
		ability_timer = 0.0
		emit_signal("ability_cooldown_updated", 0.0, ability_max_cooldown)
		_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.5, 0.7, 0.8),
			1.0, 3.5, 0.15, 0.2), "powerup", 0.1, -4.0))

func _start_blade_storm() -> void:
	blade_storm_timer = BLADE_STORM_DURATION * ult_duration_mult
	blade_storm_tick = 0.0

# Klingensturm: Kugeln, die auf Klinge zufliegen, werden zurückgeschlagen.
func _blade_storm_deflect() -> void:
	var radius := BLADE_STORM_RADIUS * _ult_size() * 0.7
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.is_replica or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		var to_b: Vector2 = b.global_position - global_position
		if to_b.length() > radius or b.velocity.dot(to_b) >= 0.0:
			continue
		b.shooter = self
		b.target_enemy = _homing_target()
		b.velocity = to_b.normalized() * maxf(b.velocity.length(), bullet_speed) * 1.1
		b.modulate = Color(1.0, 0.55, 0.7)
		_fx("sound", {"snd": ["bounce", 0.3, 3.0]})

# --- Bastion: Magnethaken (Fähigkeit), Festung (Ulti) ---

func _fire_hook() -> void:
	if is_replica or get_parent() == null:
		return
	if is_instance_valid(active_hook) and active_hook.is_active():
		active_hook.finish()
	var dir := aim_direction.normalized()
	if dir.length_squared() < 0.01:
		dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	var hook := MagnetHook.new()
	hook.setup(self, dir, BASTION_HOOK_RANGE * ability_range_mult, BASTION_HOOK_SPEED, BASTION_HOOK_PULL_SPEED)
	hook.magnet = _has_ability_evolution("bastion_magnet")
	hook.magnet_radius = BASTIONEVO_MAGNET_RADIUS * ability_radius_mult
	if ArenaMode.active:
		hook.arena_z = arena_z
	get_parent().add_child(hook)
	hook.global_position = global_position
	active_hook = hook
	_fx("sound", {"snd": ["shoot", 0.2, -2.0]})

func bastion_hook_hit(p) -> void:
	_ability_hit(p, BASTION_HOOK_DAMAGE * ability_damage_mult, Vector2.ZERO)
	p.apply_stun(BASTION_HOOK_STUN * ability_duration_mult)
	_spawn_blade_hit_spark(p.global_position + lift_of(p))
	_fx("sound", {"snd": ["hit", 0.15, -2.0]})
	# Evolution "Kettenschlag": der nächste Hammerschlag trifft doppelt.
	if _has_ability_evolution("bastion_chain_hit"):
		chain_hit_timer = BASTIONEVO_CHAIN_WINDOW

func _raise_fortress() -> void:
	if is_replica or get_parent() == null:
		return
	if is_instance_valid(active_dome) and active_dome.is_active():
		active_dome.finish()
	var dome := FortressDome.new()
	dome.setup(self, BASTION_DOME_RADIUS * _ult_size(), HEAL_FIELD_DURATION * ult_duration_mult,
		HEAL_FIELD_TICK_INTERVAL, _has_ability_evolution("bastion_mobile_dome"))
	dome.ground_z = _arena_ground_at(global_position)
	get_parent().add_child(dome)
	dome.global_position = global_position
	active_dome = dome
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position + arena_ground_lift(global_position), Color(0.35, 0.95, 0.75, 0.7),
		1.0, dome.radius / 8.0, 0.25, 0.35), "shield", 0.1, 2.0))
	_fx("sound", {"snd": ["heal", 0.05, 0.0]})

# Heil-Tick der Festung: Bastion und Verbündete in der Kuppel.
func fortress_tick(pos: Vector2, radius: float) -> void:
	for node in get_tree().get_nodes_in_group("player"):
		var ally := node as Player
		if ally == null or not is_instance_valid(ally) or ally.current_health <= 0.0 or ally.team_id != team_id:
			continue
		if ally.global_position.distance_to(pos) > radius:
			continue
		ally.heal(HEAL_FIELD_TICK_HEAL * _ult_power())
		if ally.max_shield > 0.0 and ally.current_shield < ally.max_shield and ally.heal_block_timer <= 0.0:
			ally.current_shield = minf(ally.current_shield + HEAL_FIELD_TICK_SHIELD * _ult_power(), ally.max_shield)
			ally.emit_signal("health_changed", ally.current_health, ally.max_health, ally.current_shield, ally.max_shield)
	# Evolution "Pulsfeld": jeder Tick stößt Gegner an der Kuppel zurück.
	if _has_ability_evolution("bastion_pulse"):
		_bastion_pulse(pos)

func _inside_own_dome() -> bool:
	return is_instance_valid(active_dome) and active_dome.is_active() \
		and global_position.distance_to(active_dome.global_position) <= active_dome.radius

# --- Druide: Urkeiler (Ulti) ---

func _start_boar() -> void:
	if boar_timer > 0.0:
		return
	boar_timer = DRUID_BOAR_DURATION * ult_duration_mult
	_boar_saved = {
		"melee": is_melee, "weapon": melee_weapon, "dmg": melee_damage_mult,
		"cd": melee_cooldown, "range": melee_range_bonus,
	}
	cancel_ability_aim()
	is_melee = true
	melee_weapon = "hammer"
	var hammer := Global.get_melee_weapon_data("hammer")
	melee_damage_mult = DRUID_BOAR_MELEE_DAMAGE_MULT * (bullet_damage / maxf(1.0, Global.base_damage)) * _ult_power_no_weapon()
	melee_cooldown = float(hammer["cooldown"]) * 0.8
	melee_cooldown_timer = 0.0
	melee_range_bonus = 0.0
	_boar_hp_bonus = max_health * (DRUID_BOAR_HP_MULT - 1.0)
	max_health += _boar_hp_bonus
	current_health += _boar_hp_bonus
	_set_body_scale(_body_scale * DRUID_BOAR_SCALE)
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(0.6, 0.4, 0.2, 0.85),
		1.0, 9.0, 0.3, 0.35), "explosion", 0.15, -2.0))
	_fx("sound", {"snd": ["hit", 0.1, 0.0], "shake": 0.3})
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)

## Setzt die Größe der Figur; die Kollisionsbox wächst voll mit (Riesen
## kommen bewusst nicht überall durch, Jochen 2026-11-26).
func _set_body_scale(s: float) -> void:
	scale = Vector2(s, s)

## Wie weit die Figur beim Spawnen zusätzlich angehoben werden muss, damit die
## Unterkante der Kollisionsbox (12 px unter dem Ursprung, skaliert) über der
## Standfläche liegt.
func spawn_lift() -> float:
	return maxf(0.0, 12.0 * absf(scale.y) - LevelGenerator.SPAWN_BODY_OFFSET + 1.0)

func _end_boar() -> void:
	boar_timer = 0.0
	if _boar_saved.is_empty():
		return
	is_melee = bool(_boar_saved["melee"])
	melee_weapon = str(_boar_saved["weapon"])
	melee_damage_mult = float(_boar_saved["dmg"])
	melee_cooldown = float(_boar_saved["cd"])
	melee_range_bonus = float(_boar_saved["range"])
	_boar_saved.clear()
	max_health = maxf(1.0, max_health - _boar_hp_bonus)
	current_health = minf(current_health, max_health)
	_boar_hp_bonus = 0.0
	_set_body_scale(_body_scale)
	if is_inside_tree():
		_fx("ring", NetFx.ring_args(global_position, Color(0.5, 0.75, 0.35, 0.7), 1.0, 5.0, 0.25, 0.3))
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)

# Evolution "Raserei": jeder Treffer in Keilergestalt verlängert sie.
func _on_boar_hit() -> void:
	if boar_timer > 0.0 and _has_ability_evolution("druid_frenzy"):
		boar_timer += DRUIDEVO_FRENZY_EXTEND


# Zeitgeber der Helden-Kits (Klingensturm, Keiler, Markierung ...).
func _tick_kit_timers(delta: float) -> void:
	if klinge_combo_timer > 0.0:
		klinge_combo_timer -= delta
		if klinge_combo_timer <= 0.0:
			klinge_combo = 0
	if klinge_reset_lock > 0.0:
		klinge_reset_lock = maxf(0.0, klinge_reset_lock - delta)
	if mark_timer > 0.0:
		mark_timer -= delta
		if mark_timer <= 0.0:
			mark_source = null
	if chain_hit_timer > 0.0:
		chain_hit_timer = maxf(0.0, chain_hit_timer - delta)
	if heal_block_timer > 0.0:
		heal_block_timer = maxf(0.0, heal_block_timer - delta)
	if boar_timer > 0.0 and not is_replica:
		boar_timer -= delta
		if boar_timer <= 0.0:
			_end_boar()
	# Klinge-Evolution "Echowirbel": verzögerter zweiter Wirbel.
	if blade_echo_timer > 0.0:
		blade_echo_timer -= delta
		if blade_echo_timer <= 0.0 and current_health > 0.0 and not is_replica:
			_blade_storm_strike(BLADE_STORM_DAMAGE_MULT * BLADE_ECHO_DAMAGE_MULT, BLADE_STORM_KNOCKBACK)
	if blade_storm_timer > 0.0 and not is_replica:
		blade_storm_timer -= delta
		blade_storm_tick -= delta
		_blade_storm_deflect()
		if blade_storm_tick <= 0.0 and current_health > 0.0:
			blade_storm_tick = BLADE_STORM_TICK
			_blade_storm_strike(BLADE_STORM_TICK_DAMAGE_MULT, BLADE_STORM_TICK_KNOCKBACK, true)
		if blade_storm_timer <= 0.0:
			blade_storm_timer = 0.0
			# Zum Schluss ein großer Wirbel, mit Echowirbel folgt ein zweiter.
			_blade_storm_strike(BLADE_STORM_DAMAGE_MULT, BLADE_STORM_KNOCKBACK)
			if _has_ability_evolution("klinge_echo"):
				blade_echo_timer = BLADE_ECHO_DELAY

# Nova-Evolution "Schwarzes Loch": Kugeln nahe am Kern werden verschluckt.
func _blackhole_swallow(well: Dictionary, pos: Vector2) -> void:
	var radius := NOVAEVO_BLACKHOLE_RADIUS * _ult_size()
	var eaten: int = int(well.get("eaten", 0))
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.is_replica or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		if b.global_position.distance_to(pos) > radius:
			continue
		if b.block_by_drone():
			eaten += 1
	well["eaten"] = eaten

# Am Ende spuckt das Schwarze Loch die Kugeln als Novas Kugeln wieder aus.
func _blackhole_release(well: Dictionary, pos: Vector2) -> void:
	var eaten: int = mini(int(well.get("eaten", 0)), 24)
	if eaten <= 0 or get_parent() == null:
		return
	for i in range(eaten):
		var dir := Vector2.RIGHT.rotated(TAU * float(i) / float(eaten))
		var b = bullet_scene.instantiate()
		b.shooter = self
		b.damage = bullet_damage * 0.6 * _ult_power_no_weapon()
		b.velocity = dir * bullet_speed
		b.modulate = Color(0.8, 0.6, 1.0)
		b.from_ability = true
		b.global_position = pos + dir * 20.0
		get_parent().add_child(b)

# ============================================================
# Ulti (Taste E)
# ============================================================

func has_ult() -> bool:
	return ult_max_cooldown > 0.0

# Die Abklingzeit läuft über Rundenwechsel weiter. Beim ersten Mal im Match
# startet die Ulti halb geladen.
func _load_ult_timer() -> void:
	if not has_ult():
		ult_timer = 0.0
		return
	if player_index < 1 or player_index > Global.player_ult_timers.size():
		ult_timer = ult_max_cooldown * 0.5
		return
	var stored: float = Global.player_ult_timers[player_index - 1]
	ult_timer = ult_max_cooldown * 0.5 if stored < 0.0 else minf(stored, ult_max_cooldown)
	Global.player_ult_timers[player_index - 1] = ult_timer

func _store_ult_timer() -> void:
	if is_replica or not has_ult():
		return
	if player_index >= 1 and player_index <= Global.player_ult_timers.size():
		Global.player_ult_timers[player_index - 1] = ult_timer

func use_ultimate(target = null) -> void:
	if not can_control() or stun_timer > 0.0 or is_replica:
		return
	if not has_ult() or ult_timer > 0.0:
		return
	ult_timer = ult_max_cooldown
	_store_ult_timer()
	match Global.get_player_hero_id(player_index):
		"volt":
			_start_overcharge()
		"phantom":
			_start_hunt()
		"vampire":
			_vampire_bat_swarm()
		VAMP_MELEE_ID:
			# Ohne Blutkugel in Reichweite bleibt die Ulti geladen.
			if not _vamp_melee_call_orbs():
				ult_timer = 0.0
				_store_ult_timer()
		"ignis":
			_start_meteor_shower(target)
		"nova":
			_cast_singularity_ult(target)
		"spore":
			_start_plague()
		"klinge":
			_start_blade_storm()
		"bastion":
			_raise_fortress()
		"druid":
			_start_boar()
		"zeitschlaeger":
			_start_time_stop()
		FLOCKE_ID:
			_start_blizzard(target)

# ============================================================
# Flocke: Kältehauch, Gletscherlanze, Schlitterschritt, Blizzard
# ============================================================

func flocke_shard_interval() -> int:
	return FLOCKEEVO_FAST_SHARD_INTERVAL if _has_ability_evolution("flocke_passive_fast") else FLOCKE_PASSIVE_SHARD_INTERVAL

# Gletscherlanze: gerader Eisstrahl bis zur ersten Wand. Trifft jeden Gegner
# auf der Linie (durchschlagend), verlangsamt stark und endet in einer Eisnova.
func _flocke_lance() -> void:
	if is_replica or get_parent() == null:
		return
	var dir := aim_direction.normalized()
	# Gezielt: Strahl Richtung Zielpunkt, die Eisnova landet dort (oder an
	# der ersten Wand davor). Ohne Ziel (Bots, Tastatur): volle Reichweite.
	var reach := -1.0
	if _cast_has_target:
		var from := _flocke_lance_origin()
		if _cast_target.distance_squared_to(from) > 1.0:
			dir = (_cast_target - from).normalized()
		reach = _flocke_lance_reach(from, _cast_target)
	if dir.length_squared() < 0.01:
		dir = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	var dirs: Array[Vector2] = [dir]
	var dmg_share := 1.0
	# Evolution "Lanzenhagel": Fächer aus mehreren schwächeren Lanzen.
	if _has_ability_evolution("flocke_lance_fan"):
		dirs.clear()
		dmg_share = FLOCKEEVO_FAN_DAMAGE_SHARE
		for i in range(FLOCKEEVO_FAN_COUNT):
			var off := (float(i) - float(FLOCKEEVO_FAN_COUNT - 1) * 0.5) * deg_to_rad(FLOCKEEVO_FAN_ANGLE_DEG)
			dirs.append(dir.rotated(off))
	_fx("sound", {"snd": ["laser_small", 0.1, 0.0], "shake": 0.08})
	for d in dirs:
		_flocke_cast_lance(d, dmg_share, reach)

func _flocke_lance_origin() -> Vector2:
	return muzzle.global_position if muzzle != null else global_position

# Strahllänge bis zum Zielpunkt, geklemmt auf Mindest- und volle Reichweite.
func _flocke_lance_reach(from: Vector2, point: Vector2) -> float:
	var full := FLOCKE_LANCE_RANGE * ability_range_mult
	return clampf(from.distance_to(point), minf(FLOCKE_LANCE_MIN_RANGE, full), full)

# reach < 0: volle Reichweite.
func flocke_lance_end(from: Vector2, dir: Vector2, reach: float = -1.0) -> Vector2:
	if reach < 0.0:
		reach = FLOCKE_LANCE_RANGE * ability_range_mult
	var to := from + dir * reach
	if not is_inside_tree():
		return to
	var query := PhysicsRayQueryParameters2D.create(from, to, 1)
	query.exclude = [get_rid()]
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		to = (hit["position"] as Vector2) - dir * 4.0
	return _clamp_to_map(to)

func _flocke_cast_lance(dir: Vector2, dmg_share: float, reach: float = -1.0) -> void:
	var from := _flocke_lance_origin()
	var to := flocke_lance_end(from, dir, reach)
	var width := FLOCKE_LANCE_WIDTH * ability_radius_mult
	var damage := FLOCKE_LANCE_DAMAGE * ability_damage_mult * dmg_share
	for e in _opponents_within((from + to) * 0.5, from.distance_to(to) * 0.5 + width + 30.0):
		var p: Vector2 = e.global_position
		var closest := Geometry2D.get_closest_point_to_segment(p, from, to)
		var extra: float = float(e.get("radius")) if e is HordeEnemy else 12.0
		if closest.distance_to(p) > width + extra:
			continue
		_ability_hit(e, damage, dir * 120.0)
		e.apply_freeze(FLOCKE_LANCE_CHILL * ability_duration_mult, self)
	# Strahl: breiter, kalter Schein mit hellem Kern.
	_fx("zap", NetFx.zap_args(from, to, Color(0.55, 0.85, 1.0, 0.55), 11.0 * ability_radius_mult, 0.35))
	_fx("zap", NetFx.zap_args(from, to, Color(0.92, 0.99, 1.0, 0.95), 3.5, 0.3, 6, 1.5))
	_fx("ring", NetFx.ring_args(to, Color(0.8, 0.96, 1.0, 0.9), 1.0, FLOCKE_LANCE_NOVA_RADIUS * ability_radius_mult / 8.0, 0.18, 0.3, 3, true))
	spawn_effect_zone(EffectZone.Kind.ICE, to, FLOCKE_LANCE_NOVA_RADIUS * ability_radius_mult, 1.2, {
		"tick_interval": 0.2,
		"freeze_duration": FLOCKE_LANCE_CHILL,
	})
	# Evolution "Frostbahn": entlang der Lanze bleibt Eis liegen.
	if _has_ability_evolution("flocke_lance_trail"):
		var steps := int(from.distance_to(to) / FLOCKEEVO_TRAIL_STEP)
		for i in range(1, steps):
			spawn_effect_zone(EffectZone.Kind.ICE, from.lerp(to, float(i) / float(steps)), 26.0, 3.0, {
				"tick_interval": 0.3,
				"freeze_duration": 1.0,
			})

# Blizzard: Schneesturm am Zielpunkt. Schaden und starke Verlangsamung; wer
# FLOCKE_BLIZZARD_FREEZE_AFTER Sekunden darin steht, friert kurz ein.
func _start_blizzard(target) -> void:
	if is_replica or get_parent() == null:
		return
	var center := _ult_cast_point(target)
	var radius := FLOCKE_BLIZZARD_RADIUS * _ult_size()
	var duration := FLOCKE_BLIZZARD_DURATION * ult_duration_mult
	var storm := FlockeBlizzard.new()
	storm.setup(self, radius, duration, FLOCKE_BLIZZARD_DPS * FLOCKE_BLIZZARD_TICK * _ult_power())
	get_parent().add_child(storm)
	storm.global_position = center
	# Optik für alle (Clients bekommen die Zone über das Netz).
	spawn_effect_zone(EffectZone.Kind.BLIZZARD, center, radius, duration, {"visual_only": true})
	_fx("sound", {"snd": ["warning", 0.1, -4.0], "shake": 0.15})

# ============================================================
# Vampire: Blutkugeln, Blutgeschosse, Blutsturm, Fledermausschwarm
# ============================================================

# Host/offline: Blutkugel an pos erzeugen (auch ohne Treffer, z. B. für den
# Dash des Nahkampf-Vampirs).
func spawn_blood_orb(pos: Vector2) -> BloodOrb:
	if is_replica or get_parent() == null:
		return null
	return BloodOrb.spawn(get_parent(), pos, self, arena_z if ArenaMode.active else 0.0)

# Ein Angriffstreffer eines Vampirs an einem Gegner (aus Player.take_damage und
# HordeEnemy.take_damage). Kisten, Objekte und Piñatas zählen nicht. Der Zähler
# läuft über alle Gegner, die Treffer müssen nicht denselben treffen.
func register_vampire_hit(target: Node2D) -> void:
	if is_replica or not is_instance_valid(target):
		return
	vampire_hit_count += 1
	var interval := VAMPIRE_FRENZY_HIT_INTERVAL if _has_ability_evolution("vampire_frenzy") else VAMPIRE_ORB_HIT_INTERVAL
	if vampire_hit_count >= interval:
		vampire_hit_count = 0
		if Global.get_player_hero_id(player_index) == "vampire":
			vampire_add_orb()
		else:
			spawn_blood_orb(target.global_position)

# Größe des Kugel-Vorrats mit Karten (Blutreserve, Blutkrone).
func vampire_orbit_max() -> int:
	var n := VAMPIRE_ORBIT_MAX
	if _has_ability_evolution("vampire_orbs_more"):
		n += VAMPIRE_ORBIT_CARD_ADD
	if _has_ability_evolution("vampire_orbs_more2"):
		n += VAMPIRE_ORBIT_CARD_ADD
	return n

# Fernkampf-Vampir: eine Kugel in den kreisenden Vorrat. false = Vorrat voll.
func vampire_add_orb() -> bool:
	if is_replica or vampire_orbs >= vampire_orbit_max():
		return false
	vampire_orbs += 1
	_fx("ring", NetFx.ring_args(global_position, Color(0.85, 0.05, 0.15, 0.7), 0.3, 2.0, 0.14, 0.18))
	return true

# Lage der i-ten kreisenden Kugel relativ zum Vampir (Host und Clients
# rechnen gleich, über die Uhrzeit).
func vampire_orb_offset(i: int, count: int = -1) -> Vector2:
	var n := vampire_orbs if count < 0 else count
	var t := float(Time.get_ticks_msec()) / 1000.0
	var a := t * VAMPIRE_ORBIT_SPEED + TAU * float(i) / float(maxi(n, 1))
	# Mit vielen Kugeln wird der Kreis etwas größer, damit sie nicht kleben.
	var r := VAMPIRE_ORBIT_RADIUS + maxf(0.0, float(n - VAMPIRE_ORBIT_MAX)) * 2.0
	return Vector2(cos(a) * r, sin(a) * r * 0.55 - 4.0)

# Zieht eine Blutkugel in der Nähe gerade an? Gilt nur für Vampire.
func wants_blood_orb() -> bool:
	if current_health <= 0.0 or is_dead:
		return false
	match Global.get_player_hero_id(player_index):
		"vampire":
			return vampire_orbs < vampire_orbit_max() or current_health < max_health - 0.5
		VAMP_MELEE_ID:
			# Blutritter: Schild bis VAMP_MELEE_SHIELD_CAP x Max-HP, auch bei voller HP.
			return current_shield < max_health * VAMP_MELEE_SHIELD_CAP - 0.5
	return false

# Aus dieser Nähe zieht der Vampir freie Blutkugeln an.
func blood_orb_magnet_radius() -> float:
	if Global.get_player_hero_id(player_index) == "vampire":
		return VAMPIRE_ORB_MAGNET_RADIUS
	return BloodOrb.MAGNET_RADIUS

# Kugel berührt: true = verbraucht. Jeder Vampir hat hier seine Regel.
func on_blood_orb_pickup(_orb: BloodOrb) -> bool:
	if not wants_blood_orb():
		return false
	match Global.get_player_hero_id(player_index):
		"vampire":
			if vampire_add_orb():
				return true
			heal(VAMPIRE_ORB_HEAL)
			return true
		VAMP_MELEE_ID:
			return _vamp_melee_absorb_orb()
	return false

# Blutgeschosse: jede kreisende Kugel startet kurz nacheinander als
# zielsuchendes Geschoss (BloodMissile).
func _vampire_fire_missiles() -> void:
	if is_replica or get_parent() == null:
		return
	var count := vampire_orbs
	vampire_orbs = 0
	var s_scale := absf(scale.x) if absf(scale.x) > 0.01 else 1.0
	for i in range(count):
		var m := BloodMissile.new()
		m.owner_player = self
		m.arena_z = arena_z
		m.owner_index = player_index
		m.speed = VAMPIRE_MISSILE_SPEED * clampf(ability_range_mult, 0.7, 1.6)
		m.delay = VAMPIRE_MISSILE_INTERVAL * float(i)
		var off := vampire_orb_offset(i, count) * s_scale
		var aim := aim_direction.normalized() if aim_direction.length_squared() > 0.01 else Vector2.RIGHT
		# Startet nach außen und leicht in Zielrichtung, dann sucht es das Ziel.
		m.velocity = (off.normalized() * 0.6 + aim).normalized() * VAMPIRE_MISSILE_SPEED * 0.45
		var pos := global_position + off
		m.position = pos
		get_parent().add_child(m)
		m.global_position = pos
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(0.85, 0.05, 0.15, 0.8),
		0.4, 2.6, 0.16, 0.2), "teleport", 0.15, -4.0))

# Ein Blutgeschoss trifft: kleine Explosion, heilt den Vampir.
func vampire_missile_hit(pos: Vector2) -> void:
	var radius := VAMPIRE_MISSILE_RADIUS * ability_radius_mult
	var damage := VAMPIRE_MISSILE_DAMAGE * ability_damage_mult
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(0.85, 0.05, 0.12, 0.9), 0.5, radius / 8.0, 0.16, 0.22),
		"hit", 0.2, -3.0))
	var hit_any := false
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, damage, dir.normalized() * VAMPIRE_MISSILE_KNOCKBACK)
		hit_any = true
		if _has_ability_evolution("vampire_burst_slow"):
			p.apply_freeze(VAMPIRE_CLOT_SLOW)
	if hit_any and current_health > 0.0:
		var amount := VAMPIRE_MISSILE_HEAL
		if _has_ability_evolution("vampire_burst_leech"):
			amount += VAMPIRE_LEECH_HEAL
		heal(amount)

# Vampir-Dashs stürmen durch andere Eber hindurch: für die Dauer des Dashs
# keine Kollision mit Spielern.
func _vampire_dash_ghost(enable: bool) -> void:
	if not enable:
		for body in _vampire_dash_ghosted:
			if is_instance_valid(body):
				remove_collision_exception_with(body)
		_vampire_dash_ghosted.clear()
		return
	for node in get_tree().get_nodes_in_group("player"):
		if node != self and node is PhysicsBody2D and not _vampire_dash_ghosted.has(node):
			add_collision_exception_with(node)
			_vampire_dash_ghosted.append(node)

# Blutsturm: jeder Gegner, den der Dash berührt, einmal pro Dash.
func _vampire_dash_tick() -> void:
	for p in _opponents_within(global_position, VAMPIRE_DASH_HIT_RADIUS):
		if _vampire_dash_hits.has(p):
			continue
		_vampire_dash_hits.append(p)
		var dash_damage := VAMPIRE_DASH_DAMAGE * ability_damage_mult
		if _has_ability_evolution("vampire_dash_strong"):
			dash_damage *= VAMPIRE_STRONG_DASH_MULT
		_ability_hit(p, dash_damage, dash_dir * 120.0)
		_fx("ring", NetFx.with_sound(NetFx.ring_args(p.global_position + lift_of(p),
			Color(0.85, 0.05, 0.15, 0.85), 0.4, 2.2, 0.18, 0.2), "hit", 0.2, -2.0))

func _vampire_bat_swarm() -> void:
	if is_replica or get_parent() == null:
		return
	var orbs := BloodOrb.free_orbs(get_tree(), global_position, VAMPIRE_ULT_RANGE)
	orbs.sort_custom(func(a, b): return a.global_position.distance_squared_to(global_position) \
		< b.global_position.distance_squared_to(global_position))
	var spots: Array = []
	# Grundschwarm kommt aus dem Vampir, im Fächer verteilt, damit man die
	# Fledermäuse einzeln sieht.
	var missing := VAMPIRE_KING_MIN_BATS if _has_ability_evolution("vampire_bat_king") else VAMPIRE_ULT_MIN_BATS
	for i in range(missing):
		var a := -PI * 0.5 + (float(i) - (missing - 1) * 0.5) * 0.7
		spots.append(global_position + Vector2(0.0, -12.0) + Vector2.from_angle(a) * VAMPIRE_BAT_SPAWN_SPREAD)
	# Jede Kugel im Vorrat wird eine zusätzliche Fledermaus.
	var s_scale := absf(scale.x) if absf(scale.x) > 0.01 else 1.0
	for i in range(vampire_orbs):
		if spots.size() >= VAMPIRE_ULT_MAX_BATS:
			break
		spots.append(global_position + vampire_orb_offset(i) * s_scale)
	vampire_orbs = 0
	# Freie Kugeln in Reichweite ebenfalls.
	for orb in orbs:
		if spots.size() >= VAMPIRE_ULT_MAX_BATS:
			break
		spots.append(orb.take())
	# Höchstens VAMPIRE_ULT_MAX_BATS eigene Fledermäuse gleichzeitig: die
	# ältesten machen Platz für den neuen Schwarm.
	var mine: Array = []
	for b in get_tree().get_nodes_in_group(VampireBat.GROUP):
		if b is VampireBat and (b as VampireBat).owner_player == self and (b as VampireBat).is_active():
			mine.append(b)
	var too_many := mine.size() + spots.size() - VAMPIRE_ULT_MAX_BATS
	for i in range(mini(too_many, mine.size())):
		(mine[i] as VampireBat).pop()
	for i in range(spots.size()):
		var pos: Vector2 = spots[i]
		var bat := VampireBat.new()
		# Jede Fledermaus bekommt einen eigenen Platz im Schwarm.
		bat.slot_angle = TAU * float(i) / float(spots.size())
		bat.owner_player = self
		bat.owner_index = player_index
		bat.team_id = team_id
		bat.max_hp = VAMPIRE_BAT_HP
		bat.hp = bat.max_hp
		bat.speed = VAMPIRE_BAT_SPEED
		bat.bite_damage = VAMPIRE_BAT_DAMAGE * ability_damage_mult
		bat.bite_interval = VAMPIRE_BAT_BITE_INTERVAL
		if _has_ability_evolution("vampire_bat_king"):
			bat.heal_share = VAMPIRE_KING_BITE_HEAL
		if ArenaMode.active:
			bat.arena_z = arena_z
		bat.position = pos
		get_parent().add_child(bat)
		bat.global_position = pos
		_fx("ring", NetFx.ring_args(pos, Color(0.4, 0.05, 0.3, 0.85), 0.4, 2.6, 0.2, 0.25))
	_fx("sound", {"snd": ["teleport", 0.15, 0.0]})

# ============================================================
# Zeitschläger: Taktschlag, Zeitblase, Rückspul, Zeitstopp
# ============================================================

func _reset_time_state() -> void:
	zeit_hit_count = 0
	_zeit_hist.clear()
	_zeit_hist_timer = 0.0
	_zeit_damage_log.clear()
	_end_time_stop(false)
	time_frozen_timer = 0.0
	time_frozen_by = null
	_time_frozen_damage = 0.0
	_time_frozen_knockback = Vector2.ZERO
	time_slow_timer = 0.0
	time_slow_mult = 1.0
	time_haste_timer = 0.0
	time_haste_mult = 1.0

func is_time_stopping() -> bool:
	return zeit_stop_timer > 0.0

func is_time_frozen() -> bool:
	return time_frozen_timer > 0.0

# Verlangsamung durch Taktschlag oder Zeitblase; die stärkste gilt.
func apply_time_slow(mult: float, duration: float) -> void:
	if time_slow_timer <= 0.0 or mult < time_slow_mult:
		time_slow_mult = clampf(mult, 0.05, 1.0)
	time_slow_timer = maxf(time_slow_timer, duration)

func apply_time_haste(mult: float, duration: float) -> void:
	time_haste_mult = maxf(1.0, mult)
	time_haste_timer = maxf(time_haste_timer, duration)

func _zeit_rewind_window() -> float:
	var window := ZEIT_REWIND_SECONDS
	if _has_ability_evolution("zeit_rewind_long"):
		window += ZEITEVO_LONG_REWIND_ADD
	return window

# Verlauf für Rückspul. Läuft auf jedem Rechner, damit auch ein Client sein
# Nachbild sieht; zurückgesprungen wird nur dort, wo simuliert wird.
func _zeit_track(delta: float) -> void:
	if Global.get_player_hero_id(player_index) != "zeitschlaeger":
		return
	_zeit_clock += delta
	_zeit_hist_timer -= delta
	if _zeit_hist_timer <= 0.0:
		_zeit_hist_timer = ZEIT_REWIND_SAMPLE
		_zeit_hist.append({"pos": global_position, "z": arena_z})
		var keep := int(ceil(_zeit_rewind_window() / ZEIT_REWIND_SAMPLE)) + 1
		while _zeit_hist.size() > keep:
			_zeit_hist.pop_front()
	var window := _zeit_rewind_window()
	while not _zeit_damage_log.is_empty() and _zeit_clock - float(_zeit_damage_log[0][0]) > window:
		_zeit_damage_log.pop_front()
	_update_zeit_ghost()

# Leben, das Rückspul jetzt zurückgeben würde.
func zeit_rewind_heal_amount() -> float:
	var total := 0.0
	for entry in _zeit_damage_log:
		total += float(entry[1])
	return total * ZEIT_REWIND_HEAL_SHARE

func zeit_rewind_point() -> Vector2:
	if _zeit_hist.is_empty():
		return global_position
	return _zeit_hist[0]["pos"]

# Blasses Nachbild an der Rückspul-Stelle, nur für den Spieler selbst.
func _update_zeit_ghost() -> void:
	var show := _is_local_human() and current_health > 0.0 and not _zeit_hist.is_empty() \
		and dash_charges > 0 and zeit_rewind_point().distance_to(global_position) > 24.0
	if not show:
		if is_instance_valid(_zeit_ghost):
			_zeit_ghost.visible = false
		return
	if not is_instance_valid(_zeit_ghost):
		var ghost := PigModular.new()
		ghost.setup(sprite.fur_color, sprite.eye_color, sprite.pants_color)
		if sprite is PigModular:
			ghost.apply_parts((sprite as PigModular).get_parts())
		ghost.set_outfit(sprite.outfit_id)
		ghost.set_team_color(sprite.team_color)
		ghost.set_tusk_shape(sprite.tusk_shape)
		ghost.animate = false
		ghost.follow_parent_motion = false
		ghost.modulate = Color(0.7, 0.85, 1.0, 0.28)
		ghost.z_index = -1
		_add_round_effect(ghost)
		_zeit_ghost = ghost
	_zeit_ghost.visible = true
	_zeit_ghost.scale = sprite.scale * scale
	_zeit_ghost.flip_h = sprite.flip_h
	_zeit_ghost.global_position = zeit_rewind_point() + (sprite.global_position - global_position)

func _zeit_rewind() -> void:
	if is_replica:
		return
	var start := global_position
	var target := zeit_rewind_point()
	var z_target: float = _zeit_hist[0]["z"] if not _zeit_hist.is_empty() else arena_z
	var healed := zeit_rewind_heal_amount()
	var gold := Color(1.0, 0.82, 0.38, 0.9)
	_fx("ring", NetFx.with_sound(NetFx.ring_args(start, gold, 0.5, 4.0, 0.22, 0.3), "teleport", 0.1, -1.0))
	if _has_ability_evolution("zeit_rewind_rift"):
		_zeit_rift(start)
	global_position = target
	if ArenaMode.active:
		arena_z = z_target
	velocity = Vector2.ZERO
	is_invulnerable = true
	ability_invuln_timer = maxf(ability_invuln_timer, VOLT_DASH_INVULN)
	_fx("ring", NetFx.ring_args(target, Color(0.6, 0.85, 1.0, 0.9), 0.3, 3.0, 0.2, 0.3))
	if healed > 0.0:
		heal(healed)
	if _has_ability_evolution("zeit_rewind_cleanse"):
		poison_ticks_left = 0
		burn_ticks_left = 0
		freeze_timer = 0.0
		time_slow_timer = 0.0
		_refresh_poison_visual()
		current_shield = minf(max_shield + ZEITEVO_CLEANSE_SHIELD, current_shield + ZEITEVO_CLEANSE_SHIELD)
		emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	# Der Verlauf beginnt neu, sonst springt der nächste Rückspul in dieselbe Zeit.
	_zeit_hist.clear()
	_zeit_hist_timer = 0.0
	_zeit_damage_log.clear()

# Evolution "Zeitriss": Explosion an der verlassenen Stelle.
func _zeit_rift(pos: Vector2) -> void:
	var radius := ZEITEVO_RIFT_RADIUS * ability_radius_mult
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(0.6, 0.85, 1.0, 0.9), 0.8, radius / 8.0, 0.25, 0.3), "explosion", 0.2, -3.0))
	Seesaw.blast_all(get_tree(), pos, radius, 0.6)
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, ZEITEVO_RIFT_DAMAGE * ability_damage_mult, dir.normalized() * ZEITEVO_RIFT_KNOCKBACK)

# Chronos Drive: kleine Zeitblase am Startpunkt des Dashs.
func _spawn_dash_time_bubble(pos: Vector2) -> void:
	if is_replica or get_parent() == null:
		return
	var bubble := TimeBubble.new()
	bubble.owner_player = self
	bubble.team_id = team_id
	bubble.radius = DASH_BUBBLE_RADIUS
	bubble.duration = DASH_BUBBLE_DURATION
	bubble.slow = ZEIT_BUBBLE_SLOW
	bubble.bullet_scale = ZEIT_BUBBLE_BULLET_SCALE
	if ArenaMode.active:
		bubble.arena_z = arena_z
	bubble.position = pos
	get_parent().add_child(bubble)
	bubble.global_position = pos

# Sonic Dash: Wer beim Dash berührt wird, ist kurz betäubt (einmal pro Dash).
func _dash_stun_tick() -> void:
	for target in _opponents_within(global_position, DASH_STUN_RADIUS * _body_scale / BASE_CHARACTER_SCALE):
		if _dash_stunned.has(target) or not target.has_method("apply_stun"):
			continue
		_dash_stunned.append(target)
		target.apply_stun(dash_stun, self)
		_fx("ring", NetFx.with_sound(NetFx.ring_args(target.global_position, Color(1.0, 0.95, 0.3, 0.8), 0.3, 3.0, 0.15, 0.2), "bounce", 0.2, 0.0))

# Spiegelkoloss: In regelmäßigen Abständen prallt eine feindliche Kugel zurück.
func _mirror_bullets(delta: float) -> void:
	if _bullet_mirror_timer > 0.0:
		_bullet_mirror_timer -= delta
		return
	var reach := BULLET_MIRROR_RADIUS * _body_scale / BASE_CHARACTER_SCALE
	for b in get_tree().get_nodes_in_group("bullet"):
		if not is_instance_valid(b) or b.shooter == self:
			continue
		if is_instance_valid(b.shooter) and b.shooter is Player and b.shooter.team_id == team_id:
			continue
		if global_position.distance_to(b.global_position) > reach:
			continue
		b.shooter = self
		b.target_enemy = _homing_target()
		b.velocity = -b.velocity * 1.1
		b.modulate = Color(0.9, 0.65, 1.0)
		_bullet_mirror_timer = BULLET_MIRROR_COOLDOWN
		_fx("sound", {"snd": ["bounce", 0.3, 3.0]})
		return

func _spawn_time_bubble() -> void:
	if is_replica or get_parent() == null:
		return
	var bubble := TimeBubble.new()
	bubble.owner_player = self
	bubble.team_id = team_id
	bubble.radius = ZEIT_BUBBLE_RADIUS * ability_radius_mult
	bubble.duration = ZEIT_BUBBLE_DURATION * ability_duration_mult
	bubble.slow = ZEIT_BUBBLE_SLOW
	bubble.bullet_scale = ZEIT_BUBBLE_BULLET_SCALE
	if _has_ability_evolution("zeit_bubble_decay"):
		bubble.decay_dps = ZEITEVO_DECAY_DPS * ability_damage_mult
	if _has_ability_evolution("zeit_bubble_haste"):
		bubble.haste_mult = ZEITEVO_HASTE_MULT
	if ArenaMode.active:
		bubble.arena_z = arena_z
	bubble.position = global_position
	get_parent().add_child(bubble)
	bubble.global_position = global_position
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.82, 0.38, 0.8),
		0.5, bubble.radius / 8.0, 0.25, 0.35), "teleport", 0.2, -4.0))

# Taktschlag: aus _melee_strike für jeden Treffer, der angekommen ist.
func _zeit_register_hit(target) -> void:
	var fast := _has_ability_evolution("zeit_passive_fast")
	var interval := ZEITEVO_FAST_HIT_INTERVAL if fast else ZEIT_PASSIVE_HIT_INTERVAL
	zeit_hit_count += 1
	if zeit_hit_count < interval:
		return
	zeit_hit_count = 0
	var duration := ZEITEVO_FAST_SLOW_DURATION if fast else ZEIT_PASSIVE_SLOW_DURATION
	target.apply_time_slow(1.0 - ZEIT_PASSIVE_SLOW, duration)
	_fx("ring", NetFx.with_sound(NetFx.ring_args(target.global_position, Color(1.0, 0.82, 0.38, 0.85),
		0.4, 3.2, 0.2, 0.25), "bounce", 0.1, -4.0))

func _start_time_stop() -> void:
	if is_replica:
		return
	var duration := ZEIT_STOP_DURATION * ult_duration_mult
	zeit_stop_timer = duration
	TimeBubble.register_stopper(self)
	_zeit_stop_victims.clear()
	for node in get_tree().get_nodes_in_group("player"):
		var p := node as Player
		if p == null or p == self or not is_instance_valid(p) or p.current_health <= 0.0 or p.team_id == team_id:
			continue
		p.begin_time_freeze(self, duration)
		_zeit_stop_victims.append(p)
	# Horden-Modus: Zeitstopp hält die Gegner an (Bosse kürzer, siehe apply_stun).
	if HordeDirector.current != null:
		for node in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
			var e := node as HordeEnemy
			if e != null and not e.is_dead:
				e.apply_stun(duration)
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(0.75, 0.9, 1.0, 0.9),
		1.0, 60.0, 0.5, 0.6), "shield", 0.0, 2.0))
	Global.shake_camera(0.25)

# Ende des Zeitstopps beim Verursacher (Ablauf, Tod oder Rundenwechsel).
func _end_time_stop(release: bool = true) -> void:
	if zeit_stop_timer <= 0.0 and _zeit_stop_victims.is_empty():
		TimeBubble.unregister_stopper(self)
		return
	zeit_stop_timer = 0.0
	TimeBubble.unregister_stopper(self)
	for p in _zeit_stop_victims:
		if is_instance_valid(p) and p.time_frozen_by == self:
			if release:
				p.release_time_freeze()
			else:
				p.time_frozen_timer = 0.0
				p.time_frozen_by = null
				p._time_frozen_damage = 0.0
				p.stun_timer = p._stun_before_freeze
	_zeit_stop_victims.clear()

func begin_time_freeze(by: Player, duration: float) -> void:
	interrupt_rush()
	if is_blocking:
		_end_block()
	time_frozen_by = by
	if time_frozen_timer <= 0.0:
		_stun_before_freeze = stun_timer
	time_frozen_timer = duration
	# Betäubung sperrt alle Eingaben und Bots; danach gilt die alte wieder.
	stun_timer = maxf(stun_timer, duration)
	_time_frozen_damage = 0.0
	_time_frozen_knockback = Vector2.ZERO
	velocity = Vector2.ZERO
	_refresh_poison_visual()

func _tick_time_frozen(delta: float) -> void:
	velocity = Vector2.ZERO
	time_frozen_timer -= delta
	if time_frozen_timer <= 0.0 or not is_instance_valid(time_frozen_by):
		release_time_freeze()

# Die gestauten Treffer schlagen gesammelt ein.
func release_time_freeze() -> void:
	var by := time_frozen_by
	var stored := _time_frozen_damage
	var kb := _time_frozen_knockback
	var was_frozen := time_frozen_timer > 0.0 or by != null
	time_frozen_timer = 0.0
	time_frozen_by = null
	_time_frozen_damage = 0.0
	_time_frozen_knockback = Vector2.ZERO
	if was_frozen:
		stun_timer = _stun_before_freeze
		_stun_before_freeze = 0.0
	_refresh_poison_visual()
	if stored <= 0.0 or current_health <= 0.0:
		return
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.82, 0.38, 0.95),
		0.8, clampf(stored / 6.0, 3.0, 14.0), 0.3, 0.35), "explosion", 0.15, 0.0))
	pending_damage_cause = "time_stop"
	take_damage(stored, kb, by if is_instance_valid(by) else null)

# Gestauter Schaden, den ein Eingefrorener gerade gesammelt hat.
func get_time_frozen_damage() -> float:
	return _time_frozen_damage

# --- Druide: Wurzelwall ---
func _place_druid_wall() -> void:
	if is_replica or get_parent() == null:
		return
	var placement: Dictionary
	if _cast_has_target:
		placement = _druid_wall_placement(_cast_target, true)
	else:
		# Bots/Tastatur: feste Entfernung. Eher waagerecht gezielt steht die
		# Wand wie bisher genau senkrecht.
		var aim := aim_direction.normalized()
		if aim.length_squared() < 0.1:
			aim = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
		if not ArenaMode.active and absf(aim.x) > 0.7:
			aim = Vector2(signf(aim.x), 0.0)
		placement = _druid_wall_placement(global_position + aim * (DRUID_WALL_DISTANCE + DRUID_WALL_THICKNESS * 0.5), false)
	var wall_len: float = placement["len"]
	var thick: float = placement["thick"]
	var center: Vector2 = placement["pos"]
	var rot: float = placement["rot"]
	var own: Array = []
	for w in get_tree().get_nodes_in_group("druid_wall"):
		if is_instance_valid(w) and not w.is_queued_for_deletion() and w.owner_player == self:
			own.append(w)
	# Älteste Wand zerfällt, wenn das Limit erreicht ist.
	while own.size() >= druid_max_walls:
		own.pop_front().discard()
	var wall := DruidWall.new()
	wall.setup(self, wall_len, thick, DRUID_WALL_DURATION * ability_duration_mult, DRUID_WALL_HP * ability_damage_mult)
	if _has_ability_evolution("druid_elemental"):
		wall.elemental = true
		wall.element_interval = DRUID_ELEMENT_INTERVAL
		wall.element_color = _druid_element_color()
		wall.element_kinds = _druid_element_kinds()
	if _has_ability_evolution("druid_lifebark"):
		wall.heal_per_sec = DRUID_LIFEBARK_HPS * ability_damage_mult
	wall.position = center
	wall.rotation = rot
	wall.web = bool(placement.get("web", false))
	wall.grow_origin = float(placement.get("origin", 0.0))
	wall.base_z = _arena_ground_at(center)
	get_parent().add_child(wall)
	wall.global_position = center
	_druid_wall_spawn_hit(wall)
	wall.push_out_players()
	_fx("ring", NetFx.with_sound(NetFx.ring_args(center + arena_ground_lift(center), Color(0.45, 0.8, 0.3, 0.8),
		1.0, wall_len / 14.0, 0.2, 0.3), "crater_thud", 0.15, -6.0))

## Wurzelwall bricht hervor: Gegner, die in oder direkt an der Wand stehen,
## bekommen Schaden (Fähigkeitsschaden-Karten zählen) und werden verlangsamt.
func _druid_wall_spawn_hit(wall: DruidWall) -> void:
	var reach := DRUID_WALL_SPAWN_REACH
	var dmg := DRUID_WALL_SPAWN_DAMAGE * ability_damage_mult
	var radius := wall.length * 0.5 + wall.thickness + reach + 30.0
	var normal := Vector2.DOWN.rotated(wall.rotation)
	for target in _opponents_within(wall.global_position, radius):
		var center: Vector2 = target.global_position
		if target is Player:
			if not wall.overlaps_height(target):
				continue
			var cs = target.get("collision_shape")
			if cs is CollisionShape2D and is_instance_valid(cs):
				center = cs.global_position
		var local := wall.to_local(center)
		var body_r := 16.0
		if target is Player:
			body_r = 16.0 * maxf(absf(target.scale.x), 0.3) / BASE_CHARACTER_SCALE
		elif target.get("radius") != null:
			body_r = float(target.get("radius"))
		if absf(local.x) > wall.length * 0.5 + body_r or absf(local.y) > wall.thickness * 0.5 + body_r + reach:
			continue
		var side := 1.0 if local.y >= 0.0 else -1.0
		_ability_hit(target, dmg, normal * side * DRUID_WALL_SPAWN_KNOCKBACK)
		if target is Player:
			target.apply_time_slow(DRUID_WALL_SPAWN_SLOW_MULT, DRUID_WALL_SPAWN_SLOW_TIME)
			target.vine_snare_timer = maxf(target.vine_snare_timer, DRUID_WALL_SPAWN_SLOW_TIME)
		elif target.has_method("apply_time_slow"):
			target.apply_time_slow(DRUID_WALL_SPAWN_SLOW_MULT, DRUID_WALL_SPAWN_SLOW_TIME)

func _update_vine_snare(delta: float) -> void:
	if vine_snare_timer > 0.0:
		vine_snare_timer = maxf(0.0, vine_snare_timer - delta)
	if _vine_snare == null:
		return
	var t := 0.0 if is_dead or current_health <= 0.0 else vine_snare_timer
	_vine_snare.call("set_snare", t)

# Lage der Wand für einen Zielpunkt: Die breite Seite zeigt immer zum Druiden,
# die Wand steht also quer zur Linie Druide → Zielpunkt. Dieselbe Rechnung
# nutzt die Zielvorschau, damit die Wand genau dort erscheint.
func _druid_wall_placement(point: Vector2, targeted: bool) -> Dictionary:
	var wall_len := DRUID_WALL_LENGTH * ability_radius_mult
	var thick := DRUID_WALL_THICKNESS
	var dir := point - global_position
	var dist := dir.length()
	var aim := dir / dist if dist > 4.0 else aim_direction.normalized()
	if aim.length_squared() < 0.1:
		aim = Vector2.LEFT if sprite.flip_h else Vector2.RIGHT
	var center := global_position + aim * maxf(dist, DRUID_WALL_MIN_DISTANCE)
	# Rankennetz: Liegen in der Nähe zwei verschiedene Flächen, spannt sich
	# die Wand vom Zielpunkt aus zwischen sie (wie ein Spinnennetz).
	var web := _druid_web_span(_clamp_to_map(center), wall_len, thick)
	if not web.is_empty():
		return web
	# Lokale x-Achse der Wand quer zur Zielrichtung.
	var rot := aim.angle() + PI * 0.5
	if not ArenaMode.active:
		# Seitenansicht: Eine eher senkrechte Wand rutscht entlang ihrer
		# Achse aus dem Boden heraus bzw. stellt sich auf nahen Boden.
		var axis := Vector2.RIGHT.rotated(rot)
		if axis.y < 0.0:
			axis = -axis
		if axis.y > 0.7:
			var snap := DRUID_WALL_TARGET_SNAP if targeted else DRUID_WALL_FLOOR_SNAP
			var space := get_world_2d().direct_space_state
			var query := PhysicsRayQueryParameters2D.create(
				center - axis * wall_len * 0.25, center + axis * (wall_len * 0.5 + snap), 1)
			query.exclude = [get_rid()]
			var hit := space.intersect_ray(query)
			if not hit.is_empty() and not (hit.get("collider") is DruidWall):
				center = (hit["position"] as Vector2) - axis * wall_len * 0.5
	center = _clamp_to_map(center)
	return {"pos": center, "rot": rot, "len": wall_len, "thick": thick, "web": false, "origin": 0.0}

# Sucht vom Punkt `center` aus in alle Richtungen feste Flächen und wählt
# zwei verschiedene (Gegenrichtung, andere Flächenneigung oder anderes Objekt),
# zwischen denen eine Rankenwand nahe am Punkt vorbeiläuft. Kurze Spannen
# nahe am Zielpunkt gewinnen. Leer, wenn es kein passendes Paar gibt.
func _druid_web_span(center: Vector2, wall_len: float, thick: float) -> Dictionary:
	var reach := wall_len * DRUID_WEB_REACH
	var space := get_world_2d().direct_space_state
	var mask := 1
	if ArenaMode.active:
		var base := _arena_ground_at(center)
		mask = ArenaMode.band_mask_range(base + ArenaMode.FOOT_CLEAR, base + DruidWall.ARENA_HEIGHT)
	# Zielpunkt in festem Gelände: kein Netz.
	var pq := PhysicsPointQueryParameters2D.new()
	pq.position = center
	pq.collision_mask = mask
	for hit in space.intersect_point(pq, 4):
		if not (hit.get("collider") is DruidWall):
			return {}
	var hits: Array = []
	for i in range(DRUID_WEB_RAYS):
		var ang := TAU * float(i) / float(DRUID_WEB_RAYS)
		var dir := Vector2.RIGHT.rotated(ang)
		var query := PhysicsRayQueryParameters2D.create(center, center + dir * reach, mask)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			continue
		var collider = hit.get("collider")
		if collider is DruidWall or collider is Player:
			continue
		hits.append({"ang": ang, "pos": hit["position"], "n": hit["normal"], "id": hit.get("collider_id", 0)})
	var best := {}
	var best_score := INF
	for i in range(hits.size()):
		for j in range(i + 1, hits.size()):
			var h1: Dictionary = hits[i]
			var h2: Dictionary = hits[j]
			if absf(angle_difference(float(h1["ang"]), float(h2["ang"]))) < DRUID_WEB_MIN_ANGLE:
				continue
			var n1: Vector2 = h1["n"]
			var n2: Vector2 = h2["n"]
			if h1["id"] == h2["id"] and n1.dot(n2) > 0.3:
				continue
			var a: Vector2 = h1["pos"]
			var b: Vector2 = h2["pos"]
			var span := a.distance_to(b)
			if span < DRUID_WEB_MIN_SPAN or span > wall_len * DRUID_WEB_MAX_SPAN:
				continue
			var off := Geometry2D.get_closest_point_to_segment(center, a, b).distance_to(center)
			if off > thick * 1.5:
				continue
			var score := span + off * 2.5
			if score < best_score:
				best_score = score
				best = {"a": a, "b": b}
	if best.is_empty():
		return {}
	var a: Vector2 = best["a"]
	var b: Vector2 = best["b"]
	var axis := (b - a).normalized()
	var mid := (a + b) * 0.5
	var info := {"pos": mid, "rot": axis.angle(), "len": a.distance_to(b), "thick": thick,
		"web": true, "origin": clampf((center - mid).dot(axis), -a.distance_to(b) * 0.5, a.distance_to(b) * 0.5)}
	# Schräge Anker: Ecken der Wand ragen in die Fläche. Etwas kürzen, bis sie passt.
	for k in range(4):
		if not _druid_wall_blocked(info):
			return info
		info["len"] = float(info["len"]) - 6.0
	return {} if _druid_wall_blocked(info) else info

# ============================================================
# Zielbare Fähigkeiten: Zielpunkt, Prüfung und Vorschau
# ============================================================

func has_targeted_ability() -> bool:
	return TARGETED_ABILITY_HEROES.has(Global.get_player_hero_id(player_index))

func has_targeted_ult() -> bool:
	return has_ult() and TARGETED_ULT_HEROES.has(Global.get_player_hero_id(player_index))

# Größte Entfernung des Zielpunkts zum Spieler. ult = Ziel der Ulti statt der Fähigkeit.
func ability_target_range(ult := false) -> float:
	if ult:
		match Global.get_player_hero_id(player_index):
			"ignis":
				return IGNIS_METEOR_RANGE * ability_range_mult
			"nova":
				return SINGULARITY_DISTANCE * ability_range_mult
			FLOCKE_ID:
				return FLOCKE_BLIZZARD_RANGE * ability_range_mult
		return 0.0
	match Global.get_player_hero_id(player_index):
		"spore":
			return SPORE_SHROOM_RANGE * ability_range_mult
		"druid":
			return DRUID_WALL_RANGE * ability_range_mult
		"ignis":
			return ROCKET_LEAP_SPEED * ROCKET_LEAP_DURATION * ability_range_mult
		FLOCKE_ID:
			return FLOCKE_LANCE_RANGE * ability_range_mult
	return 0.0

# Flugweite des gezielten Raketensprungs zu diesem Punkt.
func _rocket_leap_distance(point: Vector2) -> float:
	var max_range := ability_target_range()
	return clampf(global_position.distance_to(point), minf(ROCKET_LEAP_MIN_DISTANCE, max_range), max_range)

# Klemmt einen Punkt (Mauszeiger) auf Reichweite und Kartenbereich.
func _clamp_ability_point(raw: Vector2, ult := false) -> Vector2:
	var offset := raw - global_position
	var max_range := ability_target_range(ult)
	if offset.length() > max_range:
		offset = offset.normalized() * max_range
	return _clamp_to_map(global_position + offset)

# Beschreibt, was die Fähigkeit an diesem Punkt tun würde. "point" ist der
# geklemmte Zielpunkt (geht an use_ability bzw. den Host), "pos" die Stelle,
# an der die Wirkung erscheint, "valid" sagt, ob dort Platz ist. Die übrigen
# Felder zeichnet AbilityAimPreview.
func ability_target_info(raw: Vector2, ult := false) -> Dictionary:
	var cursor := _clamp_ability_point(raw, ult)
	var info := _target_info_at(cursor, ult)
	if bool(info["valid"]):
		return info
	# Ziel im Gelände: an die nächste erlaubte Stelle ausweichen.
	var moved := _nearest_valid_target(cursor, ult)
	if moved.is_empty():
		return info
	moved["cursor"] = cursor
	return moved

# Sucht in Ringen um den Punkt die nächste Stelle, an der die Fähigkeit Platz
# hat (innerhalb der Reichweite). Notfalls rückt sie Richtung Spieler zurück.
func _nearest_valid_target(cursor: Vector2, ult := false) -> Dictionary:
	var ring := ABILITY_TARGET_SEARCH_STEP
	while ring <= ABILITY_TARGET_SEARCH_RADIUS:
		var best: Dictionary = {}
		var best_dist := INF
		for i in range(ABILITY_TARGET_SEARCH_DIRS):
			var candidate := _clamp_ability_point(cursor + Vector2.RIGHT.rotated(TAU * float(i) / float(ABILITY_TARGET_SEARCH_DIRS)) * ring, ult)
			var d := candidate.distance_squared_to(cursor)
			if d >= best_dist:
				continue
			var info := _target_info_at(candidate, ult)
			if bool(info["valid"]):
				best = info
				best_dist = d
		if not best.is_empty():
			return best
		ring += ABILITY_TARGET_SEARCH_STEP
	var steps := maxi(1, int(ceil(global_position.distance_to(cursor) / ABILITY_TARGET_PULLBACK_STEP)))
	for i in range(1, steps + 1):
		var info := _target_info_at(cursor.lerp(global_position, float(i) / float(steps)), ult)
		if bool(info["valid"]):
			return info
	return {}

# Wirkung der Fähigkeit genau an diesem (bereits geklemmten) Punkt.
func _target_info_at(point: Vector2, ult := false) -> Dictionary:
	if ult:
		return _ult_target_info_at(point)
	match Global.get_player_hero_id(player_index):
		"spore":
			var landing := _shroom_landing(point)
			return {
				"kind": "circle", "point": point, "pos": landing, "points": [landing],
				"valid": not _ability_point_blocked(point),
				"radius": SPORE_SHROOM_CLOUD_RADIUS * ability_radius_mult,
			}
		"druid":
			var info := _druid_wall_placement(point, true)
			info["kind"] = "wall"
			info["point"] = point
			info["valid"] = not _druid_wall_blocked(info)
			return info
		"ignis":
			# Raketensprung: fliegt bis zum Zielpunkt (mindestens
			# ROCKET_LEAP_MIN_DISTANCE, höchstens volle Weite). Die Vorschau
			# zeigt die Flugbahn bis dorthin oder bis zum ersten Hindernis.
			var dir := point - global_position
			var leap_len := ability_target_range()
			if dir.length_squared() < 16.0:
				dir = aim_direction
			else:
				leap_len = _rocket_leap_distance(point)
			dir = dir.normalized()
			var end := global_position + dir * leap_len
			var query := PhysicsRayQueryParameters2D.create(global_position, end, 1)
			query.exclude = [get_rid()]
			var hit := get_world_2d().direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				end = hit["position"]
			return {
				"kind": "leap", "point": point, "pos": end, "valid": true,
				"radius": ROCKET_IMPACT_RADIUS * ability_radius_mult,
			}
		FLOCKE_ID:
			# Gletscherlanze: Strahl bis zum Zielpunkt oder zur ersten Wand,
			# dort entsteht die Eisnova.
			var from := _flocke_lance_origin()
			var dir := point - from
			if dir.length_squared() < 1.0:
				dir = aim_direction
			var end := flocke_lance_end(from, dir.normalized(), _flocke_lance_reach(from, point))
			return {
				"kind": "leap", "point": point, "pos": end, "valid": true,
				"radius": FLOCKE_LANCE_NOVA_RADIUS * ability_radius_mult,
			}
	return {"kind": "", "point": point, "pos": point, "valid": true}

# Ulti-Vorschau: Meteor-Einschläge bzw. Singularitätskerne.
func _ult_target_info_at(point: Vector2) -> Dictionary:
	match Global.get_player_hero_id(player_index):
		"ignis":
			var pts: Array = []
			var radius := IGNIS_METEOR_RADIUS * _ult_size()
			for m in _meteor_plan(point):
				pts.append(m["pos"])
				radius = float(m["radius"])
			return {
				"kind": "circle", "point": point, "pos": point, "points": pts,
				"valid": not _ability_point_blocked(point), "radius": radius,
			}
		"nova":
			var centers := _singularity_centers(point)
			var valid := true
			for c in centers:
				if _ability_point_blocked(c):
					valid = false
			return {
				"kind": "circle", "point": point, "pos": point, "points": centers, "valid": valid,
				"radius": 70.0 * _ult_size(),
				"outer": SINGULARITY_PULL_RADIUS * _ult_size(),
			}
	return {"kind": "", "point": point, "pos": point, "valid": true}

func _ult_default_distance() -> float:
	match Global.get_player_hero_id(player_index):
		"ignis":
			return IGNIS_METEOR_RANGE * 0.6 * ability_range_mult
		"nova":
			return SINGULARITY_DISTANCE * ability_range_mult
	return 0.0

# Zielpunkt der Ulti vom Spieler oder Client, vom Host noch einmal geprüft.
func _clamp_ult_point(raw: Vector2) -> Vector2:
	var info := ability_target_info(raw, true)
	if bool(info["valid"]):
		return info["point"]
	return _clamp_to_map(global_position + aim_direction.normalized() * _ult_default_distance())

# Steckt der Punkt in festem Gelände? Einweg-Stege und Wurzelwälle zählen nicht.
func _ability_point_blocked(pos: Vector2) -> bool:
	var query := PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collision_mask = 1
	# Arena: Gelände zählt erst über dem Boden an dieser Stelle. Auf dem
	# eigenen Plateau ist dessen Körper (Band 0 und höher) kein Hindernis.
	if ArenaMode.active:
		query.collision_mask = ArenaMode.point_band_mask(_arena_ground_at(pos) + ArenaMode.FOOT_CLEAR)
	query.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_point(query, 8):
		var collider = hit.get("collider")
		if collider is DruidWall:
			continue
		if collider is Node and (collider as Node).is_in_group("one_way_platform"):
			continue
		return true
	return false

# Überlappt der Wurzelwall festes Gelände? Geprüft wird die ganze Wand, etwas
# schmaler und kürzer, damit sie dicht an Böden und Wände passt.
func _druid_wall_blocked(info: Dictionary) -> bool:
	var rect := RectangleShape2D.new()
	rect.size = Vector2(maxf(4.0, float(info["len"]) - 12.0), maxf(4.0, float(info["thick"]) - 8.0))
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = rect
	query.transform = Transform2D(float(info["rot"]), info["pos"])
	query.collision_mask = 1
	if ArenaMode.active:
		var base := _arena_ground_at(info["pos"])
		query.collision_mask = ArenaMode.band_mask_range(base + ArenaMode.FOOT_CLEAR, base + DruidWall.ARENA_HEIGHT)
	query.exclude = [get_rid()]
	for hit in get_world_2d().direct_space_state.intersect_shape(query, 8):
		var collider = hit.get("collider")
		if collider is DruidWall:
			continue
		if collider is Node and (collider as Node).is_in_group("one_way_platform"):
			continue
		return true
	return false

# Zielpunkt für den Wurf: auf Reichweite geklemmt und, falls er in einer Wand
# liegt, an die nächste freie Stelle verschoben (wie in der Vorschau).
func _resolve_cast_point(raw: Vector2) -> Vector2:
	var info := ability_target_info(raw)
	if bool(info["valid"]):
		return info["point"]
	return global_position

# Wunschziel für Blink und Schattensprung (vor der Geländeprüfung).
func _teleport_cast_point(base_distance: float) -> Vector2:
	if _cast_has_target:
		return _cast_target
	return _clamp_to_map(global_position + aim_direction.normalized() * base_distance * ability_range_mult)

# Eingabe des Mausspielers, einmal pro Tick (offline/Host in der Physik, auf
# dem Client aus main.gd). Liefert den Zielpunkt, sobald gezaubert werden
# soll, sonst null.
# Modus "hold": Taste halten zeigt die Vorschau, Loslassen zaubert, Esc oder
# Rechtsklick (falls die Fähigkeit nicht selbst auf Rechtsklick liegt) bricht
# ab. Modus "instant": Tastendruck zaubert sofort am Mauszeiger.
func tick_ability_aim(can_act: bool) -> Variant:
	var action := "p1_ability"
	var can_cast := can_act and ability_timer <= 0.0 and current_health > 0.0
	var mouse := arena_cursor_point(get_global_mouse_position())
	if GameSettings.ability_cast_mode == "instant":
		cancel_ability_aim()
		if can_cast and Input.is_action_just_pressed(action):
			return mouse
		return null
	if not ability_aiming:
		if not (can_cast and Input.is_action_just_pressed(action)):
			return null
		ability_aiming = true
	if not can_cast or _ability_aim_cancel_pressed(action):
		cancel_ability_aim()
		return null
	var info := ability_target_info(mouse)
	if not Input.is_action_pressed(action):
		cancel_ability_aim()
		# Liegt der Zeiger im Gelände, ist "point" schon die nächste freie Stelle.
		return info["point"]
	if _ability_aim_preview == null:
		_ability_aim_preview = AbilityAimPreview.new()
		_ability_aim_preview.player = self
		add_child(_ability_aim_preview)
	_ability_aim_preview.show_info(global_position, ability_target_range(), info)
	return null

func cancel_ability_aim() -> void:
	ability_aiming = false
	if _ability_aim_preview != null:
		_ability_aim_preview.hide_preview()

# Wie tick_ability_aim, nur für die gezielte Ulti (Ignis, Nova) auf E.
func tick_ult_aim(can_act: bool) -> Variant:
	var action := "p1_ult"
	var can_cast := can_act and ult_timer <= 0.0 and current_health > 0.0
	var mouse := arena_cursor_point(get_global_mouse_position())
	if GameSettings.ability_cast_mode == "instant":
		cancel_ult_aim()
		if can_cast and Input.is_action_just_pressed(action):
			return mouse
		return null
	if not ult_aiming:
		if not (can_cast and Input.is_action_just_pressed(action)):
			return null
		ult_aiming = true
	if not can_cast or _ability_aim_cancel_pressed(action):
		cancel_ult_aim()
		return null
	var info := ability_target_info(mouse, true)
	if not Input.is_action_pressed(action):
		cancel_ult_aim()
		return info["point"]
	if _ult_aim_preview == null:
		_ult_aim_preview = AbilityAimPreview.new()
		_ult_aim_preview.player = self
		_ult_aim_preview.for_ult = true
		add_child(_ult_aim_preview)
	_ult_aim_preview.show_info(global_position, ability_target_range(true), info)
	return null

func cancel_ult_aim() -> void:
	ult_aiming = false
	if _ult_aim_preview != null:
		_ult_aim_preview.hide_preview()

# Rechtsklick bricht nur ab, wenn die Fähigkeit nicht selbst darauf liegt
# (Standardbelegung). Esc fängt main.gd ab und ruft cancel_ability_aim().
func _ability_aim_cancel_pressed(action: String) -> bool:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		return false
	for event in InputMap.action_get_events(action):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
			return false
	return true

# Evolution "Elementarwand": Gegner, die die Wand berühren, bekommen die
# Elementeffekte der eigenen Waffe ab (Gift, Feuer, Frost, Blitz). Ohne
# Elementeffekt vergiften die Dornen der Wand.
func apply_druid_wall_elements(target: Player, wall_pos: Vector2) -> void:
	if target == null or not is_instance_valid(target):
		return
	var any := false
	var strength := ability_damage_mult
	if poison_stacks > 0 or poison_impact_cloud or poison_trail:
		target.apply_poison(maxi(poison_stacks, DRUID_ELEMENT_POISON_STACKS), poison_damage_per_tick * strength, self)
		any = true
	if fire_shot or fire_impact_zone or fire_trail:
		target.apply_burn(DRUID_ELEMENT_BURN_STACKS, burn_damage_per_tick * strength, self)
		any = true
	if freeze_duration > 0.0 or frost_nova or frost_trail:
		target.apply_freeze(maxf(freeze_duration, DRUID_ELEMENT_FREEZE) * ability_duration_mult, self)
		any = true
	if lightning_shot or chain_lightning or lightning_zone:
		target.apply_stun(DRUID_ELEMENT_STUN * ability_duration_mult, self)
		_spawn_lightning_arc(wall_pos, target.global_position)
		any = true
	if not any:
		target.apply_poison(DRUID_ELEMENT_POISON_STACKS, poison_damage_per_tick * strength, null, self)
	# Sichtbare Rückmeldung: Elementfarbener Stich an der Berührstelle.
	var hit_pos := target.global_position + target.arena_lift()
	var ec := _druid_element_color()
	_fx("ring", NetFx.with_sound(NetFx.ring_args(hit_pos, Color(ec.r, ec.g, ec.b, 0.85),
		0.4, 1.6, 0.1, 0.22, 3), "poison", 0.2, -12.0))

## Elemente der Elementarwand für die Optik, gleiche Reihenfolge wie
## apply_druid_wall_elements. Ohne Waffenelement: Dornengift.
func _druid_element_kinds() -> PackedStringArray:
	var out := PackedStringArray()
	if poison_stacks > 0 or poison_impact_cloud or poison_trail:
		out.append("poison")
	if fire_shot or fire_impact_zone or fire_trail:
		out.append("fire")
	if freeze_duration > 0.0 or frost_nova or frost_trail:
		out.append("frost")
	if lightning_shot or chain_lightning or lightning_zone:
		out.append("shock")
	if out.is_empty():
		out.append("poison")
	return out

func _druid_element_color() -> Color:
	if fire_shot or fire_impact_zone or fire_trail:
		return Color(1.0, 0.5, 0.15, 1.0)
	if lightning_shot or chain_lightning or lightning_zone:
		return Color(1.0, 0.92, 0.3, 1.0)
	if freeze_duration > 0.0 or frost_nova or frost_trail:
		return Color(0.5, 0.85, 1.0, 1.0)
	return Color(0.55, 1.0, 0.3, 1.0)

# Treffer der Heldenfähigkeit: zählt zusätzlich als "ability_damage", damit die
# Statistik den Anteil der Fähigkeit am eigenen Schaden zeigen kann.
func _ability_hit(target, amount: float, knockback: Vector2) -> void:
	dealing_ability_damage = true
	target.take_damage(amount, knockback, self)
	dealing_ability_damage = false

# Folgeschaden mit src als Quelle (Kill-Credit, Statistik), der aber nicht als
# Angriffstreffer zählt (siehe dealing_side_damage).
static func deal_side_damage(target, amount: float, knockback: Vector2, src, is_reflected: bool = false) -> void:
	if not is_instance_valid(src):
		src = null
	var tag: bool = src is Player
	var before := false
	if tag:
		before = src.dealing_side_damage
		src.dealing_side_damage = true
	target.take_damage(amount, knockback, src, is_reflected)
	if tag and is_instance_valid(src):
		src.dealing_side_damage = before

func _has_ability_evolution(evolution_id: String) -> bool:
	return ability_evolutions.has(evolution_id)

# Die Singularität kollabiert am Ende und schleudert alle weg.
func _nova_implosion(pos: Vector2) -> void:
	var radius := SINGULARITY_IMPLOSION_RADIUS * _ult_size()
	_fx("ring", NetFx.with_sound(NetFx.ring_args(pos, Color(0.85, 0.65, 1.0, 0.9),
		1.0, radius / 8.0, 0.25, 0.3), "explosion", 0.25, 0.0))
	Seesaw.blast_all(get_tree(), pos, radius, 1.2)
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, SINGULARITY_IMPLOSION_DAMAGE * _ult_power(), dir.normalized() * SINGULARITY_IMPLOSION_KNOCKBACK)

# --- Bastion-Evolution "Pulsfeld": Schadenspuls am Ort der Festung ---
func _bastion_pulse(pos: Vector2) -> void:
	var radius := BASTION_PULSE_RADIUS * _ult_size()
	_fx("ring", NetFx.ring_args(pos, Color(0.3, 0.95, 0.7, 0.55),
		1.0, radius / 8.0, 0.3, 0.35))
	Seesaw.blast_all(get_tree(), pos, radius, 0.8)
	for p in _opponents_within(pos, radius):
		var dir: Vector2 = p.global_position - pos
		if dir.length_squared() < 1.0:
			dir = Vector2.UP
		_ability_hit(p, BASTION_PULSE_DAMAGE * _ult_power(), dir.normalized() * BASTION_PULSE_KNOCKBACK)

# Begrenzt eine Weltposition auf den spielbaren Kartenbereich.
func _clamp_to_map(pos: Vector2) -> Vector2:
	var map_w := float(LevelGenerator.map_w) * LevelGenerator.TILE_SIZE
	var map_h := float(LevelGenerator.map_h) * LevelGenerator.TILE_SIZE
	return Vector2(clampf(pos.x, 60.0, map_w - 60.0), clampf(pos.y, 60.0, map_h - 60.0))

# Teleportziele dürfen nicht in festem Gelände liegen (Hausdach, Pyramide,
# Wände, Kisten). Vom Ziel aus geht es in kleinen Schritten zurück Richtung
# Start, bis die Spielerform frei ist. Einwegstege zählen nicht als Hindernis.
const TELEPORT_PROBE_STEP: float = 6.0
const TELEPORT_PROBE_INSET: float = 2.0

func _free_teleport_target(start: Vector2, target: Vector2) -> Vector2:
	if collision_shape == null or not (collision_shape.shape is RectangleShape2D):
		return target
	var probe := RectangleShape2D.new()
	var body_size: Vector2 = (collision_shape.shape as RectangleShape2D).size
	probe.size = Vector2(maxf(2.0, body_size.x - TELEPORT_PROBE_INSET * 2.0), maxf(2.0, body_size.y - TELEPORT_PROBE_INSET * 2.0))
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.collision_mask = 1
	query.exclude = [get_rid()]
	var shape_xf := collision_shape.global_transform
	var offset := shape_xf.origin - global_position
	var space := get_world_2d().direct_space_state
	var steps := maxi(1, int(ceil(start.distance_to(target) / TELEPORT_PROBE_STEP)))
	for i in range(steps + 1):
		var p := target.lerp(start, float(i) / float(steps))
		shape_xf.origin = p + offset
		query.transform = shape_xf
		if not _teleport_probe_blocked(space.intersect_shape(query, 8)):
			return p
	return start

func _teleport_probe_blocked(hits: Array) -> bool:
	for hit in hits:
		var collider = hit.get("collider")
		if collider is Node and (collider as Node).is_in_group("one_way_platform"):
			continue
		return true
	return false

func _flash_effect() -> void:
	var tw = create_tween()
	tw.tween_property(sprite, "modulate", Color(3.0, 3.0, 1.0), 0.08)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.12)

# Grund-Wartezeit, bis der Schild nach Schaden wieder lädt (ohne Karten).
static func base_shield_regen_delay(hero_id: String) -> float:
	return SHIELD_REGEN_DELAY_BASTION if hero_id == "bastion" else SHIELD_REGEN_DELAY

func take_damage(amount: float, knockback: Vector2 = Vector2.ZERO, source = null, is_reflected: bool = false) -> void:
	# Ursache sofort abholen, damit sie nicht an einem späteren Treffer hängt.
	var cause := pending_damage_cause
	pending_damage_cause = ""
	var hit_element := pending_hit_element & HIT_FX_ELEMENT_MASK
	pending_hit_element = 0
	# In Team-Modi gibt es kein Freundschaftsfeuer. Das gilt auch für
	# Flächenfähigkeiten und Explosionen, deren Quelle ein Spieler ist.
	if is_instance_valid(source) and source is Player and source != self and source.team_id == team_id:
		return
	# Lobby-Handicap: Schaden, den ein Spieler anderen zufügt, wird skaliert.
	if is_instance_valid(source) and source is Player and source != self:
		amount *= Global.get_damage_handicap_mult(source.player_index)
	# Selbstschaden durch eigene Waffen, Explosionen oder TNT wird halbiert.
	if is_instance_valid(source) and source is Player and source == self:
		amount *= FRIENDLY_FIRE_DAMAGE_MULT
		# Gummipuffer-Karte: eigener Schaden zusätzlich verringert.
		amount *= 1.0 - clampf(self_damage_reduction, 0.0, MAX_SELF_DAMAGE_REDUCTION)
	# Zeitstopp: Treffer des Zeitschlägers stauen sich bis zum Ende.
	if time_frozen_timer > 0.0 and is_instance_valid(source) and source == time_frozen_by:
		var stop_mult := ZEIT_STOP_DAMAGE_MULT
		if source._has_ability_evolution("zeit_stop_amp"):
			stop_mult *= ZEITEVO_STOP_AMP
		_time_frozen_damage += amount * stop_mult
		_time_frozen_knockback += knockback
		_fx("ring", NetFx.ring_args(global_position, Color(1.0, 0.82, 0.38, 0.7), 0.3, 2.0, 0.15, 0.2))
		return
	# Dash, Sprung und kurze FÃƒÂ¤higkeits-Unverwundbarkeit negieren Schaden komplett.
	if is_invulnerable:
		_fx("sound", {"snd": ["bounce", 0.2, 2.0]})
		damage_received.emit(amount, source, "immune")
		return

	# Lobby-Option "Barriere automatisch": Ist die Barriere bereit, zündet ein
	# Treffer sie selbst und wird gleich von ihr abgefangen. Gift- und
	# Brandticks und eigener Schaden lösen sie nicht aus.
	if not is_blocking and amount > 0.0 and not _in_dot_tick and source != self \
			and Global.get_barrier_auto(player_index):
		start_block()
	# Universeller Block verhindert Schaden vollstÃƒÂ¤ndig; Projektile werden in
	# der Physik-Schleife reflektiert.
	if is_blocking:
		Global.add_match_stat(player_index, "damage_blocked", amount)
		Global.add_match_stat(player_index, "blocked_hits", 1.0)
		Global.shake_camera_for(player_index, 0.16)
		var hit_from := global_position - knockback
		if is_instance_valid(source) and source is Node2D and source != self:
			hit_from = (source as Node2D).global_position
		_barrier_absorb_hit(hit_from, source, amount)
		damage_received.emit(amount, source, "block")
		return
	
	shield_regen_timer = shield_regen_delay
	hp_regen_timer = HP_REGEN_DELAY
	if amount > 0.0:
		_reveal_from_stealth(false)
	# Die Schadensquelle kann inzwischen freigegeben sein (z. B. ein bereits
	# zerstörter Schütze oder eine alte Flächeneffekt-Zone). Deshalb erst
	# validieren und dann als Kill-Credit übernehmen.
	if is_instance_valid(source) and source != self and source is Player:
		last_damage_source = source
		last_damage_timer = 8.0
		# Rückstoß-Karten des Angreifers verstärken alle von ihm verursachten
		# Treffer, nicht nur direkte Projektile.
		knockback *= maxf(0.1, source.knockback_mult)

	# Element-System: Supraleiter, Zersplittern und Eissplitter-Karte.
	amount *= ElementReactions.damage_taken_mult(self, source if is_instance_valid(source) else null)

	# Rüstung reduziert den eingehenden Schaden vor Schild und Leben. Der Wert
	# wird additiv aus allen Tank-Karten gebildet und in apply_stats gedeckelt.
	var mitigated_amount := amount * (1.0 - clampf(armor_percent, 0.0, MAX_ARMOR_PERCENT))
	# Bastion-Evolution "Schutzkuppel": weniger Schaden, solange das Heilfeld läuft.
	if _has_ability_evolution("bastion_bulwark") and _inside_own_dome():
		mitigated_amount *= 1.0 - BASTION_BULWARK_REDUCTION
	# Klinge-Evolution "Blutung": markierte Gegner nehmen von Klinge mehr Schaden.
	if mark_timer > 0.0 and is_instance_valid(mark_source) and source == mark_source:
		mitigated_amount *= 1.0 + KLINGEEVO_MARK_BONUS
	var effective_damage := minf(mitigated_amount, current_shield + maxf(current_health, 0.0))
	var raw_damage := mitigated_amount
	var hp_before := maxf(current_health, 0.0)
	var shield_before := current_shield
	var damage_source_index := 0
	if is_instance_valid(source) and source is Player and source != self:
		damage_source_index = source.player_index
	
	# Shield absorption
	if current_shield > 0.0:
		if current_shield >= mitigated_amount:
			current_shield -= mitigated_amount
			mitigated_amount = 0.0
		else:
			mitigated_amount -= current_shield
			current_shield = 0.0
	
	current_health -= mitigated_amount
	apply_knockback(knockback)

	# Vampire: jeder dritte Angriffstreffer lässt eine Blutkugel fallen.
	if effective_damage > 0.0 and damage_source_index > 0 and not is_reflected \
			and not source.dealing_ability_damage and not source.dealing_side_damage \
			and Global.is_vampire_hero(Global.get_player_hero_id(damage_source_index)):
		source.register_vampire_hit(self)

	if effective_damage > 0.0:
		last_hit_cause = _resolve_damage_cause(cause, source, is_reflected)
		_log_hit(damage_source_index, last_hit_cause, effective_damage, raw_damage, hp_before, shield_before)
		_record_damage_detail(source, last_hit_cause, effective_damage)
		damage_received.emit(effective_damage, source, "hit")
		if Global.get_player_hero_id(player_index) == "zeitschlaeger":
			_zeit_damage_log.append([_zeit_clock, effective_damage])
		Global.add_match_stat(player_index, "damage_taken", effective_damage)
		if damage_source_index > 0:
			Global.add_match_stat(damage_source_index, "damage_dealt", effective_damage)
			if source.dealing_ability_damage:
				Global.add_match_stat(damage_source_index, "ability_damage", effective_damage)
		Global.shake_camera_for(player_index, clampf(effective_damage * 0.008, 0.06, 0.45))

	# Schadensreflexion geht an gegnerische Spieler und Horden-Gegner zurück
	# (Biss oder Geschoss). Reflektierter Schaden darf nicht erneut reflektiert
	# werden, sonst entsteht eine Schleife.
	var reflect_share := get_current_reflect_percent()
	if not is_reflected and effective_damage > 0.0 and reflect_share > 0.0 \
			and is_instance_valid(source) and (source is Player or source is HordeEnemy) \
			and source != self and not source.is_dead and source.current_health > 0.0 \
			and not source.is_replica:
		var reflected_damage := effective_damage * reflect_share
		var attacker: Node = source
		var attacker_pool_before: float = attacker.current_health + attacker.current_shield
		Player.deal_side_damage(attacker, reflected_damage, Vector2.ZERO, self, true)
		# Dornenthron: Die Reflexion trifft auch alle anderen Gegner im Umkreis.
		if reflect_aoe and not is_replica:
			for other in _opponents_within(global_position, REFLECT_AOE_RADIUS):
				if other != attacker:
					Player.deal_side_damage(other, reflected_damage * REFLECT_AOE_SHARE, Vector2.ZERO, self, true)
			_fx("ring", NetFx.ring_args(global_position, Color(0.8, 0.2, 0.3, 0.6), 0.5, REFLECT_AOE_RADIUS / 8.0, 0.2, 0.25))
		# Blutspiegel & Co.: Der Tank heilt sich um einen Anteil dessen, was
		# beim Angreifer nach Rüstung/Block tatsächlich angekommen ist.
		if reflect_heal_percent > 0.0 and current_health > 0.0 and is_instance_valid(attacker):
			var landed: float = attacker_pool_before - (maxf(attacker.current_health, 0.0) + attacker.current_shield)
			if landed > 0.0:
				heal(landed * reflect_heal_percent)
	
	var hit_strength := clampf(effective_damage / 18.0, 0.35, 1.0)
	_flash_hit(knockback, hit_strength, clampf(effective_damage * 0.008, 0.06, 0.45) if effective_damage > 0.0 else 0.0,
			_hit_fx_flags(hit_element, cause, shield_before, effective_damage))
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	
	if current_health > 0.0:
		_try_stone_form()
	if current_health <= 0.0:
		if _try_second_wind():
			return
		if _try_powerup_revive():
			return
		if _try_martyr_detonate():
			return
		_die()

# Schaden mit Ursache für den Killfeed (Lava, Laser, Schuss ...). Ziele ohne
# Ursachen-Feld (Horden-Gegner, Piñata) bekommen den Schaden ganz normal.
static func damage_with_cause(target, amount: float, knockback: Vector2, cause: String, src = null, is_reflected: bool = false) -> void:
	if not is_instance_valid(target):
		return
	if not is_instance_valid(src):
		src = null
	var has_field: bool = "pending_damage_cause" in target
	if has_field:
		target.pending_damage_cause = cause
	target.take_damage(amount, knockback, src, is_reflected)
	if has_field and is_instance_valid(target):
		target.pending_damage_cause = ""

func _log_hit(src: int, cause: String, dmg: float, raw: float, hp: float, sh: float) -> void:
	var now := Time.get_ticks_msec()
	hit_log.append({"ms": now, "src": src, "cause": cause, "dmg": dmg, "raw": raw, "hp": hp, "sh": sh})
	while hit_log.size() > HIT_LOG_MAX or (not hit_log.is_empty() and now - int(hit_log[0]["ms"]) > HIT_LOG_WINDOW_MS):
		hit_log.pop_front()

# Folgeschaden (deal_side_damage) mit Ursache, z. B. Mine oder Martyrium.
static func deal_side_damage_with_cause(target, amount: float, knockback: Vector2, src, cause: String) -> void:
	if not is_instance_valid(target):
		return
	var has_field: bool = "pending_damage_cause" in target
	if has_field:
		target.pending_damage_cause = cause
	deal_side_damage(target, amount, knockback, src)
	if has_field and is_instance_valid(target):
		target.pending_damage_cause = ""

# Schadens-Statistik (Kuchen "Schaden nach Quelle", Liste "Schaden erhalten von").
# Gift-/Brandticks kommen ohne Quelle an und gehen an den, der sie gesetzt hat.
func _record_damage_detail(source, resolved_cause: String, amount: float) -> void:
	if is_replica:
		return
	var dealer: Player = source if is_instance_valid(source) and source is Player else null
	var dealer_slot := dealer.player_index if dealer != null else 0
	var cause := resolved_cause
	if dealer == null and _in_dot_tick:
		dealer_slot = _poison_credit_slot if resolved_cause == "poison" else (_burn_credit_slot if resolved_cause == "burn" else 0)
	elif dealer != null and dealer != self:
		cause = Player.specific_cause(dealer, resolved_cause)
	Global.record_damage_detail(dealer_slot, player_index, cause, amount)

## Allgemeine Ursachen genauer benennen: Fähigkeit/Ulti als "hero:<id>:ability|ult"
## (was zuletzt gezündet wurde), Dash als "hero:<id>:dash", Angriff als Schuss
## oder Nahkampf. Genutzt von Killfeed und Schadens-Statistik.
static func specific_cause(dealer: Player, cause: String) -> String:
	if not is_instance_valid(dealer):
		return cause
	match cause:
		"ability":
			# Fähigkeit und Ulti melden beide "ability". Was zuletzt gezündet
			# wurde, hat den Schaden sehr wahrscheinlich gemacht.
			var since_ability := dealer.ability_max_cooldown - dealer.ability_timer if dealer.ability_timer > 0.0 else INF
			var since_ult := dealer.ult_max_cooldown - dealer.ult_timer if dealer.has_ult() and dealer.ult_timer > 0.0 else INF
			var hero_id := Global.get_player_hero_id(dealer.player_index)
			if since_ult < since_ability:
				return "hero:%s:ult" % hero_id
			return "hero:%s:ability" % hero_id
		"dash":
			return "hero:%s:dash" % Global.get_player_hero_id(dealer.player_index)
		"attack", "":
			return "melee" if dealer.is_melee else "shot"
	return cause

# Ursache eines Treffers. Ausdrücklich gesetzte Ursachen gewinnen, sonst wird
# sie aus der Quelle abgeleitet. Die Texte dazu stehen in HUD.KILL_CAUSES.
func _resolve_damage_cause(cause: String, source, is_reflected: bool) -> String:
	if is_reflected:
		return "reflect"
	# Karteneffekte (Turm, Drohne, Mine, Martyrium) zählen als Karte, auch
	# wenn der Schaden über eine Fähigkeit oder als Folgeschaden kommt.
	if cause.begins_with("card:"):
		return cause
	if is_instance_valid(source) and source is Player:
		if source == self:
			return "self" if cause == "" or cause == "shot" or cause == "explosion" else cause
		if source.dealing_ability_damage:
			return "ability"
		if cause != "":
			return cause
		if source.dealing_side_damage:
			return "effect"
		return "attack"
	if cause != "":
		return cause
	if is_instance_valid(source):
		if source is HordeEnemy:
			return "horde:" + str(source.kind)
		if source is SpaceMonster:
			return "jellyfish"
		return "object"
	return ""

# Reflexionsanteil inklusive Rache-Bonus bei niedrigem Leben, gedeckelt.
func get_current_reflect_percent() -> float:
	# Rache-Powerup: voller Dornenschaden, unabhängig von Karten.
	if powerup_revenge_timer > 0.0:
		return POWERUP_REVENGE_REFLECT
	var share := damage_reflect_percent
	# Druide-Evolution "Dornenfell": in Keilergestalt wirft er Schaden zurück.
	if boar_timer > 0.0 and _has_ability_evolution("druid_thornhide"):
		share += DRUIDEVO_THORN_REFLECT
	if reflect_low_hp_bonus > 0.0 and max_health > 0.0 \
			and current_health > 0.0 and current_health / max_health <= REFLECT_LOW_HP_THRESHOLD:
		share += reflect_low_hp_bonus
	return clampf(share, 0.0, MAX_DAMAGE_REFLECT_PERCENT)

# Treffer-Partikel: Element (Kugel oder DoT-Ursache), Schild und DoT als
# Bits für _flash_hit (siehe HIT_FX_*).
func _hit_fx_flags(element: int, cause: String, shield_before: float, effective_damage: float) -> int:
	if effective_damage <= 0.0:
		return HIT_FX_QUIET
	var flags := element
	if _in_dot_tick:
		flags |= HIT_FX_DOT
		if element == 0:
			if cause == "burn":
				flags |= HIT_FX_FIRE
			elif cause == "poison":
				flags |= HIT_FX_POISON
	if shield_before > 0.0:
		flags |= HIT_FX_SHIELD
	return flags

# Funkenkegel in Rückstoß-Richtung (bzw. Schild-Splitter), bei großen
# Treffern ein weißer Würfel-Blitz, dazu Element-Partikel. Läuft auf Host und
# Clients gleich (über _flash_hit), nie übers Netz.
func _spawn_hit_particles(knockback: Vector2, strength: float, fx: int) -> void:
	if fx & HIT_FX_QUIET or get_parent() == null:
		return
	var dir := knockback.normalized() if knockback.length_squared() > 1.0 else Vector2.ZERO
	var center := global_position + Vector2(0.0, -4.0)
	if ArenaMode.active:
		center = global_position + ArenaMode.height_offset(maxf(arena_z, 0.0) + ArenaMode.MUZZLE_H * 0.8)
	var s := clampf(strength, 0.35, 1.0)
	var opts := {"scale": 0.7 + 0.6 * s, "count_mult": 0.5 + 0.7 * s, "arena": ArenaMode.active}
	var parent := get_parent()
	if not (fx & HIT_FX_DOT):
		# Austrittsseite: Die Funken fliegen hinten aus dem Eber heraus.
		var out_pos := center + dir * 6.0
		FxParticles.burst(parent, "hit_shield" if fx & HIT_FX_SHIELD else "hit_sparks", out_pos, dir, opts)
		if s >= HIT_FX_BIG_STRENGTH:
			FxParticles.burst(parent, "hit_flash_cube", out_pos, dir, {"scale": 0.8 + 0.4 * s})
	var element := fx & HIT_FX_ELEMENT_MASK
	if element > 0 and element < HIT_FX_ELEMENT_KINDS.size():
		var el_opts := opts
		if fx & HIT_FX_DOT:
			el_opts = {"scale": 0.8, "count_mult": 0.45, "arena": ArenaMode.active}
		FxParticles.burst(parent, HIT_FX_ELEMENT_KINDS[element], center, dir, el_opts)

# shake > 0: Clients wackeln mit der Kamera wie der Host.
# fx: Treffer-Partikel (HIT_FX_*), geht online als 4. pfx-Argument mit.
func _flash_hit(knockback: Vector2 = Vector2.ZERO, strength: float = 1.0, shake: float = 0.0, fx: int = 0) -> void:
	var net_args: Array = [knockback, strength] if fx == 0 else [knockback, strength, 0.0, fx]
	_net_player_fx("_flash_hit", net_args, {"shake": shake, "ss": player_index})
	_spawn_hit_particles(knockback, strength, fx)
	if not is_instance_valid(sprite):
		return
	# Prozedurale Trefferanimation: Stauchen, Zittern, geschlossene Augen und
	# kleine Blutspritzer.
	sprite.play_hit(knockback, strength)
	if _hit_flash_tween != null and _hit_flash_tween.is_valid():
		_hit_flash_tween.kill()
	_hit_flash_tween = create_tween()
	_hit_flash_tween.tween_property(sprite, "modulate", Color(2.2, 0.42, 0.42), 0.05)
	_hit_flash_tween.tween_property(sprite, "modulate", Color.WHITE, 0.16)

func heal(amount: float) -> void:
	# Spore-Evolution "Verwesung" blockiert jede Heilung.
	if heal_block_timer > 0.0:
		return
	# Tot oder am Boden (Martyrium lädt, Unsterblichkeit): keine Heilung.
	# Sonst hat der Eber beim Explodieren wieder HP > 0, zählt in main.gd
	# als lebend und die Runde endet nie (Heilzone + Martyrium, 2026-12-17).
	if is_dead or (current_health <= 0.0 and (martyr_timer > 0.0 or revive_timer > 0.0)):
		return
	var before := current_health
	current_health = minf(current_health + amount, max_health)
	var healed := current_health - before
	if healed > 0.0:
		Global.add_match_stat(player_index, "healing_done", healed)
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	# Dauerheilung (Symbiose, Heilfeld) ruft heal() sehr oft auf; online wird
	# der Blitz deshalb höchstens alle HEAL_FLASH_NET_GAP Sekunden geschickt.
	var now := Time.get_ticks_msec()
	if now - _last_heal_flash_net_ms >= int(HEAL_FLASH_NET_GAP * 1000.0):
		_last_heal_flash_net_ms = now
		_net_player_fx("_heal_flash")
	_heal_flash()

func _heal_flash() -> void:
	if not is_instance_valid(sprite):
		return
	var tw = create_tween()
	tw.tween_property(sprite, "modulate", Color.GREEN, 0.08)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.12)

func apply_powerup(kind: String) -> void:
	if current_health <= 0.0:
		return
	match kind:
		# Powerup-Karten verlängern die Dauer bzw. erhöhen die Heilung.
		"heal":
			heal(35.0 * powerup_strength_mult)
			_flash_powerup(Color(0.45, 1.0, 0.55, 1.0))
		"invulnerability":
			powerup_invuln_timer = maxf(powerup_invuln_timer, 3.0 * powerup_strength_mult)
			is_invulnerable = true
			_flash_powerup(Color(0.45, 0.78, 1.0, 1.0))
		"damage":
			powerup_damage_timer = maxf(powerup_damage_timer, 6.0 * powerup_strength_mult)
			powerup_damage_mult = maxf(powerup_damage_mult, 1.65)
			_flash_powerup(Color(1.0, 0.45, 0.25, 1.0))
		"rapid_fire":
			powerup_rapid_fire_timer = maxf(powerup_rapid_fire_timer, 5.0 * powerup_strength_mult)
			is_reloading = false
			reload_timer = 0.0
			current_ammo = maxi(current_ammo, 1)
			emit_signal("ammo_changed", current_ammo, max_ammo)
			_flash_powerup(Color(1.0, 0.86, 0.3, 1.0))
		"auto_attack":
			powerup_auto_attack_timer = maxf(powerup_auto_attack_timer, POWERUP_AUTO_ATTACK_DURATION * powerup_strength_mult)
			# Eine laufende Abklingzeit wird sofort mit verkürzt.
			melee_cooldown_timer = minf(melee_cooldown_timer, melee_cooldown * POWERUP_AUTO_ATTACK_COOLDOWN_MULT)
			_flash_powerup(Color(0.85, 0.45, 1.0, 1.0))
		"multishot":
			powerup_multishot_timer = maxf(powerup_multishot_timer, POWERUP_MULTISHOT_DURATION * powerup_strength_mult)
			_flash_powerup(POWERUP_GLOW_COLORS["multishot"])
		"undying":
			powerup_undying_timer = maxf(powerup_undying_timer, POWERUP_UNDYING_WINDOW * powerup_strength_mult)
			_flash_powerup(POWERUP_GLOW_COLORS["undying"])
		"revenge":
			powerup_revenge_timer = maxf(powerup_revenge_timer, POWERUP_REVENGE_DURATION * powerup_strength_mult)
			_flash_powerup(POWERUP_GLOW_COLORS["revenge"])
		"invisible":
			powerup_invisible_timer = maxf(powerup_invisible_timer, POWERUP_INVISIBLE_DURATION * powerup_strength_mult)
		"turbo":
			powerup_turbo_timer = maxf(powerup_turbo_timer, POWERUP_TURBO_DURATION * powerup_strength_mult)
			_flash_powerup(POWERUP_GLOW_COLORS["turbo"])

# Zweites Herz: einmal pro Runde mit 1 HP überleben. Nur Host bzw. offline.
func _try_second_wind() -> bool:
	if not second_wind or _second_wind_used or is_replica or is_dead:
		return false
	_second_wind_used = true
	current_health = 1.0
	ability_invuln_timer = maxf(ability_invuln_timer, SECOND_WIND_INVULN)
	is_invulnerable = true
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(1.0, 0.3, 0.45, 0.9), 0.4, 6.0, 0.3, 0.35), "shield", 0.1, 0.0))
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	return true

# Ewige Bastion: unter 30 % Leben einmal pro Runde Steinform.
func _try_stone_form() -> void:
	if not stone_form or _stone_form_used or is_replica or is_dead:
		return
	if current_health >= max_health * STONE_FORM_THRESHOLD:
		return
	_stone_form_used = true
	ability_invuln_timer = maxf(ability_invuln_timer, STONE_FORM_DURATION)
	is_invulnerable = true
	stun_timer = maxf(stun_timer, STONE_FORM_DURATION)
	velocity = Vector2.ZERO
	_fx("ring", NetFx.with_sound(NetFx.ring_args(global_position, Color(0.7, 0.7, 0.72, 0.9), 0.6, 5.0, 0.4, 0.4), "shield", 0.1, -2.0))

# Unsterblichkeit: statt zu sterben kurz am Boden liegen. Nur der Host (bzw.
# offline) entscheidet; der Zustand kommt per Snapshot ("revive") zu Clients.
func _try_powerup_revive() -> bool:
	if is_replica or is_dead or revive_timer > 0.0 or powerup_undying_timer <= 0.0:
		return false
	powerup_undying_timer = 0.0
	revive_timer = POWERUP_REVIVE_DELAY
	current_health = 0.0
	current_shield = 0.0
	poison_ticks_left = 0
	burn_ticks_left = 0
	is_blocking = false
	is_invulnerable = true
	# Scheintod: feste Dauer, keine Kampf-Betäubung.
	stun_timer = maxf(stun_timer, POWERUP_REVIVE_DELAY)
	_set_revive_visual(true)
	# Todes-Effekte lösen auch beim Scheintod aus (wie in _die()).
	if kamikaze:
		_start_martyr_charge(false)
	_fx("sound", {"snd": ["death", 0.08, 2.0]})
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	return true

func _finish_powerup_revive() -> void:
	revive_timer = 0.0
	# Beim echten Tod später soll die Schockwelle erneut zünden.
	if martyr_timer <= 0.0:
		_martyr_exploded = false
	stun_timer = 0.0
	current_health = maxf(1.0, max_health * POWERUP_REVIVE_HEALTH_PERCENT)
	# Kurzer Schutz nach dem Aufstehen, damit man nicht sofort wieder fällt.
	powerup_invuln_timer = maxf(powerup_invuln_timer, POWERUP_REVIVE_INVULN)
	is_invulnerable = true
	_set_revive_visual(false)
	_flash_powerup(POWERUP_GLOW_COLORS["undying"])
	_fx("sound", {"snd": ["teleport", 0.1, 0.0]})
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)

func is_reviving() -> bool:
	return revive_timer > 0.0

# Liegt der Spieler am Boden, wird er halb durchsichtig und kippt zur Seite.
func _set_revive_visual(downed: bool) -> void:
	if is_instance_valid(sprite):
		sprite.rotation = deg_to_rad(90.0) if downed else 0.0

func is_invisible() -> bool:
	return powerup_invisible_timer > 0.0 or is_stealthed()

# Phantom: unsichtbar durch Dash, Köder oder Nachtjagd und gerade nicht
# durch einen Angriff oder Treffer aufgedeckt.
func is_stealthed() -> bool:
	return stealth_timer > 0.0 and stealth_flicker_timer <= 0.0

# Deckkraft des ganzen Charakters (inkl. Waffe und Lebensleiste): halb
# durchsichtig beim Wiederbeleben, je nach Betrachter fast weg bei Unsichtbar.
func _update_body_alpha() -> void:
	var alpha := 0.4 if revive_timer > 0.0 else 1.0
	if powerup_invisible_timer > 0.0:
		var hidden_alpha := _invisible_viewer_alpha()
		var fade := clampf(powerup_invisible_timer / INVISIBLE_FADE_TIME, 0.0, 1.0)
		alpha = minf(alpha, lerpf(1.0, hidden_alpha, fade))
	if is_in_bush_cover():
		alpha = minf(alpha, _bush_viewer_alpha())
	if stealth_timer > 0.0:
		# Aufgedeckt (Flackern) bleibt Phantom halb durchsichtig erkennbar.
		var stealth_alpha := _invisible_viewer_alpha() if stealth_flicker_timer <= 0.0 else 0.75
		var stealth_fade := clampf(stealth_timer / STEALTH_FADE_TIME, 0.0, 1.0)
		alpha = minf(alpha, lerpf(1.0, stealth_alpha, stealth_fade))
	# Weich ein- und ausblenden statt hart umzuschalten.
	if alpha < modulate.a:
		alpha = maxf(alpha, modulate.a - 0.12)
	elif alpha > modulate.a:
		alpha = minf(alpha, modulate.a + 0.12)
	if not is_equal_approx(modulate.a, alpha):
		modulate.a = alpha

# --- Gebüsch ---------------------------------------------------------------------

## Läuft auf allen Rechnern: Positionen kommen per Snapshot, ob jemand im
## Gebüsch steht, rechnet jeder selbst aus.
func _update_bush_state(delta: float) -> void:
	if bush_reveal_timer > 0.0:
		bush_reveal_timer = maxf(0.0, bush_reveal_timer - delta)
	if LevelBushScript.all.is_empty() or not visible or current_health <= 0.0:
		current_bush = null
		return
	current_bush = LevelBushScript.bush_at(global_position, get_viewport())

## Steht im Gebüsch und hat sich nicht gerade durch einen Angriff verraten.
func is_in_bush_cover() -> bool:
	return current_bush != null and is_instance_valid(current_bush) and bush_reveal_timer <= 0.0

## Sieht `viewer` diesen Spieler wegen eines Gebüschs nicht? Mitspieler und
## Gegner im selben Gebüsch sehen ihn. Alles, was kein Spieler ist (Horden-
## Gegner, Türme ...), zählt als draußen.
func is_concealed_from(viewer) -> bool:
	if not is_in_bush_cover():
		return false
	if viewer == self:
		return false
	# Schütze kann schon tot und freigegeben sein (Kugel fliegt weiter).
	if viewer == null or not is_instance_valid(viewer):
		return true
	if viewer is Player:
		if viewer.team_id == team_id:
			return false
		if viewer.current_bush == current_bush:
			return false
	return true

## Angriffe aus dem Gebüsch verraten kurz die Position (nur Host/Besitzer;
## Clients bekommen den Wert über den Snapshot).
func _bush_reveal() -> void:
	if current_bush != null:
		bush_reveal_timer = BUSH_REVEAL_TIME

func _bush_viewer_alpha() -> float:
	if replay_view:
		return BUSH_SEEN_ALPHA
	if Global.network_mode:
		for p in get_tree().get_nodes_in_group("player"):
			if p is Player and p.player_index == Global.local_player_index:
				return BUSH_SEEN_ALPHA if not is_concealed_from(p) else 0.0
		return 0.0
	# Geteilter Bildschirm: verdeckt ein menschlicher Gegner draußen die Sicht,
	# bleibt ein Mensch nur als Hauch sichtbar (damit er sich selbst findet),
	# ein Bot verschwindet ganz.
	var human_outside := false
	var human_sees := false
	for p in get_tree().get_nodes_in_group("player"):
		if not (p is Player) or not is_instance_valid(p) or p.is_bot or p.current_health <= 0.0:
			continue
		if is_concealed_from(p):
			human_outside = true
		else:
			human_sees = true
	if is_bot:
		return BUSH_SEEN_ALPHA if human_sees else 0.0
	return INVISIBLE_SHARED_SCREEN_ALPHA if human_outside else BUSH_SEEN_ALPHA

func _invisible_viewer_alpha() -> float:
	if replay_view:
		return 0.45
	if Global.network_mode:
		# Online sieht jeder Rechner nur Unsichtbare aus dem eigenen Team.
		if Global.get_team_for_slot(Global.local_player_index) == team_id:
			return INVISIBLE_ALLY_ALPHA
		return 0.0
	# Geteilter Bildschirm: gegen menschliche Gegner nur ein Hauch, damit man
	# sich selbst noch findet. Gegen Bots reicht die normale Ally-Sicht.
	for p in get_tree().get_nodes_in_group("player"):
		if p is Player and p != self and is_instance_valid(p) and not p.is_bot and p.team_id != team_id:
			return INVISIBLE_SHARED_SCREEN_ALPHA
	return INVISIBLE_ALLY_ALPHA

func _flash_powerup(flash_color: Color) -> void:
	_net_player_fx("_flash_powerup", [flash_color])
	if not is_instance_valid(sprite):
		return
	var tw := create_tween()
	tw.tween_property(sprite, "modulate", flash_color, 0.08)
	tw.tween_property(sprite, "modulate", Color.WHITE, 0.2)

# `source` = der Spieler, dessen Element-Treffer das ist. Nur dann prüft
# ElementReactions die Synergie-Matrix (Reaktionen am Ziel).
## credit: Verursacher nur für die Statistik, ohne Element-Reaktion auszulösen.
func apply_poison(stacks: int, damage_per_tick: float = 4.0, source = null, credit = null) -> void:
	var credit_player = source if is_instance_valid(source) and source is Player else credit
	if is_instance_valid(credit_player) and credit_player is Player:
		_poison_credit_slot = credit_player.player_index
	if source != null and ElementReactions.on_element(self, ElementSystem.POISON, source):
		return
	# Stärkeres Gift überschreibt schwächeres, schwächeres Gift verlängert nur.
	poison_damage_per_tick = maxf(poison_damage_per_tick, damage_per_tick)
	poison_ticks_left = ElementReactions.stacked_poison_ticks(poison_ticks_left, stacks, source)
	_refresh_poison_visual()

func is_poisoned() -> bool:
	return poison_ticks_left > 0

func _refresh_poison_visual() -> void:
	var poisoned := is_poisoned() and not is_dead
	if _poison_bubbles != null and is_instance_valid(_poison_bubbles):
		_poison_bubbles.set_emitting(poisoned)
	if is_instance_valid(sprite):
		# self_modulate bleibt vom Treffer-/Heilblitz (modulate) unberührt.
		sprite.self_modulate = _base_body_tint()

func _base_body_tint() -> Color:
	if time_frozen_timer > 0.0 and not is_dead:
		return TIME_FROZEN_TINT
	return POISON_TINT if is_poisoned() and not is_dead else Color.WHITE

# Aktive Powerups als [Art, Farbe, Restzeit]. Die Timer kommen online per
# Snapshot mit, daher schimmern und leuchten auch Replikas auf allen Rechnern.
func _active_powerup_effects() -> Array:
	var effects: Array = []
	for entry in [
		["invulnerability", powerup_invuln_timer],
		["multishot", powerup_multishot_timer],
		["turbo", powerup_turbo_timer],
		["undying", powerup_undying_timer],
		["revenge", powerup_revenge_timer],
		["invisible", powerup_invisible_timer],
		["damage", powerup_damage_timer],
		["rapid_fire", powerup_rapid_fire_timer],
		["auto_attack", powerup_auto_attack_timer],
		["overcharge", overcharge_timer],
	]:
		if float(entry[1]) > 0.0:
			effects.append([entry[0], POWERUP_GLOW_COLORS[entry[0]], entry[1]])
	return effects

# Aktive Powerups als [Farbe, Restzeit] für den Körper-Schimmer.
func _active_powerup_glows() -> Array:
	var glows: Array = []
	for effect in _active_powerup_effects():
		glows.append([effect[1], effect[2]])
	return glows

func _update_powerup_aura() -> void:
	if _powerup_aura_back == null:
		return
	var effects: Array = [] if is_dead or current_health <= 0.0 else _active_powerup_effects()
	_powerup_aura_back.call("set_effects", effects)
	_powerup_aura_front.call("set_effects", effects)

func _update_powerup_glow(delta: float) -> void:
	if not is_instance_valid(sprite):
		return
	var glows: Array = [] if is_dead or current_health <= 0.0 else _active_powerup_glows()
	if glows.is_empty():
		if _powerup_glow_active:
			_powerup_glow_active = false
			_powerup_glow_time = 0.0
			sprite.self_modulate = _base_body_tint()
		return
	_powerup_glow_active = true
	_powerup_glow_time += delta
	var slot := int(_powerup_glow_time / POWERUP_GLOW_SLOT_TIME) % glows.size()
	var glow_color: Color = glows[slot][0]
	var remaining: float = glows[slot][1]
	var strength: float
	if remaining < POWERUP_GLOW_ENDING_TIME:
		# Kurz vor Ablauf hart an/aus, wie der auslaufende Stern.
		strength = 0.85 if int(_powerup_glow_time * 12.0) % 2 == 0 else 0.0
	else:
		var pulse := 0.5 + 0.5 * sin(_powerup_glow_time * TAU * POWERUP_GLOW_PULSE_HZ)
		strength = 0.3 + 0.55 * pulse
	var lit := Color(glow_color.r * POWERUP_GLOW_BOOST, glow_color.g * POWERUP_GLOW_BOOST,
			glow_color.b * POWERUP_GLOW_BOOST, 1.0)
	sprite.self_modulate = _base_body_tint() * Color.WHITE.lerp(lit, strength)

func apply_freeze(duration: float, source = null) -> void:
	if source != null and ElementReactions.on_element(self, ElementSystem.FROST, source, duration):
		return
	# Tiefkühlung: Die Kälte dieses Angreifers bremst stärker.
	var mult := FREEZE_SPEED_MULT
	if is_instance_valid(source) and source is Player:
		mult -= (source as Player).chill_strength
	freeze_speed_mult = mult if freeze_timer <= 0.0 else minf(freeze_speed_mult, mult)
	freeze_timer = maxf(freeze_timer, duration)

func apply_stun(duration: float, source = null) -> void:
	if source != null:
		ElementReactions.on_element(self, ElementSystem.LIGHTNING, source, duration)
	# Kurz nach einer Betäubung prallt die nächste ab (kein Stun-Lock).
	if stun_immunity_timer > 0.0 or duration <= 0.0:
		return
	var d := minf(duration * STUN_DURATION_MULT, STUN_MAX)
	# Nachgelegte Betäubungen verlängern höchstens bis STUN_MAX insgesamt.
	if _combat_stun_active:
		d = minf(d, STUN_MAX - _combat_stun_elapsed)
	if d <= stun_timer:
		return
	stun_timer = d
	_combat_stun_active = true
	_combat_stun_len = maxf(_combat_stun_len, _combat_stun_elapsed + d)

## Restdauer der sichtbaren Betäubung (Schockfunken). Scheintod und Zeitstopp
## haben eigene Effekte und zeigen keine Funken.
func stun_visual_time() -> float:
	if is_replica:
		return net_stun_visual
	if revive_timer > 0.0 or martyr_timer > 0.0 or time_frozen_timer > 0.0 or not _combat_stun_active:
		return 0.0
	return maxf(stun_timer, 0.0)

func _end_combat_stun() -> void:
	_combat_stun_active = false
	stun_immunity_timer = clampf(_combat_stun_len * STUN_IMMUNITY_FACTOR, STUN_IMMUNITY_MIN, STUN_IMMUNITY_MAX)
	_combat_stun_len = 0.0
	_combat_stun_elapsed = 0.0

func _update_stun_sparks(delta: float) -> void:
	if is_replica and net_stun_visual > 0.0:
		net_stun_visual = maxf(0.0, net_stun_visual - delta)
	if _stun_sparks == null:
		return
	var t := 0.0 if is_dead or current_health <= 0.0 else stun_visual_time()
	_stun_sparks.call("set_stun", t)

## credit: Verursacher nur für die Statistik, ohne Element-Reaktion auszulösen.
func apply_burn(stacks: int, damage_per_tick: float = 5.0, source = null, credit = null) -> void:
	var credit_player = source if is_instance_valid(source) and source is Player else credit
	if is_instance_valid(credit_player) and credit_player is Player:
		_burn_credit_slot = credit_player.player_index
	if source != null and ElementReactions.on_element(self, ElementSystem.FIRE, source):
		return
	# Erlittener Brand hat einen eigenen Wert. burn_damage_per_tick ist der
	# Brandschaden, den dieser Spieler selbst verursacht (Feuersturm-Fusion A),
	# und darf durch fremdes Feuer nicht steigen.
	if burn_ticks_left <= 0:
		burn_taken_per_tick = damage_per_tick
	else:
		burn_taken_per_tick = maxf(burn_taken_per_tick, damage_per_tick)
	burn_ticks_left = ElementReactions.stacked_burn_ticks(burn_ticks_left, stacks, source)

# Rundenstart: Der eigene Charakter erscheint aus einem Portal und wächst
# dabei sichtbar aus der Portalmitte heraus.
func play_spawn_intro() -> void:
	if not is_instance_valid(sprite) or not is_instance_valid(weapon_pivot):
		return
	if _spawn_intro_tween != null and _spawn_intro_tween.is_valid():
		_spawn_intro_tween.kill()

	var hero_color := Color(0.55, 0.35, 1.0)
	var hero := Global.get_hero(Global.get_player_hero_id(player_index))
	if hero != null:
		hero_color = hero.color_tint
	_spawn_portal_effect(hero_color)

	var sprite_scale := sprite.scale
	var sprite_position := sprite.position
	var weapon_scale := weapon_pivot.scale
	sprite.scale = sprite_scale * 0.16
	sprite.position = sprite_position + Vector2(0.0, 18.0)
	sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
	weapon_pivot.scale = weapon_scale * 0.16
	weapon_pivot.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var indicators := get_node_or_null("StatusIndicators") as CanvasItem
	if indicators != null:
		indicators.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var delay := 0.08
	_spawn_intro_tween = create_tween()
	_spawn_intro_tween.set_parallel(true)
	_spawn_intro_tween.tween_property(sprite, "scale", sprite_scale, 0.48).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_intro_tween.tween_property(sprite, "position", sprite_position, 0.48).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_spawn_intro_tween.tween_property(sprite, "modulate:a", 1.0, 0.28).set_delay(delay)
	_spawn_intro_tween.tween_property(weapon_pivot, "scale", weapon_scale, 0.48).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_intro_tween.tween_property(weapon_pivot, "modulate:a", 1.0, 0.28).set_delay(delay)
	if indicators != null:
		_spawn_intro_tween.tween_property(indicators, "modulate:a", 1.0, 0.25).set_delay(0.25)
	_spawn_intro_tween.chain().tween_callback(flash_intro)

func _spawn_portal_effect(portal_color: Color) -> void:
	var portal = PORTAL_SPAWN_EFFECT_SCRIPT.new()
	portal.portal_color = portal_color
	add_child(portal)
	portal.top_level = true
	portal.global_position = global_position + Vector2(0.0, 6.0)
	portal.show_behind_parent = true
	portal.add_to_group("portal_spawn_effect")
	portal.add_to_group("round_effect")
	portal.start()

# Kurzes Aufblinken des eigenen Charakters beim Rundenstart.
func flash_intro() -> void:
	if not is_instance_valid(sprite):
		return
	var tw = create_tween()
	for i in range(3):
		tw.tween_property(sprite, "modulate", Color(2.2, 2.2, 0.8, 0.35), 0.10)
		tw.tween_property(sprite, "modulate", Color.WHITE, 0.10)

# --- Talentbaum: TÃƒÂ¼rme und Drohnen ---

func _clear_drones() -> void:
	for drone in drones:
		if is_instance_valid(drone):
			drone.queue_free()
	drones.clear()

func _spawn_drones() -> void:
	for i in range(drone_count):
		var drone := Companion.new()
		drone.mode = Companion.Mode.DRONE
		drone.owner_player = self
		drone.target_enemy = _valid_opponent()
		drone.support = drone_guardian
		drone.is_replica = is_replica
		drone.orbit_radius = 48.0 + float(i) * 16.0
		drone.orbit_speed = 1.5 + float(i) * 0.25
		add_child(drone)
		drones.append(drone)

	# Schutzdrohnen bilden einen eigenen, weiter außen liegenden Ring. Sie
	# schießen nicht, sondern fangen Projektile ab.
	for i in range(blocker_drone_count):
		var blocker := Companion.new()
		blocker.mode = Companion.Mode.DRONE
		blocker.owner_player = self
		blocker.is_replica = is_replica
		blocker.blocks_projectiles = true
		blocker.block_heals_owner = blocker_drone_heal
		blocker.orbit_radius = 66.0 + float(i) * 16.0
		blocker.orbit_speed = 1.7 + float(i) * 0.22
		add_child(blocker)
		drones.append(blocker)

func _spawn_tower() -> void:
	if is_replica:
		return
	var valid_towers: Array[Companion] = []
	for tower in towers:
		if is_instance_valid(tower):
			valid_towers.append(tower)
	towers = valid_towers
	if towers.size() >= 8:
		return

	var tower := Companion.new()
	tower.mode = Companion.Mode.TOWER
	tower.owner_player = self
	tower.target_enemy = _valid_opponent()
	tower.follow_owner = tower_follow
	tower.max_health = tower_max_health
	tower.fire_interval = Companion.BASE_FIRE_INTERVAL * tower_fire_rate_mult
	tower.damage_mult = Companion.BASE_DAMAGE_MULT
	tower.is_replica = false
	get_parent().add_child(tower)
	tower.global_position = global_position
	towers.append(tower)

# --- Talentbaum: FlÃƒÂ¤cheneffekte ---

func spawn_effect_zone(kind: int, pos: Vector2, radius: float, duration: float, params: Dictionary = {}) -> void:
	if is_replica:
		return
	# Feuer brennt wie Benzin auf dem Boden darunter; Treffer- und Optikfläche
	# wandern gemeinsam dorthin.
	var fire_hit := {}
	if EffectZone.is_floor_kind(kind):
		fire_hit = EffectZone.floor_hit(get_world_2d().direct_space_state, pos)
		# Kein Boden darunter (Abgrund): das Feuer fällt ins Leere. In der
		# Draufsicht (Arena, Horde) liefert floor_hit absichtlich nichts, dort
		# brennt das Feuer an Ort und Stelle.
		if not fire_hit.is_empty():
			pos = fire_hit["position"]
		elif not ArenaMode.active:
			return
	var visual_only := bool(params.get("visual_only", false))
	# Gleiche Fläche an fast gleicher Stelle: die alte auffrischen statt stapeln.
	# Nicht auf beweglichem Untergrund (dort fährt das Feuer mit).
	if EffectZone.is_merge_kind(kind) and not bool(params.get("no_react", false)) \
			and (fire_hit.is_empty() or EffectZone._moving_object_of(fire_hit.get("collider") as Node) == null):
		var old_zone := EffectZone.find_merge_target(get_tree(), kind, pos, radius, self,
				visual_only, bool(params.get("from_ability", false)))
		if old_zone != null:
			old_zone.refresh_host(radius, duration, params)
			if not visual_only:
				ElementReactions.on_zone_spawned(old_zone)
			return
	var zone := EffectZone.new()
	zone.kind = kind
	zone.visual_only = visual_only
	zone.owner_player = self
	zone.target = null if visual_only else _valid_opponent()
	zone.radius = radius
	zone.duration = duration
	zone.tick_interval = float(params.get("tick_interval", 0.55))
	zone.damage = float(params.get("damage", 0.0))
	zone.poison_stacks = int(params.get("poison_stacks", 2))
	zone.poison_damage = float(params.get("poison_damage", 4.0))
	zone.burn_stacks = int(params.get("burn_stacks", 3))
	zone.burn_damage = float(params.get("burn_damage", 5.0))
	zone.freeze_duration = float(params.get("freeze_duration", 1.2))
	zone.stun_duration = float(params.get("stun_duration", 0.25))
	zone.from_ability = bool(params.get("from_ability", false))
	zone.also_burn = bool(params.get("also_burn", false))
	zone.no_react = bool(params.get("no_react", false))
	# "gz": Bodenhöhe eines liegenden Objekts (Pilz, Meteor), sonst der Boden
	# unter dem Zaubernden.
	zone.ground_z = float(params["gz"]) if params.has("gz") else _arena_ground_at(pos)
	get_parent().add_child(zone)
	zone.global_position = pos
	# Auf Plattformen und Wippen fährt das Feuer mit.
	if EffectZone.is_floor_kind(kind):
		zone.setup_fire_host(fire_hit)
	# Element-Reaktionen: trifft die neue Fläche eine andere (Gift + Feuer ...)?
	if not visual_only:
		ElementReactions.on_zone_spawned(zone)

	# Online an die Clients, außerdem fürs Kill-Replay aufnehmen.
	var net_host := Global.network_mode and NetworkManager.is_host
	if (net_host or KillReplayRec.active) and not is_replica:
		var net_data := {
			"kind": kind,
			"pos": pos,
			"radius": radius,
			"duration": duration,
			"tick_interval": zone.tick_interval,
			"damage": zone.damage,
			"poison_stacks": zone.poison_stacks,
			"poison_damage": zone.poison_damage,
			"burn_stacks": zone.burn_stacks,
			"burn_damage": zone.burn_damage,
			"freeze_duration": zone.freeze_duration,
			"stun_duration": zone.stun_duration,
			"owner_index": player_index,
			"also_burn": zone.also_burn,
			"gz": zone.ground_z,
		}
		if EffectZone.is_floor_kind(kind):
			net_data.merge(zone.fire_network_data())
		KillReplayRec.record_event("zone", net_data)
		if net_host:
			NetworkManager.send_zone_spawn(net_data)

# Arena: Bodenhöhe an pos, höchstens bis zur eigenen Höhe (Plattform unter
# dem Eber, nicht ein höheres Plateau daneben). Seitenansicht: 0.
func _arena_ground_at(pos: Vector2) -> float:
	return ArenaMode.ground_at(pos, arena_z)

## Arena: Versatz für Optik am Boden unter pos (Ringe, Vorschau). Sonst 0.
func arena_ground_lift(pos: Vector2) -> Vector2:
	return ArenaMode.ground_offset(pos, arena_z)

## Arena: Der Mauszeiger liegt auf der 2D-Bodenebene (Höhe 0). Steht der
## Eber auf einem Plateau, sieht man dort aber dessen Oberfläche, die um die
## Höhe nach oben versetzt gezeichnet wird. Gesucht ist der Punkt, dessen
## Boden (bis zur eigenen Höhe) genau unter dem Zeiger erscheint: von der
## eigenen Höhe abwärts der erste, den der Sichtstrahl trifft.
const ARENA_CURSOR_STEP: float = 3.0

func arena_cursor_point(screen_point: Vector2) -> Vector2:
	if not ArenaMode.active or ArenaMode.grid == null:
		return screen_point
	var per_z := -ArenaMode.height_offset(1.0).y
	var h := maxf(arena_z, 0.0)
	while h > 0.0:
		var q := screen_point + Vector2(0.0, h * per_z)
		if _arena_ground_at(q) >= h - ARENA_CURSOR_STEP:
			return q
		h -= ARENA_CURSOR_STEP
	return screen_point

func spawn_network_zone(data: Dictionary) -> void:
	var zone := EffectZone.new()
	zone.is_replica = true
	zone.kind = int(data.get("kind", EffectZone.Kind.POISON))
	zone.radius = float(data.get("radius", 40.0))
	zone.duration = float(data.get("duration", 2.0))
	zone.tick_interval = float(data.get("tick_interval", 0.55))
	zone.also_burn = bool(data.get("also_burn", false))
	zone.ground_z = float(data.get("gz", 0.0))
	get_parent().add_child(zone)
	zone.global_position = data.get("pos", global_position)
	if EffectZone.is_floor_kind(zone.kind):
		zone.apply_fire_network_data(data)

func spawn_poison_cloud(pos: Vector2) -> void:
	# Seuche (rein Gift): größere Wolken. Gasbrand: die Wolke brennt mit.
	var r := 52.0 * (ElementReactions.PLAGUE_CLOUD_RADIUS_MULT if element_combos.has("seuche") else 1.0)
	spawn_effect_zone(EffectZone.Kind.POISON, pos, r, 3.2, {
		"tick_interval": 0.55,
		"poison_stacks": 1,
		"poison_damage": poison_damage_per_tick,
		"also_burn": element_combos.has("gasbrand"),
	})

func spawn_fire_zone(pos: Vector2) -> void:
	# Lauffeuer (rein Feuer): Feuerflächen brennen länger.
	var dur := 3.0 * (ElementReactions.WILDFIRE_ZONE_DURATION_MULT if element_combos.has("lauffeuer") else 1.0)
	spawn_effect_zone(EffectZone.Kind.FIRE, pos, 56.0 * fire_zone_radius_mult, dur, {
		"tick_interval": 0.5,
		"burn_stacks": 1,
		"burn_damage": burn_damage_per_tick,
	})

func spawn_frost_nova(pos: Vector2) -> void:
	spawn_effect_zone(EffectZone.Kind.ICE, pos, 66.0, 0.9, {
		"tick_interval": 0.2,
		"freeze_duration": 1.4,
	})
	# Splitternova: Die Nova zerspringt und trifft jeden Gegner darin.
	if frost_nova_shards and not is_replica:
		for e in _opponents_within(pos, 66.0):
			Player.deal_side_damage(e, FROST_NOVA_SHARD_DAMAGE, Vector2.ZERO, self)
			_fx("zap", NetFx.zap_args(pos, e.global_position, Color(0.75, 0.95, 1.0, 0.95), 2.5, 0.18, 3, 4.0))
		_fx("ring", NetFx.ring_args(pos, Color(0.8, 0.97, 1.0, 0.9), 1.0, 9.0, 0.18, 0.28, 3, true))

func spawn_lightning_zone(pos: Vector2, from_ability: bool = false) -> void:
	# Zonen aus der Heldenfähigkeit wachsen mit Fähigkeitsgröße und -schaden.
	var size_mult := ability_radius_mult if from_ability else 1.0
	var dmg_mult := ability_damage_mult if from_ability else 1.0
	# Hochspannung (rein Blitz): größere Blitzzonen.
	if element_combos.has("hochspannung"):
		size_mult *= ElementReactions.HIGH_VOLTAGE_ZONE_MULT
	spawn_effect_zone(EffectZone.Kind.LIGHTNING, pos, 52.0 * size_mult, 4.0, {
		"from_ability": from_ability,
		"tick_interval": 0.45,
		"damage": 2.5 * dmg_mult,
		"stun_duration": 0.25,
	})

func _spawn_trail_zone(kind: int) -> void:
	var behind_x := -signf(velocity.x) * 18.0
	var pos := global_position + Vector2(behind_x, 10.0)
	# Draufsicht: hinter dem Spieler in Laufrichtung statt unter den Füßen.
	if ArenaMode.active:
		pos = global_position - velocity.normalized() * 18.0
	match kind:
		EffectZone.Kind.POISON:
			spawn_effect_zone(kind, pos, 30.0, 2.2, {
				"tick_interval": 0.45,
				"poison_stacks": 1,
				"poison_damage": poison_damage_per_tick,
				"also_burn": element_combos.has("gasbrand"),
			})
		EffectZone.Kind.FIRE:
			spawn_effect_zone(kind, pos, 32.0 * fire_zone_radius_mult, 2.0, {
				"tick_interval": 0.45,
				"burn_stacks": 1,
				"burn_damage": burn_damage_per_tick,
			})
		EffectZone.Kind.ICE:
			# Permafrost (rein Frost): Die Eisbahn hält doppelt so lang.
			var ice_dur := 2.5 * (ElementReactions.PERMA_TRAIL_DURATION_MULT if element_combos.has("permafrost") else 1.0)
			spawn_effect_zone(kind, pos, 30.0, ice_dur, {
				"tick_interval": 0.3,
				"freeze_duration": 1.0,
			})

func trigger_chain_lightning(primary: Node2D, from_position: Vector2) -> void:
	# primary kann auch ein Nicht-Spieler sein (z. B. das Pinata-Lama).
	if is_replica:
		return
	# Kettenblitze aus der Fähigkeit (Volt "Kettenblink") skalieren mit Fähigkeitsschaden.
	var chain_damage := bullet_damage * 0.45
	if dealing_ability_damage:
		chain_damage *= _ability_mult_no_weapon()
	# chain_jumps Sprünge (Kettenreaktion +1), jeder auf ein neues Ziel. Gibt es
	# keins mehr, springt der Blitz einmal aufs Primärziel zurück (1-gegen-1).
	var hit: Array = [primary]
	var from_pos: Vector2 = from_position
	var returned := false
	for _jump in range(maxi(1, chain_jumps)):
		var chain_target = _next_shot_chain_target(from_pos, hit)
		if chain_target == null and not returned and _is_chain_target_alive(primary):
			chain_target = primary
			returned = true
		if chain_target == null:
			return
		var target_pos: Vector2 = chain_target.global_position
		Player.deal_side_damage(chain_target, chain_damage, Vector2.ZERO, self)
		chain_target.apply_stun(0.1, self)
		# Element-Kombinationen im eigenen Build: Plasma entzündet, Neurotoxin vergiftet.
		if element_combos.has("plasma"):
			chain_target.apply_burn(2, burn_damage_per_tick, null, self)
		if element_combos.has("neurotoxin"):
			chain_target.apply_poison(maxi(1, poison_ticks_from_chain()), poison_damage_per_tick, null, self)
		_spawn_lightning_arc(from_pos, target_pos)
		hit.append(chain_target)
		from_pos = target_pos

# Nächstes Ziel des Schuss-Kettenblitzes: nächster gegnerischer Eber (ohne
# Reichweitengrenze), im Horden-Modus sonst ein Horden-Gegner in der Nähe.
func _next_shot_chain_target(from_pos: Vector2, exclude: Array) -> Node2D:
	var best: Node2D = null
	var best_dist := INF
	for p in get_tree().get_nodes_in_group("player"):
		if p is Player and p != self and not exclude.has(p) and is_instance_valid(p) and p.team_id != team_id and p.current_health > 0.0:
			var d: float = from_pos.distance_to(p.global_position)
			if d < best_dist:
				best_dist = d
				best = p
	# Horden-Modus: die anderen Eber sind Verbündete, der Blitz springt auf
	# den nächsten Horden-Gegner in der Nähe.
	if best == null and HordeDirector.is_active():
		best = _nearest_chain_target(from_pos, HORDE_CHAIN_RADIUS, exclude)
	return best

func _standing_on_own_ice() -> bool:
	for node in get_tree().get_nodes_in_group("effect_zone"):
		var z := node as EffectZone
		if z != null and z.owner_player == self and z.kind == EffectZone.Kind.ICE \
				and z.global_position.distance_to(global_position) <= z.radius + 10.0:
			return true
	return false

func poison_ticks_from_chain() -> int:
	return 1 + (1 if poison_stacks > 2 else 0)

func _spawn_lightning_arc(from_pos: Vector2, to_pos: Vector2) -> void:
	_fx("zap", NetFx.zap_args(from_pos, to_pos, Color(1.0, 0.95, 0.3, 0.95), 3.0, 0.18, 7, 14.0))

# from_ability: Splitter aus der Heldenfähigkeit (zählt als Fähigkeitsschaden).
func spawn_cluster_bomblets(pos: Vector2, from_ability: bool = false) -> void:
	if is_replica:
		return
	# Splitter aus der Fähigkeit (Ignis "Splitterlandung") skalieren mit Fähigkeitsgröße und -schaden.
	var size_mult := ability_radius_mult if from_ability else 1.0
	var dmg_mult := _ability_mult_no_weapon() if from_ability else 1.0
	for i in range(4):
		var dir := Vector2.from_angle((TAU / 4.0) * float(i) + randf_range(-0.25, 0.25))
		var b: Bullet = bullet_scene.instantiate()
		b.shooter = self
		b.target_enemy = _homing_target()
		b.damage = bullet_damage * 0.40 * dmg_mult
		b.from_ability = from_ability
		b.projectile_gravity_mult = projectile_gravity_mult
		b.velocity = dir * bullet_speed * 0.65
		b.bounces_left = 1
		b.explosion_radius = 18.0 * size_mult
		b.max_lifetime = 1.4
		b.scale = Vector2(0.7, 0.7)
		b.modulate = Color(1.0, 0.65, 0.15)
		get_parent().add_child(b)
		b.global_position = pos + dir * 2.0

func _die() -> void:
	# Mehrere Treffer im selben Frame dürfen nur einen Tod auslösen.
	if is_dead:
		return
	is_dead = true
	current_health = 0.0
	vampire_orbs = 0
	_end_time_stop()
	# Seuche: Vergiftete platzen beim Tod zu einer Giftwolke.
	if not is_replica:
		ElementReactions.on_death(self)
	_refresh_poison_visual()
	# Normalfall: Die Schockwelle ist schon nach dem Aufladen explodiert.
	# Nur falls der Tod am Aufladen vorbei kam, sofort auslösen.
	if kamikaze and not _martyr_exploded and not is_replica:
		_trigger_kamikaze()
	SoundManager.play_sound("death", 0.08, -1.0)
	Global.shake_camera(0.5)
	emit_signal("died", player_index)
	queue_free()

# Statt sofort zu sterben: Figur bleibt mit 0 HP kurz stehen, ist unverwundbar
# und handlungsunfähig, lädt sichtbar auf und explodiert. Nur Host/offline.
func _try_martyr_detonate() -> bool:
	if not kamikaze or is_replica or is_dead or martyr_timer > 0.0 or _martyr_exploded:
		return false
	current_health = 0.0
	current_shield = 0.0
	poison_ticks_left = 0
	burn_ticks_left = 0
	is_blocking = false
	stun_timer = maxf(stun_timer, MARTYR_DELAY + 0.1)
	_start_martyr_charge(true)
	is_invulnerable = true
	_refresh_poison_visual()
	emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
	return true

func _start_martyr_charge(dies_after: bool) -> void:
	if martyr_timer > 0.0 or _martyr_exploded:
		return
	martyr_timer = MARTYR_DELAY
	_martyr_dies = dies_after
	_start_martyr_visual(MARTYR_DELAY)
	_fx("sound", {"snd": ["warning", 0.05, 2.0]})

## Für main.gd: Zählt im Snapshot weiter als sichtbarer Spieler.
func is_detonating() -> bool:
	return martyr_timer > 0.0

func _start_martyr_visual(duration: float) -> void:
	_stop_martyr_visual()
	if not is_instance_valid(sprite):
		return
	var fx: Node2D = MARTYR_CHARGE_SCRIPT.new()
	fx.setup(sprite, duration, MARTYR_RADIUS)
	add_child(fx)
	_martyr_fx = fx

func _stop_martyr_visual() -> void:
	if _martyr_fx != null and is_instance_valid(_martyr_fx):
		_martyr_fx.queue_free()
	_martyr_fx = null

func _finish_martyr_charge() -> void:
	_trigger_kamikaze()
	_stop_martyr_visual()
	if _martyr_dies and not is_dead:
		_martyr_dies = false
		_die()
	else:
		is_invulnerable = _has_temporary_invulnerability()

func _trigger_kamikaze() -> void:
	_martyr_exploded = true
	var pos := global_position
	# Feuerball über den ganzen Radius plus heller Kernblitz und Stoßring.
	var blast := NetFx.with_sound(NetFx.ring_args(pos, Color(1.0, 0.5, 0.15, 0.95),
			1.5, MARTYR_RADIUS / 8.0, 0.32, 0.5, 8, true), "explosion", 0.12, 4.0)
	blast["shake"] = 0.8
	_fx("ring", blast)
	_fx("ring", NetFx.ring_args(pos, Color(1.0, 0.95, 0.75, 0.95), 2.0, MARTYR_RADIUS * 0.55 / 8.0, 0.12, 0.2, 9))
	_fx("ring", NetFx.ring_args(pos, Color(1.0, 0.85, 0.4, 0.7), MARTYR_RADIUS * 0.7 / 8.0, MARTYR_RADIUS * 1.08 / 8.0, 0.22, 0.32, 9, true))
	Seesaw.blast_all(get_tree(), pos, MARTYR_RADIUS, 2.0)
	for p in _opponents_within(pos, MARTYR_RADIUS):
		var k := clampf(pos.distance_to(p.global_position) / MARTYR_RADIUS, 0.0, 1.0)
		var dir: Vector2 = (p.global_position - pos).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		var zone := mini(int(k * 3.0), 2)
		Player.deal_side_damage_with_cause(p, max_health * MARTYR_ZONE_DAMAGE[zone],
				dir * MARTYR_KNOCKBACK * lerpf(1.0, 0.6, k), self, "card:kamikaze")

# Gummiwand: Dash und Raketensprung enden bei Kontakt, sonst überschreiben sie
# jeden Frame den Rückstoß und man rutscht durch. Der Sprung zündet seinen
# Einschlag an der Wand wie bei jedem anderen Aufprall.
func interrupt_rush() -> void:
	if is_dashing:
		is_dashing = false
		dash_timer = 0.0
		if not is_replica:
			_on_dash_end()
		is_invulnerable = _has_temporary_invulnerability()
		_vampire_dash_ghost(false)
	if glide_timer > 0.0:
		glide_timer = 0.0
	if is_leaping:
		is_leaping = false
		leap_timer = 0.0
		is_invulnerable = _has_temporary_invulnerability()
		_trigger_rocket_impact()

func _has_temporary_invulnerability() -> bool:
	return (is_dashing and _dash_kind != "bastion") or glide_timer > 0.0 or is_leaping \
		or ability_invuln_timer > 0.0 or powerup_invuln_timer > 0.0 or revive_timer > 0.0 \
		or martyr_timer > 0.0

# Für den Rammbock: Er schützt nur nach vorn und macht nicht unverwundbar.
func _has_temporary_invulnerability_except_dash() -> bool:
	return is_leaping or ability_invuln_timer > 0.0 or powerup_invuln_timer > 0.0 or revive_timer > 0.0 \
		or martyr_timer > 0.0

func _handle_timers(delta: float) -> void:
	if last_damage_timer > 0.0:
		last_damage_timer -= delta
		if last_damage_timer <= 0.0:
			last_damage_source = null

	if fire_timer > 0.0:
		fire_timer -= delta
	
	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			is_reloading = false
			current_ammo = max_ammo
			_owner_sound("reload_done", 0.04, 0.0)
			emit_signal("ammo_changed", current_ammo, max_ammo)
	
	# Dash-Ladungen: eine nach der anderen nachladen.
	if dash_charges < dash_charges_max:
		# Volt-Evolution "Dauerblitz": in der Überladung lädt der Blitzschritt sofort.
		if overcharge_timer > 0.0 and _has_ability_evolution("volt_ult_blink"):
			dash_cooldown_timer = 0.0
		dash_cooldown_timer -= delta
		if dash_cooldown_timer <= 0.0:
			dash_charges += 1
			dash_cooldown_timer = dash_cooldown if dash_charges < dash_charges_max else 0.0
	else:
		dash_cooldown_timer = 0.0

	if ult_timer > 0.0:
		ult_timer = maxf(0.0, ult_timer - delta)
		_store_ult_timer()

	if overcharge_timer > 0.0:
		overcharge_timer -= delta
		if overcharge_timer <= 0.0 and not is_replica:
			_end_overcharge()

	if stealth_timer > 0.0:
		stealth_timer = maxf(0.0, stealth_timer - delta)
	if stealth_flicker_timer > 0.0:
		stealth_flicker_timer = maxf(0.0, stealth_flicker_timer - delta)
	if hunt_timer > 0.0:
		hunt_timer = maxf(0.0, hunt_timer - delta)
	
	if is_dashing:
		dash_timer -= delta
		var hero_dash_id: String = Global.get_player_hero_id(player_index)
		if hero_dash_id == "vampire" and not is_replica:
			_vampire_dash_tick()
		elif hero_dash_id == VAMP_MELEE_ID and not is_replica and _has_ability_evolution("vampm_dash_cut"):
			_vamp_melee_dash_cut()
		if hero_dash_id == FLOCKE_ID and not is_replica:
			_flocke_slide_timer -= delta
			if _flocke_slide_timer <= 0.0:
				_flocke_slide_timer = FLOCKE_SLIDE_ZONE_INTERVAL
				spawn_effect_zone(EffectZone.Kind.ICE, global_position + Vector2(0.0, 10.0),
						FLOCKE_SLIDE_ZONE_RADIUS * clampf(dash_effect_mult, 0.7, 1.8),
						FLOCKE_SLIDE_ZONE_DURATION * clampf(dash_effect_mult, 1.0, 2.0), {
					"tick_interval": 0.3,
					"freeze_duration": FLOCKE_SLIDE_CHILL,
				})
		if hero_dash_id == "ignis":
			afterburner_timer -= delta
			if afterburner_timer <= 0.0:
				afterburner_timer = AFTERBURNER_ZONE_INTERVAL
				spawn_effect_zone(EffectZone.Kind.FIRE, global_position, AFTERBURNER_ZONE_RADIUS, _afterburner_duration(), {
					"tick_interval": 0.45,
					"burn_stacks": AFTERBURNER_BURN_STACKS,
					"burn_damage": AFTERBURNER_BURN_DAMAGE,
				})
		if dash_timer <= 0.0:
			is_dashing = false
			if not is_replica:
				_on_dash_end()
			is_invulnerable = _has_temporary_invulnerability()
			_vampire_dash_ghost(false)
			if not is_replica:
				_dash_cut()
	
	if ability_timer > 0.0:
		ability_timer -= delta
		if ability_timer <= 0.0:
			ability_timer = 0.0
			emit_signal("ability_cooldown_updated", 0.0, ability_max_cooldown)
		else:
			emit_signal("ability_cooldown_updated", ability_timer, ability_max_cooldown)
	
	# Standard-Block: Dauer und Cooldown verwalten.
	if is_blocking:
		block_timer -= delta
		if block_timer <= 0.0:
			_end_block()
	if block_cooldown_timer > 0.0:
		block_cooldown_timer = maxf(0.0, block_cooldown_timer - delta)
	if melee_cooldown_timer > 0.0:
		melee_cooldown_timer = maxf(0.0, melee_cooldown_timer - delta)
	if melee_wall_stun_timer > 0.0:
		melee_wall_stun_timer = maxf(0.0, melee_wall_stun_timer - delta)
	# Nachschlag-Karte: zweiter, schwächerer Schlag in dieselbe Richtung.
	if melee_echo_timer > 0.0:
		melee_echo_timer -= delta
		if melee_echo_timer <= 0.0 and current_health > 0.0:
			melee_echo_timer = 0.0
			melee_swing_dir = melee_echo_dir
			melee_swing_seq += 1
			_play_melee_swing(melee_weapon, melee_echo_dir)
			_melee_strike(melee_echo_dir, MELEE_ECHO_POWER)
	# HUD nur ~10x pro Sekunde aktualisieren, nicht jeden Frame.
	var block_tenths := int(ceil(block_cooldown_timer * 10.0))
	if block_tenths != block_cd_display_tenths:
		block_cd_display_tenths = block_tenths
		emit_signal("block_state_changed", is_blocking, block_cooldown_timer, block_cooldown)

	# Heilzone aus dem Block-Kartenpfad.
	if block_heal_timer > 0.0:
		block_heal_timer -= delta
		block_heal_tick -= delta
		if block_heal_tick <= 0.0:
			block_heal_tick = 0.5
			if global_position.distance_to(block_heal_pos) <= 110.0:
				heal(6.0)

	# Kurze Unverwundbarkeit durch Klingensturm / Schattensprung.
	if ability_invuln_timer > 0.0:
		ability_invuln_timer -= delta
		if ability_invuln_timer <= 0.0 and not is_dashing and not is_leaping:
			is_invulnerable = _has_temporary_invulnerability()

	if powerup_invuln_timer > 0.0:
		powerup_invuln_timer = maxf(0.0, powerup_invuln_timer - delta)
		if powerup_invuln_timer <= 0.0:
			is_invulnerable = _has_temporary_invulnerability()

	if powerup_damage_timer > 0.0:
		powerup_damage_timer = maxf(0.0, powerup_damage_timer - delta)
		if powerup_damage_timer <= 0.0:
			powerup_damage_mult = 1.0

	if powerup_rapid_fire_timer > 0.0:
		powerup_rapid_fire_timer = maxf(0.0, powerup_rapid_fire_timer - delta)

	if powerup_multishot_timer > 0.0:
		powerup_multishot_timer = maxf(0.0, powerup_multishot_timer - delta)

	if powerup_turbo_timer > 0.0:
		powerup_turbo_timer = maxf(0.0, powerup_turbo_timer - delta)

	if boost_pad_timer > 0.0:
		boost_pad_timer = maxf(0.0, boost_pad_timer - delta)

	if powerup_undying_timer > 0.0:
		powerup_undying_timer = maxf(0.0, powerup_undying_timer - delta)

	if powerup_revenge_timer > 0.0:
		powerup_revenge_timer = maxf(0.0, powerup_revenge_timer - delta)

	if powerup_invisible_timer > 0.0:
		powerup_invisible_timer = maxf(0.0, powerup_invisible_timer - delta)

	if revive_timer > 0.0:
		revive_timer = maxf(0.0, revive_timer - delta)
		if revive_timer <= 0.0 and not is_replica and not is_dead:
			_finish_powerup_revive()

	if martyr_timer > 0.0:
		martyr_timer = maxf(0.0, martyr_timer - delta)
		if martyr_timer <= 0.0 and not is_replica and not is_dead:
			_finish_martyr_charge()

	if powerup_auto_attack_timer > 0.0:
		powerup_auto_attack_timer = maxf(0.0, powerup_auto_attack_timer - delta)
		if not is_replica and is_melee and melee_cooldown_timer <= 0.0 \
				and can_control() and current_health > 0.0 and is_inside_tree():
			var auto_dir := _melee_auto_target_dir()
			if auto_dir != Vector2.ZERO:
				melee_attack(auto_dir)

	# Parade: bereiter Nahkampfschlag löst von selbst aus, sobald ein
	# gegnerisches Projektil auf den Eber zufliegt und in Reichweite ist.
	if melee_parry and not is_replica and is_melee and melee_cooldown_timer <= 0.0 \
			and can_control() and current_health > 0.0 and is_inside_tree():
		var parry_dir := _melee_parry_target_dir()
		if parry_dir != Vector2.ZERO:
			melee_attack(parry_dir)

	_tick_kit_timers(delta)

	# Nova-SingularitÃƒÂ¤ten: ziehen Gegner heran und schÃƒÂ¤digen sie.
	if not gravity_wells.is_empty():
		for i in range(gravity_wells.size() - 1, -1, -1):
			var well: Dictionary = gravity_wells[i]
			well["time"] = float(well["time"]) - delta
			well["tick"] = float(well["tick"]) - delta
			var well_pos: Vector2 = well["pos"]
			if _has_ability_evolution("nova_blackhole") and not is_replica:
				_blackhole_swallow(well, well_pos)
			for p in _opponents_within(well_pos, SINGULARITY_PULL_RADIUS * _ult_size()):
				var to_center: Vector2 = well_pos - p.global_position
				p.knockback_timer = maxf(p.knockback_timer, SINGULARITY_CONTROL_LOCK)
				if to_center.length() <= SINGULARITY_HOLD_RADIUS:
					p.velocity = p.velocity.lerp(Vector2.ZERO, minf(1.0, SINGULARITY_OUTWARD_DAMPING * delta))
					continue
				var pull_dir := to_center.normalized()
				var outward: float = p.velocity.dot(-pull_dir)
				if outward > 0.0:
					p.velocity += pull_dir * outward * minf(1.0, SINGULARITY_OUTWARD_DAMPING * delta)
				p.velocity += pull_dir * SINGULARITY_PULL_FORCE * delta
			# Die Singularität zieht nur heran und verursacht selbst keinen Schaden.
			if float(well["time"]) <= 0.0:
				if not is_replica:
					_nova_implosion(well_pos)
					_blackhole_release(well, well_pos)
				gravity_wells.remove_at(i)
	
	if freeze_timer > 0.0:
		freeze_timer -= delta
		if freeze_timer <= 0.0:
			freeze_speed_mult = FREEZE_SPEED_MULT

	# Gletscherhaut: auf der eigenen Eisbahn schneller und Heilung.
	_on_own_ice = frost_trail_haste and not is_replica and _standing_on_own_ice()
	if _on_own_ice and current_health > 0.0:
		heal(GLACIER_SKIN_HEAL * delta)

	if time_slow_timer > 0.0:
		time_slow_timer -= delta
		if time_slow_timer <= 0.0:
			time_slow_mult = 1.0
	if time_haste_timer > 0.0:
		time_haste_timer -= delta
		if time_haste_timer <= 0.0:
			time_haste_mult = 1.0
	if zeit_stop_timer > 0.0 and not is_replica:
		zeit_stop_timer -= delta
		if zeit_stop_timer <= 0.0:
			_end_time_stop(true)
	_zeit_track(delta)

	if stun_timer > 0.0:
		stun_timer -= delta
		if _combat_stun_active and time_frozen_timer <= 0.0:
			_combat_stun_elapsed += delta
		if stun_timer <= 0.0 and _combat_stun_active and time_frozen_timer <= 0.0:
			_end_combat_stun()
	elif _combat_stun_active and time_frozen_timer <= 0.0:
		# Von außen auf 0 gesetzt (Runde, Wiederbelebung, Tests).
		_end_combat_stun()
	if stun_immunity_timer > 0.0:
		stun_immunity_timer = maxf(0.0, stun_immunity_timer - delta)

	if knockback_timer > 0.0:
		knockback_timer = maxf(0.0, knockback_timer - delta)

	if speed_boost_timer > 0.0:
		speed_boost_timer = maxf(0.0, speed_boost_timer - delta)
		if speed_boost_timer <= 0.0:
			# Sanft ausrollen statt abrupt auf die normale Steuerung zu springen.
			if absf(velocity.x) > move_speed:
				velocity.x = move_speed * signf(velocity.x)
			speed_boost_speed = 0.0
			speed_boost_direction = 0.0
	
	# Poison ticks
	if poison_ticks_left > 0:
		poison_tick_timer += delta
		if poison_tick_timer >= ElementReactions.poison_tick_interval(self, POISON_TICK_INTERVAL):
			poison_tick_timer = 0.0
			var plague_bonus := ElementReactions.poison_tick_bonus(self)
			poison_ticks_left -= 1
			_in_dot_tick = true
			pending_damage_cause = "poison"
			take_damage(poison_damage_per_tick + plague_bonus)
			_in_dot_tick = false
			_fx("sound", {"snd": ["poison", 0.2, POISON_TICK_VOLUME_DB]})
			_refresh_poison_visual()

	# Brennschaden
	if burn_ticks_left > 0:
		burn_tick_timer += delta
		if burn_tick_timer >= BURN_TICK_INTERVAL:
			burn_tick_timer = 0.0
			burn_ticks_left -= 1
			_in_dot_tick = true
			pending_damage_cause = "burn"
			take_damage(burn_taken_per_tick)
			_in_dot_tick = false
			ElementReactions.on_burn_tick(self)

	# Turm-Talent: automatisch neue TÃƒÂ¼rme erzeugen.
	if tower_enabled and tower_auto_spawn:
		tower_spawn_timer -= delta
		if tower_spawn_timer <= 0.0:
			tower_spawn_timer = 5.0
			_spawn_tower()

	# Spuren nur beim Bewegen auf dem Boden erzeugen.
	var moving_on_ground := is_on_floor() and absf(velocity.x) > 35.0
	if ArenaMode.active:
		moving_on_ground = arena_grounded and velocity.length() > 35.0
	if poison_trail:
		if moving_on_ground:
			poison_trail_timer -= delta
			if poison_trail_timer <= 0.0:
				poison_trail_timer = 0.55
				_spawn_trail_zone(EffectZone.Kind.POISON)
		else:
			poison_trail_timer = minf(poison_trail_timer, 0.1)

	if fire_trail:
		if moving_on_ground:
			fire_trail_timer -= delta
			if fire_trail_timer <= 0.0:
				fire_trail_timer = 0.50
				_spawn_trail_zone(EffectZone.Kind.FIRE)
		else:
			fire_trail_timer = minf(fire_trail_timer, 0.1)

	if frost_trail:
		if moving_on_ground:
			frost_trail_timer -= delta
			if frost_trail_timer <= 0.0:
				frost_trail_timer = 0.70
				_spawn_trail_zone(EffectZone.Kind.ICE)
		else:
			frost_trail_timer = minf(frost_trail_timer, 0.1)
	
	if heal_block_timer > 0.0:
		return
	_update_health_regeneration(delta)
	
	# Shield passive regeneration
	if shield_regen_timer > 0.0:
		shield_regen_timer -= delta
	elif current_shield < max_shield:
		current_shield = minf(current_shield + (SHIELD_REGEN_PER_SEC * shield_regen_mult * delta), max_shield)
		emit_signal("health_changed", current_health, max_health, current_shield, max_shield)

func _update_health_regeneration(delta: float) -> void:
	# Beide Pools heilen ohne Pause nach Schaden (HP_REGEN_DELAY = 0) und
	# werden getrennt addiert.
	var healing := hp_regen_always
	if hp_regen_timer > 0.0:
		hp_regen_timer = maxf(0.0, hp_regen_timer - delta)
	else:
		healing += hp_regen
	if healing > 0.0 and current_health > 0.0 and current_health < max_health:
		current_health = minf(current_health + healing * delta, max_health)
		emit_signal("health_changed", current_health, max_health, current_shield, max_shield)
