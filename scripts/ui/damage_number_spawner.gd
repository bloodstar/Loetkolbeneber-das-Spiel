class_name DamageNumberSpawner
extends Node

## Schadenszahlen im normalen Spiel (Optionen → Grafik → Schadenszahlen).
## Statt auf Treffer-Signale zu hören, vergleicht der Spawner jeden Frame
## Leben + Schild jeder Figur mit dem Vorframe. Das klappt offline, beim Host
## und auf Clients gleich, weil die Werte dort per Snapshot ankommen.
## Erfasst werden Eber und Horden-Gegner. Der Testraum hat eigene Zahlen
## (mit BLOCK/IMMUN) und wird hier übersprungen.

# Kleinere Abfälle sind Rundungsrauschen aus dem Snapshot.
const MIN_DROP: float = 0.05
const STACK_WINDOW: float = 0.35

var world: Node = null
# Instanz-ID -> [Leben+Schild, Max-Leben]
var _last: Dictionary = {}
# Instanz-ID -> letzte DamageNumber (zum Zusammenfassen von Salven/Ticks)
var _numbers: Dictionary = {}

func _process(_delta: float) -> void:
	if world == null or not is_instance_valid(world):
		return
	var active: bool = GameSettings.show_damage_numbers and not Global.test_room_active \
		and Global.current_state == Global.GameState.PLAYING
	if not active:
		if not _last.is_empty():
			_last.clear()
			_numbers.clear()
		return
	var seen := {}
	var list: Variant = world.get("players")
	if list is Array:
		for node in list:
			if is_instance_valid(node):
				_track(node, seen)
	for node in get_tree().get_nodes_in_group(HordeEnemy.GROUP):
		if is_instance_valid(node):
			_track(node, seen)
	for key in _last.keys():
		if not seen.has(key):
			_last.erase(key)
			_numbers.erase(key)

func _track(node: Node, seen: Dictionary) -> void:
	if node.is_queued_for_deletion() or not (node is Node2D):
		return
	var body := node as Node2D
	if not body.is_visible_in_tree():
		return
	var health: float = float(node.get("current_health"))
	var shield: float = float(node.get("current_shield")) if "current_shield" in node else 0.0
	var max_hp: float = float(node.get("max_health"))
	var pool: float = maxf(health, 0.0) + maxf(shield, 0.0)
	var key := node.get_instance_id()
	seen[key] = true
	var prev: Variant = _last.get(key, null)
	_last[key] = [pool, max_hp, health]
	if prev == null:
		return
	var before: Array = prev
	# Max-Leben hat sich geändert (Karte, Rundenwechsel): kein Treffer.
	if not is_equal_approx(float(before[1]), max_hp):
		return
	var drop: float = float(before[0]) - pool
	if drop < MIN_DROP:
		return
	if _is_own_shield_spend(node, float(before[2]), health):
		return
	_spawn(body, key, drop)

# Blutbersten verbraucht den eigenen Schild, das ist kein Treffer.
func _is_own_shield_spend(node: Node, health_before: float, health_now: float) -> bool:
	if not (node is Player) or health_now < health_before - MIN_DROP:
		return false
	var p := node as Player
	if Global.get_player_hero_id(p.player_index) != Player.VAMP_MELEE_ID:
		return false
	return p.ability_timer > 0.0 and p.ability_timer >= p.ability_max_cooldown - 0.25

func _spawn(target: Node2D, key: int, amount: float) -> void:
	var stored: Variant = _numbers.get(key, null)
	var last: DamageNumber = stored if is_instance_valid(stored) else null
	if last != null and last.can_merge("hit", amount):
		last.add_amount(amount)
		return
	var n := DamageNumber.new()
	world.add_child(n)
	if last != null and last.age < STACK_WINDOW:
		n.stack = (last.stack + 1) % 3
	var head := Vector2(0.0, -30.0)
	if target is Player:
		head = Vector2(0.0, -46.0 * target.scale.y / Player.BASE_CHARACTER_SCALE)
	var pos := target.global_position + Player.lift_of(target) + head
	n.setup(amount, "hit", pos + Vector2(n.stack * 10.0, -18.0 * n.stack))
	_numbers[key] = n
