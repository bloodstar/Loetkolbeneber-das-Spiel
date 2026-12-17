class_name GameLobby
extends CanvasLayer

# Wird ausgelöst, wenn die Lobby bestätigt wurde und die Runde starten soll.
signal lobby_confirmed
# Wird ausgelöst, wenn die Lobby verlassen und zum Hauptmenü zurückgekehrt wird.
signal lobby_cancelled

const HERO_IDS: Array[String] = [
	"ignis", "volt", "spore", "nova",
	"klinge", "bastion", "phantom", "druid", "vampire", "vampire_melee", "zeitschlaeger",
	"flocke",
]
const HERO_ICON_DIR: String = "res://assets/ui/"
const LevelModifierDefsClass = preload("res://scripts/level_modifier_defs.gd")
const MeleeWeaponTileScript = preload("res://scripts/ui/melee_weapon_tile.gd")
const AbilityMedia = preload("res://scripts/ui/ability_media.gd")
const LevelPreviewRendererScript = preload("res://scripts/ui/level_preview_renderer.gd")
const RadarChartScript = preload("res://scripts/ui/radar_chart.gd")
const LEVEL_THUMB_SIZE: Vector2 = Vector2(224, 126)
const PowerupScene = preload("res://scenes/level/powerup.tscn")
const POWERUP_PREVIEW_SIZE: Vector2 = Vector2(200, 92)

@onready var tabs: TabContainer = $Panel/Margin/VBox/Tabs
@onready var status_label: Label = $Panel/Margin/VBox/Header/StatusLabel
@onready var player_count_spin: SpinBox = $Panel/Margin/VBox/Header/PlayerCountSpin
@onready var draft_summary: Label = $Panel/Margin/VBox/DraftSummary
@onready var net_label: Label = $Panel/Margin/VBox/NetLabel
@onready var footer_hint: Label = $Panel/Margin/VBox/Footer/FooterHint

# Heldenslots (dynamisch für 1..6 aufgebaut)
var slot_list: HFlowContainer = null

# Die Inhalte von "Charakter", "Regeln", "Karten" und "Modifier" werden im
# Skript aufgebaut, damit die Lobby auch bei kleineren Fenstern flexibel bleibt.
@onready var character_tab: VBoxContainer = $Panel/Margin/VBox/Tabs/Charakter
@onready var rules_tab: VBoxContainer = $Panel/Margin/VBox/Tabs/Rules
@onready var cards_tab: VBoxContainer = $Panel/Margin/VBox/Tabs/Cards
@onready var modifier_tab: VBoxContainer = $Panel/Margin/VBox/Tabs/Modifier

@onready var back_btn: Button = $Panel/Margin/VBox/Footer/BackBtn
@onready var ready_btn: Button = $Panel/Margin/VBox/Footer/ReadyBtn
@onready var start_btn: Button = $Panel/Margin/VBox/Footer/StartBtn

# Die Bereit-Anzeigen in den Heldenslots und der Footer-Button teilen sich
# dieselben Farben: grün = bereit, neutral = noch nicht bereit.
var _ready_display_on: StyleBoxFlat
var _ready_display_off: StyleBoxFlat
var _ready_button_on: StyleBoxFlat
var _ready_button_off: StyleBoxFlat

# Regel-Controls
var score_spin: SpinBox
var survival_spin: SpinBox
var kill_spin: SpinBox
var base_hp_spin: SpinBox
var base_damage_spin: SpinBox
var picks_spin: SpinBox
var offer_spin: SpinBox
var blind_pick_check: CheckButton
var melee_enabled_check: CheckButton
var random_pick_check: CheckButton
var gamble_check: CheckButton
var element_reactions_check: CheckButton
var draft_catchup_check: CheckButton
var pre_draft_spin: SpinBox
var pre_draft_random_check: CheckButton
var challenge_option: OptionButton
var challenge_checks: Dictionary = {} # Challenge-ID -> CheckButton
var bot_test_section: VBoxContainer = null
var bot_test_check: CheckButton = null
var bot_test_random_check: CheckButton = null
var bot_test_speed_option: OptionButton = null
var bot_test_info_label: Label = null
var map_option: OptionButton
var map_info_label: Label
var mode_option: OptionButton
var mode_info_label: Label
# Spielart: Seitenansicht, Draufsicht (Arena) oder Beides.
var game_mode_option: OptionButton
var game_mode_info_label: Label
var loadout_option: OptionButton
var loadout_name_edit: LineEdit
var loadout_load_btn: Button
var loadout_save_btn: Button
var loadout_delete_btn: Button
var loadout_reset_btn: Button
var loadout_desc_label: Label
var loadout_status: Label
var loadout_refreshing: bool = false

# Karten-Controls
var pool_checks: Dictionary = {}
var all_pools_btn: Button
var pool_count_label: Label
var rarity_spins: Dictionary = {}
var rarity_sum_label: Label
var ban_count: Label
var unban_btn: Button
var ban_sections: VBoxContainer
var ban_checks: Dictionary = {}
var ban_icons: Dictionary = {}
var ban_panels: Dictionary = {}
var ban_meta_labels: Dictionary = {}
var pool_charts_box: VBoxContainer
# Filter der Powerup-Kartenliste: Haupt-Tags untereinander ODER, Sub-Tags
# untereinander ODER, beide Gruppen zusammen UND.
var ban_filter_btn: MenuButton
var ban_filter_label: Label
var ban_filter_main: Array[String] = []
var ban_filter_sub: Array[String] = []
var _ban_filter_item_tags: Dictionary = {} # PopupMenu-ID -> ["main"/"sub", Tag]

# Runden-Modifier-Controls
var modifier_rate_spin: SpinBox
var modifier_checks: Dictionary = {}
var modifier_count_label: Label
var modifier_all_btn: Button
var modifier_none_btn: Button

# Levels-Controls (Reiter wird im Skript angelegt, nicht in lobby.tscn)
var levels_tab: VBoxContainer = null
var level_scroll: ScrollContainer = null
var level_grid: GridContainer = null
var level_count_label: Label = null
var level_intro_label: Label = null
var level_all_btn: Button = null
var level_none_btn: Button = null
# map_id -> { card, texture, placeholder, badge, name, check }
var level_cards: Dictionary = {}
# Reihenfolge der Kacheln im Levels-Reiter und Einträge der Map-Auswahl, um
# Neuaufbauten nur bei geänderter Kartenliste zu machen.
var _level_card_ids: Array[String] = []
var _map_option_ids: Array[String] = []
var level_preview_renderer: LevelPreviewRendererScript = null
var _level_card_on: StyleBoxFlat
var _level_card_off: StyleBoxFlat
var level_viewer: Control = null
var level_viewer_title: Label = null
var level_viewer_texture: TextureRect = null
var level_viewer_placeholder: Label = null
var level_viewer_desc: Label = null
var level_viewer_check: CheckButton = null
var level_viewer_status: Label = null
var level_viewer_close_btn: Button = null
var _level_viewer_map: String = ""

# Powerups-Controls (Reiter wird im Skript angelegt, nicht in lobby.tscn)
var powerups_tab: VBoxContainer = null
var powerup_count_label: Label = null
var powerup_all_btn: Button = null
var powerup_none_btn: Button = null
# kind -> { card, preview, badge, name, desc, check }
var powerup_cards: Dictionary = {}

# Handicaps-Controls (Reiter im Skript angelegt): Leben/Schaden pro Spieler.
var handicaps_tab: VBoxContainer = null
var handicap_rows_box: VBoxContainer = null
var handicap_summary_label: Label = null
var handicap_reset_btn: Button = null
# slot -> { name, info, hp_slider, hp_value, dmg_slider, dmg_value, reset }
var handicap_rows: Dictionary = {}
var _handicap_row_signature: String = ""

# Charakter-Controls
var fur_picker: ColorPickerButton = null
var eye_picker: ColorPickerButton = null
var pants_picker: ColorPickerButton = null
var wand_tip_picker: ColorPickerButton = null
var shot_color_picker: ColorPickerButton = null
var wand_shape_option: OptionButton = null
var tusk_shape_option: OptionButton = null
# Titel aus Erfolgen (nur der eigene Slot) und Knopf zur Erfolgsliste.
var title_option: OptionButton = null
var _title_option_ids: Array[String] = []
var _achievements_screen: AchievementsScreen = null
var player_name_edit: LineEdit = null
# Vier Waffenkacheln unter der Charaktervorschau, Reihenfolge wie MELEE_WEAPONS.
var melee_weapon_tiles: Array = []
var character_preview_voxel: VoxelSprite = null
var character_preview: PigModular = null
# Baukasten-Steuerelemente: Teile-Schlüssel (PigModular.PART_OPTIONS) -> OptionButton.
var part_options: Dictionary = {}
var part_eye_size_slider: HSlider = null
var part_snout_size_slider: HSlider = null
var part_belt_check: CheckButton = null
var part_belt_slider: HSlider = null
var part_tail_side_option: OptionButton = null
var part_tail_visible_check: CheckButton = null
var hair_color_picker: ColorPickerButton = null
var top_color_picker: ColorPickerButton = null
# Regler senden beim Ziehen viele Änderungen; an den Host geht nur der letzte
# Stand nach kurzer Pause.
var _parts_send_timer: Timer = null
var character_preview_wand: MagicWand = null
var character_preview_wand_pivot: Node2D = null
var character_hero_icon: TextureRect = null
var character_hint: Label = null
var character_slot_label: Label = null
var character_slot_option: OptionButton = null
var _character_ui_ready: bool = false
var _updating_character_ui: bool = false
var _character_slot: int = 1
var _character_slot_signature: String = ""

# slot_index -> { section, style, title, hero_icon, hero_label, kind, ready }
var slot_nodes: Dictionary = {}
var _hero_icon_cache: Dictionary = {}

func _ready() -> void:
	visible = false
	tabs.set_tab_title(0, "Helden")
	tabs.set_tab_title(1, "Charakter")
	tabs.set_tab_title(2, "Regeln")
	tabs.set_tab_title(3, "Karten")
	tabs.set_tab_title(4, "Modifier")

	start_btn.pressed.connect(_on_start_pressed)
	ready_btn.pressed.connect(_on_ready_pressed)
	back_btn.pressed.connect(_on_back_pressed)
	player_count_spin.value_changed.connect(_on_player_count_changed)
	Global.banned_cards_changed.connect(_on_banned_cards_changed)
	Global.card_pools_changed.connect(_on_card_pools_changed)
	Global.map_changed.connect(_on_map_changed)
	Global.map_pool_changed.connect(_on_map_pool_changed)
	Global.powerup_pool_changed.connect(_on_powerup_pool_changed)
	Global.handicaps_changed.connect(_refresh_handicap_controls)
	Global.match_mode_changed.connect(_on_match_mode_changed)
	Global.game_mode_changed.connect(_on_game_mode_changed)
	Global.lobby_state_changed.connect(_on_lobby_state_changed)
	Global.bot_test_changed.connect(_on_lobby_state_changed)
	Global.level_modifiers_changed.connect(_on_level_modifiers_changed)
	Global.lobby_loadouts_changed.connect(_on_lobby_loadouts_changed)
	Global.lobby_last_loadout_saved.connect(_on_last_loadout_saved)
	Global.pig_appearance_changed.connect(_on_pig_appearance_changed)
	AchievementManager.progress_changed.connect(_refresh_character_tab)
	AchievementManager.title_changed.connect(func(_slot: int): _refresh_character_tab())
	Global.pig_appearance_changed.connect(_on_pig_parts_or_look_changed)
	Global.pig_parts_changed.connect(_on_pig_parts_or_look_changed)
	Global.network_status_changed.connect(_refresh_network_status)
	NetworkManager.slot_assigned.connect(_on_slot_assigned)
	NetworkManager.ping_updated.connect(_refresh_network_status)
	tabs.tab_changed.connect(_on_lobby_tab_changed)
	CardStats.rarity_changed.connect(_on_card_rarity_changed)

	_build_ready_styles()
	_build_slot_list()
	_build_character_tab()
	_build_rules_tab()
	_build_cards_tab()
	_build_modifier_tab()
	_build_levels_tab()
	_build_powerups_tab()
	_build_handicaps_tab()
	# Summary auch ohne open_lobby() korrekt anzeigen.
	_sync_from_global()

func open_lobby() -> void:
	visible = true
	tabs.current_tab = 0
	_sync_level_cards()
	# Offline und als Host gelten immer die zuletzt eingestellten Regeln ("Last").
	if not Global.network_mode or NetworkManager.is_host:
		Global.restore_last_lobby_settings()
	if Global.network_mode:
		if Global.is_local_host():
			Global.set_player_ready(1, false)
		else:
			Global.set_player_ready(Global.local_player_index, false)
	else:
		Global.reset_lobby_state()
	_sync_from_global()
	# Preset-Auswahl auf "Last" stellen, damit Vorschau und LADEN zu den
	# aktiven Regeln passen (vorher stand dort immer "Standard").
	_refresh_loadout_controls(Global.LOBBY_LAST_LOADOUT)
	get_tree().paused = true
	_debug_log("--- open_lobby (vorher state=%s)" % str(Global.current_state))

func close_lobby() -> void:
	visible = false
	_close_level_viewer()

# Diagnose (vorübergehend): Bei jedem Mausklick in der Lobby festhalten,
# welches Control den Klick bekommt. Landet in user://lobby_click.log.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	var line := "%s %s=%s hover=%s paused=%s state=%s fps=%d tab=%d" % [
		Time.get_time_string_from_system(), "DOWN" if mb.pressed else "UP",
		str(mb.position),
		str(hovered.get_path()) if hovered != null else "<keins>",
		str(get_tree().paused), str(Global.current_state),
		Engine.get_frames_per_second(), tabs.current_tab,
	]
	_debug_log(line)

func _debug_log(line: String) -> void:
	var f := FileAccess.open("user://lobby_click.log", FileAccess.READ_WRITE)
	if f == null:
		f = FileAccess.open("user://lobby_click.log", FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(line)

func _build_ready_styles() -> void:
	_ready_display_on = _make_status_style(
		Color(0.08, 0.30, 0.15, 0.95),
		Color(0.30, 0.82, 0.42, 0.95)
	)
	_ready_display_off = _make_status_style(
		Color(0.09, 0.11, 0.16, 0.55),
		Color(0.28, 0.33, 0.43, 0.65)
	)
	_ready_button_on = _make_status_style(
		Color(0.10, 0.40, 0.18, 1.0),
		Color(0.38, 0.95, 0.52, 1.0)
	)
	_ready_button_off = _make_status_style(
		Color(0.12, 0.15, 0.22, 0.98),
		Color(0.30, 0.38, 0.50, 1.0)
	)

func _make_status_style(bg_color: Color, border_color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 6.0
	style.content_margin_bottom = 6.0
	return style

# --- Heldenauswahl ---
#
# Aufbau des Helden-Reiters:
#   oben    Slot-Leiste: ein kompakter Chip pro Spieler-Slot (Held, Bot/Mensch,
#           Bereit). Ein Klick auf einen Chip wählt den Slot, der unten
#           bearbeitet wird.
#   links   Großansicht des Helden im gewählten Slot: Vorschau-Eber, Name,
#           Rolle, Werte-Balken und das komplette Kit (Passiv, Angriff,
#           Fähigkeit, Dash, Ulti).
#   rechts  Raster aus Helden-Icons. Klick wählt, Hover zeigt den Helden
#           probeweise in der Großansicht. Das Raster bricht von selbst um,
#           neue Helden brauchen nur einen Eintrag in HERO_IDS.

# Kachelgröße im Helden-Raster (Icon + Name).
const HERO_TILE_SIZE: Vector2 = Vector2(112, 122)
const HERO_TILE_ICON: float = 66.0
const HERO_TILE_GAP: int = 8
# Vorschau-Eber in der Großansicht.
const SHOWCASE_PREVIEW_SIZE: Vector2 = Vector2(330, 320)
const SHOWCASE_PIG_SCALE: float = 5.8
# Füße des Ebers in seinen lokalen Koordinaten (wie VoxelSprite.FEET_Y).
const SHOWCASE_FEET_Y: float = 17.0
# Voxel-Eber (kommt mit dem Voxel-Umbau). Solange es die Skripte noch nicht
# gibt, bleibt die Vorschau beim 2D-Eber; danach schaltet sie von selbst um.
const VOXEL_SPRITE_SCRIPT_PATH: String = "res://scripts/voxel/voxel_sprite.gd"
const VOXEL_BOAR_SCRIPT_PATH: String = "res://scripts/voxel/voxel_boar.gd"

# Slot, dessen Held gerade groß angezeigt und im Raster bearbeitet wird.
var _hero_edit_slot: int = 1
var _own_slot_preselected: bool = false
# Held unter der Maus im Raster ("" = keiner); wird nur angezeigt, nicht gewählt.
var _hero_hover_id: String = ""
var hero_grid: GridContainer = null
var hero_picker_heading: Label = null
var hero_picker_hint: Label = null
# hero_id -> { button, name, slots, style_normal, style_hover, style_selected }
var hero_tiles: Dictionary = {}
var showcase_panel: PanelContainer = null
var showcase_style: StyleBoxFlat = null
var showcase_name: Label = null
var showcase_role: Label = null
var showcase_tag: Label = null
var showcase_frame_style: StyleBoxFlat = null
var showcase_icon: TextureRect = null
var showcase_pig: PigModular = null
# Knoten an den Füßen, an dem Eber + Lötkolben hängen (für die Auswahl-Animation).
var showcase_actor: Node2D = null
var showcase_cheer: HeroSelectCheer = null
var showcase_voxel: Node = null
var showcase_wand: MagicWand = null
var showcase_wand_pivot: Node2D = null
var showcase_slot_label: Label = null
var showcase_desc: Label = null
var showcase_kit: VBoxContainer = null
# Fähigkeits-Clip, der beim Überfahren eines Kit-Eintrags über der Großansicht liegt.
var showcase_clip_overlay: Control = null
var showcase_clip_player: VideoStreamPlayer = null
var showcase_clip_title: Label = null
var showcase_clip_icon: TextureRect = null
var _showcase_clip_key: String = ""
# Werte-Balken: Schlüssel -> { bar, value }
var showcase_stats: Dictionary = {}
var _showcase_signature: String = ""

func _build_slot_list() -> void:
	var heroes_tab: VBoxContainer = $Panel/Margin/VBox/Tabs/Heroes
	_clear_children(heroes_tab)
	slot_nodes.clear()
	hero_tiles.clear()
	showcase_stats.clear()
	_showcase_signature = ""
	heroes_tab.add_theme_constant_override("separation", 10)

	slot_list = HFlowContainer.new()
	slot_list.add_theme_constant_override("h_separation", 8)
	slot_list.add_theme_constant_override("v_separation", 8)
	heroes_tab.add_child(slot_list)
	for i in range(1, Global.MAX_PLAYERS + 1):
		_build_slot_chip(i)

	var main_row := HBoxContainer.new()
	main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_row.add_theme_constant_override("separation", 12)
	heroes_tab.add_child(main_row)
	_build_showcase(main_row)
	_build_hero_picker(main_row)
	_hero_edit_slot = _default_hero_edit_slot()

func _build_slot_chip(slot: int) -> void:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(340, 0)
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.tooltip_text = "Slot %d bearbeiten" % slot
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.PLATE_SOLID
	style.set_border_width_all(2)
	style.border_color = Color(0.22, 0.3, 0.38, 0.8)
	style.set_corner_radius_all(8)
	style.content_margin_left = 8.0
	style.content_margin_right = 10.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	chip.add_theme_stylebox_override("panel", style)
	chip.gui_input.connect(_on_slot_chip_input.bind(slot))
	slot_list.add_child(chip)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(row)

	var hero_icon := TextureRect.new()
	hero_icon.custom_minimum_size = Vector2(40, 40)
	hero_icon.texture = _get_hero_icon(Global.get_player_hero_id(slot))
	hero_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hero_icon)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.alignment = BoxContainer.ALIGNMENT_CENTER
	text_col.custom_minimum_size = Vector2(120, 0)
	text_col.add_theme_constant_override("separation", 0)
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(text_col)

	var title := Label.new()
	title.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(title)

	var hero_label := Label.new()
	hero_label.add_theme_font_override("font", UiTheme.FONT_BOLD)
	hero_label.add_theme_font_size_override("font_size", UiTheme.FS_L)
	hero_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(hero_label)

	var kind := OptionButton.new()
	kind.add_item("Bot", 0)
	kind.add_item("Mensch", 1)
	kind.item_selected.connect(_on_kind_selected.bind(slot))
	row.add_child(kind)

	# Reine Statusanzeige: Die Bereitschaft wird unten neben "Kampf
	# starten" gesetzt. Der CheckBox-Hintergrund wird bei Bereitschaft grün.
	var ready := CheckBox.new()
	ready.text = "Bereit"
	ready.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ready.focus_mode = Control.FOCUS_NONE
	ready.tooltip_text = "Anzeige: Bereitschaft dieses Slots"
	row.add_child(ready)

	slot_nodes[slot] = {
		"section": chip,
		"style": style,
		"title": title,
		"hero_icon": hero_icon,
		"hero_label": hero_label,
		"kind": kind,
		"ready": ready,
	}

func _build_showcase(parent: Control) -> void:
	showcase_panel = PanelContainer.new()
	showcase_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase_panel.size_flags_stretch_ratio = 1.6
	showcase_style = StyleBoxFlat.new()
	showcase_style.bg_color = Color(0.04, 0.06, 0.09, 0.98)
	showcase_style.set_border_width_all(2)
	showcase_style.border_color = UiTheme.GOLD
	showcase_style.set_corner_radius_all(14)
	showcase_style.content_margin_left = 18.0
	showcase_style.content_margin_right = 18.0
	showcase_style.content_margin_top = 14.0
	showcase_style.content_margin_bottom = 14.0
	showcase_panel.add_theme_stylebox_override("panel", showcase_style)
	parent.add_child(showcase_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	showcase_panel.add_child(row)

	# Linke Spalte: Name, Vorschau, Werte.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(SHOWCASE_PREVIEW_SIZE.x, 0)
	left.add_theme_constant_override("separation", 6)
	row.add_child(left)

	showcase_tag = Label.new()
	showcase_tag.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	showcase_tag.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	left.add_child(showcase_tag)

	showcase_name = Label.new()
	showcase_name.add_theme_font_override("font", UiTheme.FONT_DISPLAY)
	showcase_name.add_theme_font_size_override("font_size", UiTheme.FS_H1)
	left.add_child(showcase_name)

	showcase_role = Label.new()
	showcase_role.add_theme_font_size_override("font_size", UiTheme.FS_M)
	showcase_role.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	left.add_child(showcase_role)

	var frame := PanelContainer.new()
	frame.custom_minimum_size = SHOWCASE_PREVIEW_SIZE
	showcase_frame_style = StyleBoxFlat.new()
	showcase_frame_style.bg_color = Color(0.03, 0.045, 0.07, 1.0)
	showcase_frame_style.set_border_width_all(1)
	showcase_frame_style.border_color = Color(0.28, 0.38, 0.52, 0.9)
	showcase_frame_style.set_corner_radius_all(12)
	frame.add_theme_stylebox_override("panel", showcase_frame_style)
	left.add_child(frame)

	var canvas := Control.new()
	canvas.custom_minimum_size = SHOWCASE_PREVIEW_SIZE
	canvas.clip_contents = true
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(canvas)

	# Fußpunkt des Ebers: mittig, etwas unter der Mitte.
	var foot := Vector2(SHOWCASE_PREVIEW_SIZE.x * 0.5, SHOWCASE_PREVIEW_SIZE.y * 0.66)
	# Eber und Lötkolben hängen an einem gemeinsamen Knoten an den Füßen,
	# damit die Auswahl-Animation (HeroSelectCheer) beide zusammen bewegt.
	var feet_offset := Vector2(0.0, SHOWCASE_FEET_Y * SHOWCASE_PIG_SCALE)
	showcase_actor = Node2D.new()
	showcase_actor.position = foot + feet_offset
	canvas.add_child(showcase_actor)
	showcase_pig = PigModular.new()
	showcase_pig.position = -feet_offset
	showcase_pig.scale = Vector2.ONE * SHOWCASE_PIG_SCALE
	showcase_pig.animate = true
	showcase_pig.follow_parent_motion = false
	showcase_actor.add_child(showcase_pig)
	showcase_voxel = _attach_voxel_preview(showcase_pig)
	_enable_preview_drag_rotate(canvas, showcase_voxel)

	showcase_wand_pivot = Node2D.new()
	showcase_wand_pivot.position = -feet_offset
	showcase_wand_pivot.scale = Vector2.ONE * SHOWCASE_PIG_SCALE
	showcase_wand_pivot.rotation = -0.24
	# Beim Voxel-Eber steckt der Lötkolben schon im Arm.
	showcase_wand_pivot.visible = showcase_voxel == null
	showcase_actor.add_child(showcase_wand_pivot)
	showcase_wand = MagicWand.new()
	showcase_wand_pivot.add_child(showcase_wand)
	showcase_cheer = HeroSelectCheer.new()
	canvas.add_child(showcase_cheer)
	showcase_cheer.setup(showcase_actor, showcase_pig, showcase_voxel, SHOWCASE_PIG_SCALE)

	showcase_icon = TextureRect.new()
	showcase_icon.position = Vector2(12, 12)
	showcase_icon.size = Vector2(48, 48)
	showcase_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	showcase_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	showcase_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(showcase_icon)
	_build_showcase_clip_overlay(canvas)

	showcase_slot_label = Label.new()
	showcase_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	showcase_slot_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	showcase_slot_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	left.add_child(showcase_slot_label)

	for entry in [["hp", "LEBEN"], ["speed", "TEMPO"], ["ammo", "MUNITION"], ["rate", "FEUERRATE"]]:
		_add_showcase_stat(left, str(entry[0]), str(entry[1]))

	# Rechte Spalte: Beschreibung und Kit, scrollbar falls das Fenster klein ist.
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)

	var kit_col := VBoxContainer.new()
	kit_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kit_col.add_theme_constant_override("separation", 10)
	scroll.add_child(kit_col)

	showcase_desc = Label.new()
	showcase_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	showcase_desc.add_theme_font_size_override("font_size", UiTheme.FS_M)
	showcase_desc.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	kit_col.add_child(showcase_desc)

	showcase_kit = VBoxContainer.new()
	showcase_kit.add_theme_constant_override("separation", 10)
	kit_col.add_child(showcase_kit)

func _add_showcase_stat(parent: Control, key: String, caption: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	var label := Label.new()
	label.text = caption
	label.custom_minimum_size = Vector2(86, 0)
	label.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	row.add_child(label)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.min_value = 0.0
	bar.max_value = 1.0
	bar.custom_minimum_size = Vector2(0, 10)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.1, 0.13, 0.18, 1.0)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiTheme.CYAN
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)
	var value := Label.new()
	value.custom_minimum_size = Vector2(54, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.add_theme_font_size_override("font_size", UiTheme.FS_S)
	value.add_theme_color_override("font_color", UiTheme.TEXT)
	row.add_child(value)
	showcase_stats[key] = {"bar": bar, "value": value, "fill": fill}

func _build_hero_picker(parent: Control) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = 1.0
	# Mindestens drei Spalten, damit das Raster nicht zur Liste wird.
	panel.custom_minimum_size = Vector2(3 * HERO_TILE_SIZE.x + 2 * HERO_TILE_GAP + 32, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.06, 0.09, 0.98)
	style.set_border_width_all(1)
	style.border_color = Color(0.22, 0.3, 0.38, 0.9)
	style.set_corner_radius_all(14)
	style.content_margin_left = 14.0
	style.content_margin_right = 14.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	panel.add_child(col)

	hero_picker_heading = Label.new()
	hero_picker_heading.add_theme_font_override("font", UiTheme.FONT_BOLD)
	hero_picker_heading.add_theme_font_size_override("font_size", UiTheme.FS_L)
	hero_picker_heading.add_theme_color_override("font_color", UiTheme.GOLD)
	col.add_child(hero_picker_heading)

	hero_picker_hint = Label.new()
	hero_picker_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hero_picker_hint.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	hero_picker_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	col.add_child(hero_picker_hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	var grid_center := CenterContainer.new()
	grid_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_center.use_top_left = false
	scroll.add_child(grid_center)

	hero_grid = GridContainer.new()
	hero_grid.add_theme_constant_override("h_separation", HERO_TILE_GAP)
	hero_grid.add_theme_constant_override("v_separation", HERO_TILE_GAP)
	hero_grid.columns = 4
	grid_center.add_child(hero_grid)
	# Spaltenzahl folgt der verfügbaren Breite.
	scroll.resized.connect(_update_hero_grid_columns.bind(scroll))

	for hero_id in HERO_IDS:
		var hero: HeroData = Global.get_hero(hero_id)
		if hero == null:
			continue
		hero_grid.add_child(_create_hero_tile(hero))

func _update_hero_grid_columns(scroll: ScrollContainer) -> void:
	if hero_grid == null:
		return
	var usable := scroll.size.x - 12.0
	var cols := int(floor((usable + HERO_TILE_GAP) / (HERO_TILE_SIZE.x + HERO_TILE_GAP)))
	hero_grid.columns = clampi(cols, 2, 8)

func _make_tile_style(bg: Color, border: Color, width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(10)
	return style

func _create_hero_tile(hero: HeroData) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = HERO_TILE_SIZE
	btn.focus_mode = Control.FOCUS_NONE
	btn.set_meta("hero_id", hero.id)
	var tint := hero.color_tint
	var style_normal := _make_tile_style(Color(0.07, 0.09, 0.13, 1.0), Color(tint.r, tint.g, tint.b, 0.25), 1)
	var style_hover := _make_tile_style(Color(tint.r * 0.25, tint.g * 0.25, tint.b * 0.25, 1.0), Color(tint.r, tint.g, tint.b, 0.8), 2)
	var style_selected := _make_tile_style(Color(tint.r * 0.32, tint.g * 0.32, tint.b * 0.32, 1.0), UiTheme.GOLD, 3)
	for state in ["normal", "pressed", "disabled", "focus"]:
		btn.add_theme_stylebox_override(state, style_normal)
	btn.add_theme_stylebox_override("hover", style_hover)

	var content := VBoxContainer.new()
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_top = 8
	content.offset_bottom = -6
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 4)
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(content)

	var icon := TextureRect.new()
	icon.texture = _get_hero_icon(hero.id)
	icon.custom_minimum_size = Vector2(0, HERO_TILE_ICON)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(icon)

	var name_label := Label.new()
	name_label.text = hero.name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	name_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	name_label.add_theme_color_override("font_color", UiTheme.TEXT)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(name_label)

	# Kleine Slot-Nummern oben rechts: wer diesen Helden außerdem spielt.
	var slots_label := Label.new()
	slots_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	slots_label.offset_left = -60
	slots_label.offset_right = -6
	slots_label.offset_top = 3
	slots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	slots_label.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
	slots_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	slots_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(slots_label)

	btn.pressed.connect(_on_hero_tile_pressed.bind(hero.id))
	btn.mouse_entered.connect(_on_hero_tile_hover.bind(hero.id, true))
	btn.mouse_exited.connect(_on_hero_tile_hover.bind(hero.id, false))
	hero_tiles[hero.id] = {
		"button": btn,
		"name": name_label,
		"slots": slots_label,
		"style_normal": style_normal,
		"style_hover": style_hover,
		"style_selected": style_selected,
	}
	return btn

# Drehung pro Pixel Mausweg beim Ziehen über die Vorschau (Bogenmaß).
const PREVIEW_DRAG_ROTATE_SPEED: float = 0.012

# Vorschau-Fläche mit der Maus drehbar machen: linke Maustaste gedrückt
# halten und seitlich ziehen dreht den Voxel-Eber um die Hochachse,
# Doppelklick stellt die normale Ansicht wieder her.
func _enable_preview_drag_rotate(canvas: Control, sprite: Node) -> void:
	if canvas == null or sprite == null or not ("user_yaw" in sprite):
		return
	canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	canvas.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	canvas.tooltip_text = "Ziehen zum Drehen · Doppelklick setzt zurück"
	canvas.gui_input.connect(_on_preview_drag_input.bind(canvas, sprite))

func _on_preview_drag_input(event: InputEvent, canvas: Control, sprite: Node) -> void:
	if not is_instance_valid(sprite):
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			if mb.double_click:
				sprite.set("user_yaw", 0.0)
			canvas.accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var yaw: float = float(sprite.get("user_yaw")) + mm.relative.x * PREVIEW_DRAG_ROTATE_SPEED
			sprite.set("user_yaw", wrapf(yaw, -PI, PI))
			canvas.accept_event()

# Voxel-Eber an ein 2D-Vorschau-Schwein hängen, sofern der Voxel-Umbau im
# Projekt ist. Gibt den VoxelSprite zurück oder null.
func _attach_voxel_preview(pig: PigModular) -> Node:
	if not ResourceLoader.exists(VOXEL_SPRITE_SCRIPT_PATH) or not ResourceLoader.exists(VOXEL_BOAR_SCRIPT_PATH):
		return null
	if not ("voxel_mode" in pig):
		return null
	var script := load(VOXEL_SPRITE_SCRIPT_PATH) as Script
	if script == null:
		return null
	var sprite: Node = script.new()
	pig.set("voxel_mode", true)
	if "px_per_unit" in sprite:
		sprite.set("px_per_unit", 6.0)
	pig.add_child(sprite)
	return sprite

func _default_hero_edit_slot() -> int:
	if Global.network_mode and not Global.is_local_host():
		var local := Global.local_player_index
		if local >= 1 and local <= Global.player_count:
			return local
	return 1

func _on_slot_chip_input(event: InputEvent, slot: int) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if slot == _hero_edit_slot:
		return
	SoundManager.play_sound("click")
	_hero_edit_slot = slot
	_hero_hover_id = ""
	_refresh_hero_controls()

func _on_hero_tile_pressed(hero_id: String) -> void:
	if not Global.can_choose_hero(_hero_edit_slot):
		return
	_select_hero(_hero_edit_slot, hero_id)
	_play_hero_cheer(hero_id)

# Kleine Jubel-Animation + Grunzen der Klasse in der Großansicht.
func _play_hero_cheer(hero_id: String) -> void:
	if showcase_cheer == null:
		return
	var hero: HeroData = Global.get_hero(hero_id)
	var tint := hero.color_tint if hero != null else UiTheme.GOLD
	showcase_cheer.play(hero_id, tint)

func _on_hero_tile_hover(hero_id: String, entered: bool) -> void:
	if entered:
		_hero_hover_id = hero_id
	elif _hero_hover_id == hero_id:
		_hero_hover_id = ""
	_refresh_showcase()

func _refresh_hero_highlights() -> void:
	for i in range(1, Global.MAX_PLAYERS + 1):
		if not slot_nodes.has(i):
			continue
		var node: Dictionary = slot_nodes[i]
		var hero := Global.get_hero(Global.get_player_hero_id(i))
		var hero_label: Label = node["hero_label"]
		if hero != null:
			hero_label.text = hero.name.to_upper()
			hero_label.add_theme_color_override("font_color", hero.color_tint.lerp(Color.WHITE, 0.2))
		var style: StyleBoxFlat = node["style"]
		var editing := i == _hero_edit_slot
		style.border_color = UiTheme.GOLD if editing else Color(0.22, 0.3, 0.38, 0.8)
		style.bg_color = Color(0.09, 0.1, 0.08, 1.0) if editing else UiTheme.PLATE_SOLID

	var selected_id := Global.get_player_hero_id(_hero_edit_slot)
	var can := Global.can_choose_hero(_hero_edit_slot)
	for hero_id in hero_tiles.keys():
		var tile: Dictionary = hero_tiles[hero_id]
		var btn: Button = tile["button"]
		var is_selected: bool = hero_id == selected_id
		var base: StyleBoxFlat = tile["style_selected"] if is_selected else tile["style_normal"]
		for state in ["normal", "pressed", "disabled", "focus"]:
			btn.add_theme_stylebox_override(state, base)
		btn.add_theme_stylebox_override("hover", tile["style_selected"] if is_selected else tile["style_hover"])
		if is_selected:
			btn.modulate = Color(1, 1, 1, 1)
		else:
			btn.modulate = Color(1, 1, 1, 0.5 if not can else 0.92)
		# Andere Slots mit diesem Helden.
		var others: Array[String] = []
		for i in range(1, Global.player_count + 1):
			if i != _hero_edit_slot and Global.get_player_hero_id(i) == hero_id:
				others.append("P%d" % i)
		var slots_label: Label = tile["slots"]
		slots_label.text = " ".join(others)
	_refresh_showcase()

func _refresh_slot_visibility() -> void:
	for i in range(1, Global.MAX_PLAYERS + 1):
		if not slot_nodes.has(i):
			continue
		var section: Control = slot_nodes[i]["section"]
		section.visible = i <= Global.player_count
	if _hero_edit_slot > Global.player_count or _hero_edit_slot < 1:
		_hero_edit_slot = _default_hero_edit_slot()
	_preselect_own_slot()

# Online-Client: Die Lobby steht oft schon, bevor der Host den Slot zuteilt bzw.
# die Spielerzahl schickt; bis dahin ist Slot 1 (der Host) ausgewählt. Sobald der
# eigene Slot gültig ist, einmalig ihn auswählen, damit man direkt den eigenen
# Helden wählen kann. Danach bleibt die Auswahl beim Spieler.
func _preselect_own_slot() -> void:
	if _own_slot_preselected or not NetworkManager.is_client or Global.is_spectator:
		return
	var local := Global.local_player_index
	if local < 1 or local > Global.player_count:
		return
	_own_slot_preselected = true
	if _hero_edit_slot == local:
		return
	_hero_edit_slot = local
	_hero_hover_id = ""
	if hero_picker_heading != null:
		_refresh_hero_controls()

func _refresh_hero_controls() -> void:
	var can := Global.can_choose_hero(_hero_edit_slot)
	for hero_id in hero_tiles.keys():
		var btn: Button = hero_tiles[hero_id]["button"]
		btn.disabled = not can
		# Auch gesperrte Kacheln zeigen beim Hovern den Helden an.
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
	if hero_picker_heading != null:
		hero_picker_heading.text = "HELD WÄHLEN  ·  %s" % _slot_short_name(_hero_edit_slot)
	if hero_picker_hint != null:
		if can:
			hero_picker_hint.text = "Klick wählt, Hover zeigt den Helden links an. Oben einen anderen Slot anklicken, um dessen Held zu ändern."
		else:
			hero_picker_hint.text = "Diesen Slot kannst du nur ansehen. Wähle oben deinen eigenen Slot."
	_refresh_hero_highlights()

func _refresh_hero_stats_text() -> void:
	# Kein Tooltip auf den Helden-Icons: die Großansicht zeigt alle Werte.
	_showcase_signature = ""
	_refresh_showcase()

func _slot_short_name(slot: int) -> String:
	var custom := Global.get_custom_player_name(slot)
	var base := ("SPIELER %d" % slot) if not Global.is_bot_slot(slot) else ("BOT %d" % slot)
	if Global.network_mode and slot == Global.local_player_index and not Global.is_spectator:
		base += " (DU)"
	return base if custom.is_empty() else "%s · %s" % [base, custom.to_upper()]

# Größte Werte aller Helden, damit die Balken vergleichbar sind.
func _hero_stat_maxima() -> Dictionary:
	var result := {"hp": 1.0, "speed": 1.0, "ammo": 1.0, "rate": 0.01}
	for hero_id in HERO_IDS:
		var hero: HeroData = Global.get_hero(hero_id)
		if hero == null:
			continue
		result["hp"] = maxf(float(result["hp"]), float(Global.get_effective_base_hp(hero)))
		result["speed"] = maxf(float(result["speed"]), hero.base_speed)
		result["ammo"] = maxf(float(result["ammo"]), float(hero.base_ammo))
		result["rate"] = maxf(float(result["rate"]), 1.0 / maxf(0.01, hero.base_fire_rate_cooldown))
	return result

func _set_showcase_stat(key: String, value: float, maximum: float, text: String, color: Color) -> void:
	if not showcase_stats.has(key):
		return
	var entry: Dictionary = showcase_stats[key]
	var bar: ProgressBar = entry["bar"]
	bar.value = clampf(value / maxf(0.001, maximum), 0.0, 1.0)
	var value_label: Label = entry["value"]
	value_label.text = text
	var fill: StyleBoxFlat = entry["fill"]
	fill.bg_color = color

func _refresh_showcase() -> void:
	if showcase_name == null:
		return
	var slot := clampi(_hero_edit_slot, 1, Global.MAX_PLAYERS)
	var selected_id := Global.get_player_hero_id(slot)
	var hero_id := _hero_hover_id if not _hero_hover_id.is_empty() else selected_id
	var hero: HeroData = Global.get_hero(hero_id)
	if hero == null:
		return
	var look := Global.get_pig_appearance(slot)
	var parts := Global.get_pig_parts(slot)
	var signature := "%d|%s|%s|%s|%s|%s" % [
		slot, hero_id, selected_id, str(look), str(parts), str(Global.base_hp_percent) + str(Global.base_damage),
	]
	if signature == _showcase_signature:
		return
	_showcase_signature = signature

	var tint := hero.color_tint
	var previewing := hero_id != selected_id
	showcase_tag.text = "VORSCHAU" if previewing else "AKTIVER HELD  ·  %s" % _slot_short_name(slot)
	showcase_tag.add_theme_color_override("font_color", UiTheme.INFO if previewing else UiTheme.TEXT_MUTED)
	showcase_name.text = hero.name.to_upper()
	showcase_name.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.25))
	var attack_kind := "Nahkampf" if hero.is_melee() else "Fernkampf"
	showcase_role.text = "%s  ·  %s" % [attack_kind, hero.role]
	showcase_style.border_color = Color(tint.r, tint.g, tint.b, 0.85)
	showcase_frame_style.bg_color = Color(tint.r * 0.12, tint.g * 0.12, tint.b * 0.12, 1.0).lerp(Color(0.03, 0.045, 0.07, 1.0), 0.4)
	showcase_frame_style.border_color = Color(tint.r, tint.g, tint.b, 0.45)
	showcase_icon.texture = _get_hero_icon(hero.id)

	var team_tint := _character_team_tint(slot)
	showcase_pig.setup(look["fur"], look["eyes"], look["pants"])
	showcase_pig.set_outfit(hero.id)
	showcase_pig.set_team_color(team_tint)
	showcase_pig.set_tusk_shape(str(look.get("tusk_shape", "small")))
	showcase_pig.apply_parts(parts)
	if showcase_voxel != null and showcase_voxel.has_method("build_spec"):
		var boar_script := load(VOXEL_BOAR_SCRIPT_PATH) as Script
		if boar_script != null:
			var vspec: Dictionary = boar_script.call("spec_from_look", look, parts)
			vspec["outfit"] = hero.id
			if team_tint.a > 0.0:
				vspec["accent"] = team_tint
			showcase_voxel.call("build_spec", vspec)
	showcase_wand.setup(look["wand_tip_shape"], look["wand_tip_color"])
	showcase_wand.set_grip_color(team_tint)
	var player_name := Global.get_custom_player_name(slot)
	showcase_slot_label.text = player_name if not player_name.is_empty() else ""
	showcase_slot_label.visible = not player_name.is_empty()

	var maxima := _hero_stat_maxima()
	var hp := float(Global.get_effective_base_hp(hero))
	var hp_text := "%d" % int(hp)
	if hero.base_shield > 0:
		hp_text += " +%d" % hero.base_shield
	var stat_color := tint.lerp(UiTheme.CYAN, 0.35)
	_set_showcase_stat("hp", hp, float(maxima["hp"]), hp_text, stat_color)
	_set_showcase_stat("speed", hero.base_speed, float(maxima["speed"]), "%d" % int(hero.base_speed), stat_color)
	_set_showcase_stat("ammo", float(hero.base_ammo), float(maxima["ammo"]), "%d" % hero.base_ammo, stat_color)
	var rate := 1.0 / maxf(0.01, hero.base_fire_rate_cooldown)
	_set_showcase_stat("rate", rate, float(maxima["rate"]), "%.1f/s" % rate, stat_color)
	# Munition und Feuerrate gelten nur für Fernkämpfer.
	for key in ["ammo", "rate"]:
		var bar: ProgressBar = showcase_stats[key]["bar"]
		bar.get_parent().visible = not hero.is_melee()

	showcase_desc.text = hero.description
	_hide_showcase_clip()
	_clear_children(showcase_kit)
	if not hero.passive_desc.is_empty():
		_add_kit_entry("PASSIV", "", "", hero.passive_desc, tint, hero, "passive")
	_add_kit_entry("ANGRIFF", "LMB", "", Global.get_hero_attack_text(hero), tint, hero, "attack")
	if not hero.ability_name.is_empty():
		_add_kit_entry("FÄHIGKEIT", "RMB", "%s  ·  %ss" % [hero.ability_name, _fmt_seconds(hero.ability_cooldown)],
			Global.get_hero_ability_details(hero), tint, hero, "ability")
	var dash_label := hero.dash_name if not hero.dash_name.is_empty() else "Dash"
	if hero.dash_charges > 1:
		dash_label += "  ·  %d Ladungen" % hero.dash_charges
	_add_kit_entry("DASH", "SHIFT", dash_label, Global.get_hero_dash_details(hero), tint, hero, "dash")
	if hero.has_ult():
		_add_kit_entry("ULTI", "E", "%s  ·  %ss" % [hero.ult_name, _fmt_seconds(hero.ult_cooldown)],
			Global.get_hero_ult_details(hero), tint, hero, "ult")

func _fmt_seconds(value: float) -> String:
	if is_equal_approx(value, round(value)):
		return "%d" % int(round(value))
	return "%.1f" % value

func _add_kit_entry(kind: String, key: String, title: String, desc: String, tint: Color,
		hero: HeroData = null, ability_kind: String = "") -> void:
	# Eintrag = [Icon | Text]. Mit Clip: Hover hebt hervor und spielt den Clip
	# in der Großansicht links ab.
	var entry := PanelContainer.new()
	var entry_style := StyleBoxFlat.new()
	entry_style.bg_color = Color(tint.r, tint.g, tint.b, 0.0)
	entry_style.border_color = Color(tint.r, tint.g, tint.b, 0.0)
	entry_style.set_border_width_all(1)
	entry_style.set_corner_radius_all(8)
	entry_style.content_margin_left = 6.0
	entry_style.content_margin_right = 6.0
	entry_style.content_margin_top = 4.0
	entry_style.content_margin_bottom = 4.0
	entry.add_theme_stylebox_override("panel", entry_style)
	entry.mouse_filter = Control.MOUSE_FILTER_PASS
	showcase_kit.add_child(entry)
	var entry_row := HBoxContainer.new()
	entry_row.add_theme_constant_override("separation", 10)
	entry_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry.add_child(entry_row)
	var icon_tex: Texture2D = AbilityMedia.icon(hero.id, ability_kind) if hero != null else null
	if icon_tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = icon_tex
		icon_rect.custom_minimum_size = Vector2(44, 44)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry_row.add_child(icon_rect)
	else:
		# Platzhalter, damit alle Texte bündig stehen.
		var spacer := Control.new()
		spacer.custom_minimum_size = Vector2(44, 0)
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry_row.add_child(spacer)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entry_row.add_child(box)
	if hero != null and AbilityMedia.has_clip(hero.id, ability_kind):
		var clip_title := title.get_slice("  ·  ", 0) if not title.is_empty() else kind
		entry.tooltip_text = ""
		entry.mouse_entered.connect(func():
			entry_style.bg_color = Color(tint.r, tint.g, tint.b, 0.12)
			entry_style.border_color = Color(tint.r, tint.g, tint.b, 0.55)
			_show_showcase_clip(hero, ability_kind, "%s: %s" % [kind, clip_title], tint))
		entry.mouse_exited.connect(func():
			entry_style.bg_color = Color(tint.r, tint.g, tint.b, 0.0)
			entry_style.border_color = Color(tint.r, tint.g, tint.b, 0.0)
			_hide_showcase_clip("%s_%s" % [hero.id, ability_kind]))

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)

	var kind_label := Label.new()
	kind_label.text = kind
	kind_label.add_theme_font_override("font", UiTheme.FONT_BOLD)
	kind_label.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	kind_label.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.35))
	head.add_child(kind_label)

	if not key.is_empty():
		var badge := PanelContainer.new()
		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color = Color(0.12, 0.15, 0.2, 1.0)
		badge_style.border_color = Color(0.4, 0.48, 0.58, 1.0)
		badge_style.set_border_width_all(1)
		badge_style.set_corner_radius_all(4)
		badge_style.content_margin_left = 5.0
		badge_style.content_margin_right = 5.0
		badge.add_theme_stylebox_override("panel", badge_style)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(badge)
		var key_label := Label.new()
		key_label.text = key
		key_label.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
		key_label.add_theme_color_override("font_color", UiTheme.TEXT)
		badge.add_child(key_label)

	if not title.is_empty():
		var title_label := Label.new()
		title_label.text = title
		title_label.add_theme_font_override("font", UiTheme.FONT_BOLD)
		title_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
		title_label.add_theme_color_override("font_color", UiTheme.TEXT)
		head.add_child(title_label)

	var desc_label := Label.new()
	desc_label.text = desc
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	desc_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	box.add_child(desc_label)

# --- Fähigkeits-Clips in der Großansicht ---

func _build_showcase_clip_overlay(canvas: Control) -> void:
	showcase_clip_overlay = Control.new()
	showcase_clip_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	showcase_clip_overlay.size = SHOWCASE_PREVIEW_SIZE
	showcase_clip_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase_clip_overlay.visible = false
	canvas.add_child(showcase_clip_overlay)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.94)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.size = SHOWCASE_PREVIEW_SIZE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase_clip_overlay.add_child(shade)
	# Clips sind 16:9, über die volle Breite der Vorschau.
	var clip_size := Vector2(SHOWCASE_PREVIEW_SIZE.x, SHOWCASE_PREVIEW_SIZE.x * 9.0 / 16.0)
	var clip_top := (SHOWCASE_PREVIEW_SIZE.y - clip_size.y) * 0.5 + 12.0
	showcase_clip_player = VideoStreamPlayer.new()
	showcase_clip_player.position = Vector2(0.0, clip_top)
	showcase_clip_player.size = clip_size
	showcase_clip_player.expand = true
	showcase_clip_player.loop = true
	showcase_clip_player.volume_db = -80.0
	showcase_clip_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase_clip_overlay.add_child(showcase_clip_player)
	showcase_clip_icon = TextureRect.new()
	showcase_clip_icon.position = Vector2(12, 14)
	showcase_clip_icon.size = Vector2(52, 52)
	showcase_clip_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	showcase_clip_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	showcase_clip_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase_clip_overlay.add_child(showcase_clip_icon)
	showcase_clip_title = Label.new()
	showcase_clip_title.position = Vector2(74, 14)
	showcase_clip_title.size = Vector2(SHOWCASE_PREVIEW_SIZE.x - 84.0, 52)
	showcase_clip_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	showcase_clip_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	showcase_clip_title.add_theme_font_override("font", UiTheme.FONT_BOLD)
	showcase_clip_title.add_theme_font_size_override("font_size", UiTheme.FS_M)
	showcase_clip_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	showcase_clip_overlay.add_child(showcase_clip_title)

func _show_showcase_clip(hero: HeroData, ability_kind: String, title: String, tint: Color) -> void:
	if showcase_clip_player == null or hero == null:
		return
	var key := "%s_%s" % [hero.id, ability_kind]
	if key != _showcase_clip_key:
		var stream: VideoStream = AbilityMedia.clip(hero.id, ability_kind)
		if stream == null:
			return
		_showcase_clip_key = key
		showcase_clip_player.stop()
		showcase_clip_player.stream = stream
	showcase_clip_icon.texture = AbilityMedia.icon(hero.id, ability_kind)
	showcase_clip_title.text = title
	showcase_clip_title.add_theme_color_override("font_color", tint.lerp(Color.WHITE, 0.3))
	showcase_clip_overlay.visible = true
	if not showcase_clip_player.is_playing():
		showcase_clip_player.play()

## key leer = immer ausblenden, sonst nur, wenn genau dieser Clip läuft.
func _hide_showcase_clip(key: String = "") -> void:
	if showcase_clip_overlay == null:
		return
	if not key.is_empty() and key != _showcase_clip_key:
		return
	showcase_clip_overlay.visible = false
	if showcase_clip_player != null:
		showcase_clip_player.stop()

func _on_pig_parts_or_look_changed(_slot: int = 0) -> void:
	_showcase_signature = ""
	_refresh_showcase()


func _get_hero_icon(hero_id: String) -> Texture2D:
	if _hero_icon_cache.has(hero_id):
		return _hero_icon_cache[hero_id]
	var texture := CardMechanics.load_svg_texture("%shero_%s.svg" % [HERO_ICON_DIR, hero_id])
	_hero_icon_cache[hero_id] = texture
	return texture

func _hero_button_text(hero: HeroData) -> String:
	var effective_hp := Global.get_effective_base_hp(hero)
	return "%s\nHP %d  ·  DMG %d\n%s" % [
		hero.name, effective_hp, int(Global.base_damage), hero.ability_name,
	]

func _select_hero(slot: int, hero_id: String) -> void:
	if not Global.can_choose_hero(slot):
		return
	SoundManager.play_sound("click")
	Global.set_player_hero(slot, hero_id)
	if not Global.is_bot_slot(slot):
		Global.set_player_ready(slot, false)
	_refresh_hero_highlights()
	_update_titles()

	# Online: Host teilt die Änderung mit, Client schickt seine eigene Wahl zum Host.
	if Global.network_mode:
		if Global.is_local_host():
			NetworkManager.sync_lobby()
		else:
			NetworkManager.request_hero(hero_id)

func _on_kind_selected(item: int, slot: int) -> void:
	if not Global.is_local_host():
		_refresh_kind_options()
		return
	var kind: int = Global.PlayerKind.BOT if item == 0 else Global.PlayerKind.HUMAN
	if not Global.network_mode and slot >= 3 and kind == Global.PlayerKind.HUMAN:
		Global.set_player_kind(slot, Global.PlayerKind.BOT)
		status_label.text = "Lokal sind nur Spieler 1 und 2 menschlich steuerbar. Slots 3-6 sind Bots."
		_refresh_kind_options()
		return
	SoundManager.play_sound("click")
	# Wird ein belegter Mensch-Slot zum Bot, den Client sauber freigeben.
	if kind == Global.PlayerKind.BOT and Global.network_mode and NetworkManager.has_client_slot(slot):
		NetworkManager.kick_slot(slot)
	Global.set_player_kind(slot, kind)
	_refresh_kind_options()
	_update_status()

func _local_ready_slots() -> Array[int]:
	var slots: Array[int] = []
	if Global.is_spectator:
		return slots
	if not Global.network_mode:
		# Lokal können Slot 1 und optional Slot 2 von Menschen gesteuert
		# werden. Der Footer-Button meldet alle lokalen Menschen gemeinsam
		# bereit, damit niemand seinen Slot separat suchen muss.
		for slot_index in Global.get_active_player_indices():
			if Global.is_human_slot(slot_index):
				slots.append(slot_index)
		return slots
	var slot := Global.local_player_index
	if slot >= 1 and slot <= Global.player_count and not Global.is_bot_slot(slot):
		slots.append(slot)
	return slots

func _on_ready_pressed() -> void:
	var slots := _local_ready_slots()
	if slots.is_empty():
		return
	var all_ready := true
	for slot in slots:
		if not Global.can_control_slot(slot) or not Global.is_player_ready(slot):
			all_ready = false
			break
	var next_state := not all_ready
	SoundManager.play_sound("click")
	for slot in slots:
		Global.set_player_ready(slot, next_state)
		if Global.network_mode and not Global.is_local_host() and slot == Global.local_player_index:
			NetworkManager.send_ready_state(next_state)
	_refresh_ready_checks()
	_update_status()

func _refresh_ready_button() -> void:
	if ready_btn == null:
		return
	var slots := _local_ready_slots()
	var can_ready := not slots.is_empty()
	var all_ready := can_ready
	for slot in slots:
		if not Global.is_player_ready(slot):
			all_ready = false
			break
	ready_btn.disabled = not can_ready
	ready_btn.text = "BEREIT ✓" if all_ready else "BEREIT"
	if not can_ready:
		ready_btn.tooltip_text = "Zuschauer können sich nicht bereit melden."
	elif slots.size() > 1:
		ready_btn.tooltip_text = "Bereitschaft aller lokalen Spieler umschalten"
	else:
		ready_btn.tooltip_text = "Bereitschaft für Slot %d umschalten" % slots[0]
	var style: StyleBoxFlat = _ready_button_on if all_ready else _ready_button_off
	ready_btn.add_theme_stylebox_override("normal", style)
	ready_btn.add_theme_stylebox_override("hover", style)
	ready_btn.add_theme_stylebox_override("pressed", style)
	ready_btn.add_theme_stylebox_override("disabled", _ready_button_off)
	ready_btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var font_color: Color = Color(0.86, 1.0, 0.89, 1.0) if all_ready else Color(0.92, 0.95, 1.0, 1.0)
	ready_btn.add_theme_color_override("font_color", font_color)
	ready_btn.add_theme_color_override("font_hover_color", font_color)
	ready_btn.add_theme_color_override("font_pressed_color", font_color)
	ready_btn.add_theme_color_override("font_disabled_color", Color(0.48, 0.53, 0.62, 1.0))

func _apply_ready_display_style(check: CheckBox, is_ready: bool) -> void:
	var style: StyleBoxFlat = _ready_display_on if is_ready else _ready_display_off
	check.add_theme_stylebox_override("normal", style)
	check.add_theme_stylebox_override("hover", style)
	check.add_theme_stylebox_override("pressed", style)
	check.add_theme_stylebox_override("disabled", style)
	check.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var font_color: Color = Color(0.82, 1.0, 0.85, 1.0) if is_ready else Color(0.70, 0.76, 0.86, 1.0)
	check.add_theme_color_override("font_color", font_color)
	check.add_theme_color_override("font_hover_color", font_color)
	check.add_theme_color_override("font_pressed_color", font_color)
	check.add_theme_color_override("font_disabled_color", font_color)

func _on_lobby_state_changed() -> void:
	_sync_from_global()

func _on_level_modifiers_changed() -> void:
	_refresh_modifier_controls()
	_update_status()

func _on_slot_assigned(slot: int) -> void:
	_sync_from_global()
	# Nach dem Beitritt das gespeicherte Profil einmalig an den Host senden,
	# damit der eigene Charakter sofort für alle sichtbar ist.
	if slot >= 1 and NetworkManager.is_client and slot == Global.local_player_index:
		_preselect_own_slot()
		var look := Global.get_pig_appearance(slot)
		NetworkManager.request_player_name(Global.get_custom_player_name(slot))
		NetworkManager.request_melee_weapon(Global.get_melee_weapon(slot))
		NetworkManager.request_pig_parts(Global.get_pig_parts(slot))
		AchievementManager.apply_local_title()
		NetworkManager.request_pig_appearance(
			look["fur"],
			look["eyes"],
			look["pants"],
			look["wand_tip_shape"],
			look["wand_tip_color"],
			look["shot_color"],
			str(look["tusk_shape"])
		)

func _refresh_ready_checks() -> void:
	for i in range(1, Global.MAX_PLAYERS + 1):
		if not slot_nodes.has(i):
			continue
		var check: CheckBox = slot_nodes[i]["ready"]
		var bot := Global.is_bot_slot(i)
		var is_ready := Global.is_player_ready(i)
		check.set_pressed_no_signal(is_ready)
		check.disabled = false
		if bot:
			check.text = "Bot ist bereit"
		elif is_ready:
			check.text = "Bereit"
		else:
			check.text = "Nicht bereit"
		_apply_ready_display_style(check, is_ready)
	_refresh_ready_button()

func _refresh_kind_options() -> void:
	for i in range(1, Global.MAX_PLAYERS + 1):
		if not slot_nodes.has(i):
			continue
		var opt: OptionButton = slot_nodes[i]["kind"]
		opt.visible = i >= 2 and i <= Global.player_count
		opt.selected = 0 if Global.is_bot_slot(i) else 1
		opt.disabled = not Global.is_local_host() or Global.is_bot_test_active()

# --- Charakteranpassung ---

func _build_character_tab() -> void:
	_character_ui_ready = false
	_character_slot_signature = ""
	_clear_children(character_tab)

	# Das Panel füllt die Reiterhöhe. Gescrollt wird nur die rechte Optionsspalte,
	# damit die Charaktervorschau links immer sichtbar bleibt.
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(770, 0)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.06, 0.08, 0.12, 0.98)
	panel_style.set_corner_radius_all(16)
	panel_style.border_width_left = 2
	panel_style.border_width_top = 2
	panel_style.border_width_right = 2
	panel_style.border_width_bottom = 2
	panel_style.border_color = Color(1.0, 0.78, 0.32, 0.75)
	panel.add_theme_stylebox_override("panel", panel_style)
	character_tab.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var main_row := HBoxContainer.new()
	main_row.add_theme_constant_override("separation", 28)
	margin.add_child(main_row)

	# Linke Seite: lebendige Vorschau des gewählten Spieler-Slots.
	var preview_column := VBoxContainer.new()
	preview_column.custom_minimum_size = Vector2(280, 0)
	preview_column.add_theme_constant_override("separation", 8)
	main_row.add_child(preview_column)

	var preview_title := Label.new()
	preview_title.text = "CHARAKTERVORSCHAU"
	preview_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_title.add_theme_font_size_override("font_size", UiTheme.FS_XL)
	preview_title.add_theme_color_override("font_color", UiTheme.GOLD)
	preview_column.add_child(preview_title)

	var preview_frame := PanelContainer.new()
	preview_frame.custom_minimum_size = Vector2(280, 280)
	var preview_style := StyleBoxFlat.new()
	preview_style.bg_color = Color(0.03, 0.045, 0.07, 1.0)
	preview_style.set_corner_radius_all(14)
	preview_style.border_width_left = 2
	preview_style.border_width_top = 2
	preview_style.border_width_right = 2
	preview_style.border_width_bottom = 2
	preview_style.border_color = Color(0.28, 0.38, 0.52, 0.9)
	preview_frame.add_theme_stylebox_override("panel", preview_style)
	preview_column.add_child(preview_frame)

	var preview_canvas := Control.new()
	preview_canvas.custom_minimum_size = Vector2(280, 280)
	preview_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.add_child(preview_canvas)

	character_preview = PigModular.new()
	character_preview.position = Vector2(140, 176)
	character_preview.scale = Vector2(4.4, 4.4)
	character_preview.animate = true
	character_preview.follow_parent_motion = false
	preview_canvas.add_child(character_preview)
	# Voxel-Eber als Vorschau; das 2D-Schwein liefert nur noch Position/Größe.
	character_preview.voxel_mode = true
	character_preview_voxel = VoxelSprite.new()
	character_preview_voxel.px_per_unit = 6.0
	character_preview.add_child(character_preview_voxel)
	_enable_preview_drag_rotate(preview_canvas, character_preview_voxel)

	character_preview_wand_pivot = Node2D.new()
	character_preview_wand_pivot.position = Vector2(140, 176)
	character_preview_wand_pivot.scale = Vector2(4.4, 4.4)
	character_preview_wand_pivot.rotation = -0.24
	preview_canvas.add_child(character_preview_wand_pivot)

	character_preview_wand = MagicWand.new()
	character_preview_wand_pivot.add_child(character_preview_wand)
	character_preview_wand_pivot.visible = false   # Lötkolben steckt im Voxel-Arm

	character_hero_icon = TextureRect.new()
	character_hero_icon.position = Vector2(14, 14)
	character_hero_icon.size = Vector2(54, 54)
	character_hero_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	character_hero_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	character_hero_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_canvas.add_child(character_hero_icon)

	character_slot_label = Label.new()
	character_slot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	character_slot_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	character_slot_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	preview_column.add_child(character_slot_label)
	_add_character_melee_tiles(preview_column)

	# Rechte Seite: Slot-Auswahl und Farbauswahl, eigenständig scrollbar.
	var controls_scroll := ScrollContainer.new()
	controls_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main_row.add_child(controls_scroll)

	var controls_margin := MarginContainer.new()
	controls_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_margin.add_theme_constant_override("margin_right", 12)   # Platz für die Scrollleiste
	controls_scroll.add_child(controls_margin)

	var controls := VBoxContainer.new()
	controls.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_theme_constant_override("separation", 12)
	controls_margin.add_child(controls)

	var heading := Label.new()
	heading.text = "CHARAKTER ANPASSEN"
	heading.add_theme_font_size_override("font_size", UiTheme.FS_XL)
	heading.add_theme_color_override("font_color", Color(1.0, 0.9, 0.7))
	controls.add_child(heading)

	character_hint = Label.new()
	character_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	character_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	character_hint.add_theme_color_override("font_color", Color(0.65, 0.70, 0.78))
	controls.add_child(character_hint)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 12)
	controls.add_child(slot_row)

	var slot_caption := Label.new()
	slot_caption.text = "SPIELER-SLOT"
	slot_caption.add_theme_font_size_override("font_size", UiTheme.FS_M)
	slot_caption.add_theme_color_override("font_color", UiTheme.TEXT)
	slot_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	slot_row.add_child(slot_caption)

	character_slot_option = OptionButton.new()
	character_slot_option.custom_minimum_size = Vector2(220, 36)
	character_slot_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	character_slot_option.item_selected.connect(_on_character_slot_selected)
	slot_row.add_child(character_slot_option)

	fur_picker = ColorPickerButton.new()
	eye_picker = ColorPickerButton.new()
	pants_picker = ColorPickerButton.new()
	wand_tip_picker = ColorPickerButton.new()
	shot_color_picker = ColorPickerButton.new()
	_add_character_name_row(controls)
	_add_character_title_row(controls)
	_add_character_color_row(controls, "Fellfarbe", "Grundfarbe von Kopf, Körper und Ohren.", fur_picker)
	_add_character_color_row(controls, "Augenfarbe", "Farbe der Iris. Die Augen bleiben weiß umrandet.", eye_picker)
	_add_character_color_row(controls, "Hosenfarbe", "Farbe von Hose oder Rock inklusive Gürtel.", pants_picker)
	_add_character_tusk_row(controls)
	_add_character_parts_section(controls)
	_add_character_shape_row(controls)
	_add_character_color_row(controls, "Lötspitzen-Glut", "Farbe, in der die Spitze des Lötkolbens glüht.", wand_tip_picker)
	_add_character_color_row(controls, "Basis-Schuss", "Farbe der normalen Projektile, bevor Karten sie verändern.", shot_color_picker)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 2)
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	controls.add_child(spacer)

	var reset_button := Button.new()
	reset_button.text = "STANDARD-CHARAKTER ZURÜCKSETZEN"
	reset_button.custom_minimum_size = Vector2(0, 38)
	reset_button.pressed.connect(_on_reset_character_colors)
	controls.add_child(reset_button)

	_character_ui_ready = true

func _add_character_color_row(parent: VBoxContainer, title: String, description: String, picker: ColorPickerButton) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 1)
	row.add_child(text_column)

	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	title_label.add_theme_color_override("font_color", UiTheme.TEXT)
	text_column.add_child(title_label)

	var desc_label := Label.new()
	desc_label.text = description
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	desc_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	text_column.add_child(desc_label)

	picker.custom_minimum_size = Vector2(120, 42)
	picker.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	picker.edit_alpha = false
	picker.color_changed.connect(_on_character_color_changed)
	row.add_child(picker)

func _add_character_shape_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)

	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 1)
	row.add_child(text_column)

	var title_label := Label.new()
	title_label.text = "Spitzenform"
	title_label.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	title_label.add_theme_color_override("font_color", UiTheme.TEXT)
	text_column.add_child(title_label)

	var desc_label := Label.new()
	desc_label.text = "Form der Lötspitze, z. B. Kegel, Meißel, Kugel oder Diamant."
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	desc_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	text_column.add_child(desc_label)

	wand_shape_option = OptionButton.new()
	wand_shape_option.custom_minimum_size = Vector2(120, 42)
	wand_shape_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in range(Global.WAND_TIP_SHAPES.size()):
		var shape: String = Global.WAND_TIP_SHAPES[i]
		wand_shape_option.add_item(Global.get_wand_tip_shape_label(shape), i)
	wand_shape_option.item_selected.connect(_on_character_wand_shape_changed)
	row.add_child(wand_shape_option)

func _add_character_text_column(row: HBoxContainer, title: String, description: String) -> void:
	var text_column := VBoxContainer.new()
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_column.add_theme_constant_override("separation", 1)
	row.add_child(text_column)

	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	title_label.add_theme_color_override("font_color", UiTheme.TEXT)
	text_column.add_child(title_label)

	var desc_label := Label.new()
	desc_label.text = description
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", UiTheme.FS_XS)
	desc_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	text_column.add_child(desc_label)

func _add_character_name_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	_add_character_text_column(row, "Benutzername", "Wird in Lobby und Spielstand angezeigt (max. %d Zeichen)." % Global.PLAYER_NAME_MAX_LENGTH)

	player_name_edit = LineEdit.new()
	player_name_edit.custom_minimum_size = Vector2(180, 38)
	player_name_edit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	player_name_edit.max_length = Global.PLAYER_NAME_MAX_LENGTH
	player_name_edit.placeholder_text = "Name eingeben"
	player_name_edit.text_submitted.connect(_on_player_name_submitted)
	player_name_edit.focus_exited.connect(_commit_player_name)
	row.add_child(player_name_edit)

func _add_character_title_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	_add_character_text_column(row, "Titel", "Steht unter deinem Namen. Mehr Titel per Erfolg.")

	title_option = OptionButton.new()
	title_option.custom_minimum_size = Vector2(180, 38)
	title_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_option.item_selected.connect(_on_character_title_selected)
	row.add_child(title_option)

	var achievements_button := Button.new()
	achievements_button.text = "ERFOLGE"
	achievements_button.tooltip_text = "Alle Erfolge, Fortschritt und Belohnungen ansehen."
	achievements_button.custom_minimum_size = Vector2(110, 38)
	achievements_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	achievements_button.pressed.connect(_open_achievements_screen)
	row.add_child(achievements_button)

func _refresh_character_title_option(look_slot: int, can_customize: bool) -> void:
	if title_option == null:
		return
	title_option.clear()
	_title_option_ids.clear()
	var own := look_slot == Global.local_player_index and not Global.is_bot_slot(look_slot)
	if not own:
		# Fremde Slots (Hot-Seat, Bots) zeigen nur ihren Titel; Titel gehören zum eigenen Profil.
		var text := Global.get_player_title_text(look_slot)
		title_option.add_item(text if not text.is_empty() else "– kein Titel –")
		_title_option_ids.append(Global.get_player_title(look_slot))
		title_option.disabled = true
		title_option.tooltip_text = "Titel gehören zum Erfolgsprofil dieses PCs und gelten nur für deinen eigenen Slot (Slot %d)." % Global.local_player_index
		return
	title_option.add_item("– kein Titel –")
	_title_option_ids.append("")
	for entry in AchievementManager.get_unlocked_titles():
		title_option.add_item(str(entry[1]))
		_title_option_ids.append(str(entry[0]))
	title_option.select(maxi(0, _title_option_ids.find(AchievementManager.selected_title)))
	title_option.disabled = not can_customize
	title_option.tooltip_text = "%d von %d Erfolgen freigeschaltet." % [
		AchievementManager.get_unlocked_count(), AchievementManager.get_achievements().size(),
	]

func _on_character_title_selected(index: int) -> void:
	if _updating_character_ui or index < 0 or index >= _title_option_ids.size():
		return
	SoundManager.play_sound("click")
	AchievementManager.set_selected_title(_title_option_ids[index])

func _open_achievements_screen() -> void:
	SoundManager.play_sound("click")
	if _achievements_screen == null:
		_achievements_screen = AchievementsScreen.new()
		_achievements_screen.name = "AchievementsScreen"
		add_child(_achievements_screen)
	_achievements_screen.open_screen()

## Markiert gesperrte Einträge (Erfolge) in einer Auswahlliste: Schloss vor dem
## Namen, nicht wählbar, Tooltip mit dem nötigen Erfolg.
func _apply_option_locks(option: OptionButton, category: String, ids: Array, labels: Array) -> void:
	for i in range(mini(option.item_count, ids.size())):
		var locked := AchievementManager.is_option_locked(category, str(ids[i]))
		option.set_item_text(i, ("🔒 " if locked else "") + str(labels[i]))
		option.set_item_disabled(i, locked)
		option.set_item_tooltip(i, AchievementManager.get_lock_hint(category, str(ids[i])) if locked else "")

func _refresh_character_locks() -> void:
	if tusk_shape_option:
		var tusk_labels: Array = []
		for shape in Global.TUSK_SHAPES:
			tusk_labels.append(Global.get_tusk_shape_label(shape))
		_apply_option_locks(tusk_shape_option, "tusk", Global.TUSK_SHAPES, tusk_labels)
	if wand_shape_option:
		var tip_labels: Array = []
		for shape in Global.WAND_TIP_SHAPES:
			tip_labels.append(Global.get_wand_tip_shape_label(shape))
		_apply_option_locks(wand_shape_option, "tip", Global.WAND_TIP_SHAPES, tip_labels)
	for key in part_options.keys():
		var ids: Array = []
		var labels: Array = []
		for entry in PigModular.PART_OPTIONS[key]:
			ids.append(str(entry[0]))
			labels.append(str(entry[1]))
		_apply_option_locks(part_options[key], str(key), ids, labels)

func _add_character_tusk_row(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	parent.add_child(row)
	_add_character_text_column(row, "Hauer", "Form der Eberhauer: Klein, Lang, Säbel, Doppelt oder Stummel.")

	tusk_shape_option = OptionButton.new()
	tusk_shape_option.custom_minimum_size = Vector2(120, 42)
	tusk_shape_option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i in range(Global.TUSK_SHAPES.size()):
		tusk_shape_option.add_item(Global.get_tusk_shape_label(Global.TUSK_SHAPES[i]), i)
	tusk_shape_option.item_selected.connect(_on_character_tusk_shape_changed)
	row.add_child(tusk_shape_option)

# Baukasten: Körperform, Gesichtsteile, Frisur, Kleidung und Schwanz.
const CHARACTER_PART_LABELS: Dictionary = {
	"gender": "Körperbau", "body": "Körperform", "eyes": "Augen", "snout": "Rüssel", "nose": "Nasenlöcher",
	"ears": "Ohren", "hair": "Frisur", "top": "Oberteil", "bottom": "Unterteil",
	"tail": "Schwanz",
}

func _add_character_parts_section(parent: VBoxContainer) -> void:
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	parent.add_child(header)
	_add_character_text_column(header, "Aussehen", "Körperbau (männlich oder weiblich), Körperform, Gesicht, Frisur, Kleidung und Schwanz frei kombinieren. Gilt für jede Klasse.")
	var random_button := Button.new()
	random_button.text = "ZUFÄLLIG"
	random_button.tooltip_text = "Alle Teile neu würfeln. Farben und Körperbau bleiben."
	random_button.custom_minimum_size = Vector2(120, 38)
	random_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	random_button.pressed.connect(_on_character_parts_randomize)
	header.add_child(random_button)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	parent.add_child(grid)

	part_options.clear()
	for key in ["gender", "body", "eyes", "snout", "nose", "ears", "hair", "top", "bottom", "tail"]:
		var option := OptionButton.new()
		option.custom_minimum_size = Vector2(200, 32)
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for entry in PigModular.PART_OPTIONS[key]:
			option.add_item(str(entry[1]))
		option.item_selected.connect(func(_index: int): _commit_character_parts())
		_add_character_grid_row(grid, str(CHARACTER_PART_LABELS[key]), option)
		part_options[key] = option
		match key:
			"eyes":
				part_eye_size_slider = _make_character_part_slider(PigModular.SIZE_MIN, PigModular.SIZE_MAX, 0.05)
				_add_character_grid_row(grid, "Augengröße", part_eye_size_slider)
			"snout":
				part_snout_size_slider = _make_character_part_slider(PigModular.SIZE_MIN, PigModular.SIZE_MAX, 0.05)
				_add_character_grid_row(grid, "Rüsselgröße", part_snout_size_slider)
			"hair":
				hair_color_picker = _make_character_part_picker()
				_add_character_grid_row(grid, "Haarfarbe", hair_color_picker)
			"top":
				top_color_picker = _make_character_part_picker()
				_add_character_grid_row(grid, "Oberteil-Farbe", top_color_picker)
			"bottom":
				var belt_row := HBoxContainer.new()
				belt_row.add_theme_constant_override("separation", 8)
				part_belt_check = CheckButton.new()
				part_belt_check.tooltip_text = "Gürtel tragen"
				part_belt_check.toggled.connect(func(_pressed: bool): _commit_character_parts())
				belt_row.add_child(part_belt_check)
				part_belt_slider = _make_character_part_slider(PigModular.BELT_WIDTH_MIN, PigModular.BELT_WIDTH_MAX, 0.1)
				part_belt_slider.tooltip_text = "Gürteldicke"
				part_belt_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				belt_row.add_child(part_belt_slider)
				_add_character_grid_row(grid, "Gürtel", belt_row)
			"tail":
				var tail_row := HBoxContainer.new()
				tail_row.add_theme_constant_override("separation", 8)
				part_tail_side_option = OptionButton.new()
				part_tail_side_option.add_item("Links")
				part_tail_side_option.add_item("Rechts")
				part_tail_side_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				part_tail_side_option.item_selected.connect(func(_index: int): _commit_character_parts())
				tail_row.add_child(part_tail_side_option)
				part_tail_visible_check = CheckButton.new()
				part_tail_visible_check.text = "Sichtbar"
				part_tail_visible_check.toggled.connect(func(_pressed: bool): _commit_character_parts())
				tail_row.add_child(part_tail_visible_check)
				_add_character_grid_row(grid, "Schwanzseite", tail_row)

	_parts_send_timer = Timer.new()
	_parts_send_timer.one_shot = true
	_parts_send_timer.wait_time = 0.2
	_parts_send_timer.timeout.connect(_send_character_parts)
	parent.add_child(_parts_send_timer)

func _add_character_grid_row(grid: GridContainer, title: String, control: Control) -> void:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	label.add_theme_color_override("font_color", UiTheme.TEXT)
	grid.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(control)

func _make_character_part_slider(min_value: float, max_value: float, step: float) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.custom_minimum_size = Vector2(160, 28)
	slider.value_changed.connect(func(_value: float): _commit_character_parts())
	return slider

func _make_character_part_picker() -> ColorPickerButton:
	var picker := ColorPickerButton.new()
	picker.custom_minimum_size = Vector2(120, 32)
	picker.edit_alpha = false
	picker.color_changed.connect(func(_color: Color): _commit_character_parts())
	return picker

## Liest alle Baukasten-Steuerelemente in ein Teile-Dictionary.
func _character_parts_from_ui() -> Dictionary:
	var parts := {}
	for key in part_options.keys():
		var option: OptionButton = part_options[key]
		var list: Array = PigModular.PART_OPTIONS[key]
		parts[key] = str(list[clampi(option.selected, 0, list.size() - 1)][0])
	parts["eye_size"] = part_eye_size_slider.value
	parts["snout_size"] = part_snout_size_slider.value
	parts["belt"] = part_belt_check.button_pressed
	parts["belt_width"] = part_belt_slider.value
	parts["tail_side"] = -1.0 if part_tail_side_option.selected == 0 else 1.0
	parts["tail_visible"] = part_tail_visible_check.button_pressed
	parts["hair_color"] = hair_color_picker.color
	# Solange niemand die Haarfarbe anfasst, bleibt sie "automatisch" (folgt dem Fell).
	var stored: Color = Global.get_pig_parts(_character_slot).get("hair_color", Color(0, 0, 0, 0))
	if stored.a <= 0.0 and hair_color_picker.color.is_equal_approx(fur_picker.color.darkened(0.18)):
		parts["hair_color"] = Color(0, 0, 0, 0)
	parts["top_color"] = top_color_picker.color
	return parts

## Stellt die Baukasten-Steuerelemente auf die Teile eines Slots (ohne Signale
## auszuwerten: Aufrufer setzt _updating_character_ui).
func _refresh_character_parts_ui(parts: Dictionary, can_customize: bool) -> void:
	if part_options.is_empty():
		return
	for key in part_options.keys():
		var option: OptionButton = part_options[key]
		var list: Array = PigModular.PART_OPTIONS[key]
		var index := 0
		for i in range(list.size()):
			if str(list[i][0]) == str(parts.get(key, "")):
				index = i
				break
		option.select(index)
		option.disabled = not can_customize
	part_eye_size_slider.set_value_no_signal(float(parts.get("eye_size", 1.0)))
	part_snout_size_slider.set_value_no_signal(float(parts.get("snout_size", 1.0)))
	part_belt_check.set_pressed_no_signal(bool(parts.get("belt", true)))
	part_belt_slider.set_value_no_signal(float(parts.get("belt_width", 2.7)))
	part_tail_side_option.select(0 if float(parts.get("tail_side", -1.0)) < 0.0 else 1)
	part_tail_visible_check.set_pressed_no_signal(bool(parts.get("tail_visible", true)))
	# Haarfarbe "automatisch" (Alpha 0) zeigt den aus dem Fell abgeleiteten Ton.
	var hair: Color = parts.get("hair_color", Color(0, 0, 0, 0))
	if hair.a <= 0.0:
		hair = fur_picker.color.darkened(0.18)
	hair_color_picker.color = hair
	top_color_picker.color = parts.get("top_color", PigModular.DEFAULT_TOP_COLOR)
	for control: Control in [part_eye_size_slider, part_snout_size_slider, part_belt_slider]:
		(control as Range).editable = can_customize
	for button: BaseButton in [part_belt_check, part_tail_side_option, part_tail_visible_check, hair_color_picker, top_color_picker]:
		button.disabled = not can_customize

func _commit_character_parts() -> void:
	if _updating_character_ui or not _character_ui_ready:
		return
	var slot := _character_slot
	if not _can_customize_character_slot(slot):
		return
	Global.set_pig_parts(slot, _character_parts_from_ui())
	if NetworkManager.is_client and slot == Global.local_player_index and _parts_send_timer:
		_parts_send_timer.start()

func _send_character_parts() -> void:
	if NetworkManager.is_client and Global.local_player_index >= 1:
		NetworkManager.request_pig_parts(Global.get_pig_parts(Global.local_player_index))

func _on_character_parts_randomize() -> void:
	var slot := _character_slot
	if not _can_customize_character_slot(slot):
		return
	SoundManager.play_sound("click")
	# Gesperrte Teile (Erfolge) fallen beim Würfeln auf den Standard zurück.
	Global.set_pig_parts(slot, AchievementManager.filter_locked_parts(PigModular.random_parts(Global.get_pig_parts(slot))))
	_refresh_character_tab()
	if NetworkManager.is_client and slot == Global.local_player_index:
		_send_character_parts()

func _add_character_melee_tiles(_parent: VBoxContainer) -> void:
	# Die Nahkampfwaffe gehört jetzt fest zum Helden (Klinge: Schwert,
	# Bastion: Hammer, Phantom: Lötkolben). Die Auswahl entfällt.
	return

func _add_character_melee_tiles_legacy(parent: VBoxContainer) -> void:
	var caption := Label.new()
	caption.text = "NAHKAMPFWAFFE [E]"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", UiTheme.FS_M)
	caption.add_theme_color_override("font_color", UiTheme.TEXT)
	parent.add_child(caption)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	parent.add_child(row)
	melee_weapon_tiles.clear()
	for i in range(Global.MELEE_WEAPONS.size()):
		var tile = MeleeWeaponTileScript.new(Global.MELEE_WEAPONS[i])
		tile.pressed.connect(_on_character_melee_weapon_changed.bind(i))
		row.add_child(tile)
		melee_weapon_tiles.append(tile)

func _update_melee_weapon_tiles(weapon_id: String) -> void:
	for tile in melee_weapon_tiles:
		tile.set_selected(tile.weapon_id == weapon_id)

func _on_character_melee_weapon_changed(index: int) -> void:
	if _updating_character_ui or not _character_ui_ready:
		return
	var slot := _character_slot
	if not _can_customize_character_slot(slot):
		return
	var weapon_id: String = Global.MELEE_WEAPONS[clampi(index, 0, Global.MELEE_WEAPONS.size() - 1)]
	Global.set_melee_weapon(slot, weapon_id)
	_update_melee_weapon_tiles(weapon_id)
	if NetworkManager.is_client and slot == Global.local_player_index:
		NetworkManager.request_melee_weapon(weapon_id)

func _character_slots() -> Array[int]:
	var slots: Array[int] = []
	if Global.is_spectator:
		return slots
	for slot in Global.get_active_player_indices():
		if Global.can_control_slot(slot):
			slots.append(slot)
	return slots

func _can_customize_character_slot(slot: int) -> bool:
	if slot < 1 or slot > Global.MAX_PLAYERS or Global.is_spectator:
		return false
	if not Global.is_active_slot(slot):
		return false
	return Global.can_control_slot(slot)

func _character_kind_text(slot: int) -> String:
	return "Bot" if Global.is_bot_slot(slot) else "Mensch"

func _refresh_character_slot_options() -> void:
	if character_slot_option == null:
		return

	var slots := _character_slots()
	var signature_parts: Array[String] = []
	for slot in slots:
		signature_parts.append("%d:%s" % [slot, _character_kind_text(slot)])
	var signature := "|".join(signature_parts)
	if signature != _character_slot_signature:
		_character_slot_signature = signature
		_updating_character_ui = true
		character_slot_option.clear()
		for slot in slots:
			character_slot_option.add_item("Slot %d · %s" % [slot, _character_kind_text(slot)], slot)
		_updating_character_ui = false

	if slots.is_empty():
		_character_slot = 0
		character_slot_option.disabled = true
		return

	character_slot_option.disabled = false
	if not slots.has(_character_slot):
		_character_slot = Global.local_player_index if slots.has(Global.local_player_index) else slots[0]

	for i in range(character_slot_option.item_count):
		if character_slot_option.get_item_id(i) == _character_slot:
			character_slot_option.select(i)
			break

# Vorschau in Teamfarbe, sobald ein Team-Modus gewählt ist (wie im Spiel).
func _character_team_tint(slot: int) -> Color:
	if not Global.is_team_mode() or slot < 1:
		return Color(0.0, 0.0, 0.0, 0.0)
	return Global.get_team_color(Global.get_team_for_slot(slot))

func _refresh_character_tab() -> void:
	if not _character_ui_ready:
		return

	_refresh_character_slot_options()
	var slots := _character_slots()
	var can_customize := slots.has(_character_slot)
	var look_slot := _character_slot if can_customize else 1
	var look := Global.get_pig_appearance(look_slot)

	_updating_character_ui = true
	fur_picker.color = look["fur"]
	eye_picker.color = look["eyes"]
	pants_picker.color = look["pants"]
	wand_tip_picker.color = look["wand_tip_color"]
	shot_color_picker.color = look["shot_color"]
	var shape_index := Global.WAND_TIP_SHAPES.find(str(look["wand_tip_shape"]))
	wand_shape_option.select(maxi(0, shape_index))
	if tusk_shape_option:
		tusk_shape_option.select(maxi(0, Global.TUSK_SHAPES.find(str(look.get("tusk_shape", "small")))))
	# Während der Eingabe nicht überschreiben, sonst springt der Cursor.
	if player_name_edit and not player_name_edit.has_focus():
		player_name_edit.text = Global.get_custom_player_name(look_slot)
	var melee_id := Global.get_melee_weapon(look_slot)
	_update_melee_weapon_tiles(melee_id)
	var parts := Global.get_pig_parts(look_slot)
	_refresh_character_parts_ui(parts, can_customize)
	_refresh_character_locks()
	_refresh_character_title_option(look_slot, can_customize)
	_updating_character_ui = false

	fur_picker.disabled = not can_customize
	eye_picker.disabled = not can_customize
	pants_picker.disabled = not can_customize
	wand_tip_picker.disabled = not can_customize
	shot_color_picker.disabled = not can_customize
	wand_shape_option.disabled = not can_customize
	if tusk_shape_option:
		tusk_shape_option.disabled = not can_customize
	if player_name_edit:
		player_name_edit.editable = can_customize and not Global.is_bot_slot(look_slot)
	for tile in melee_weapon_tiles:
		tile.set_locked(not can_customize or not Global.melee_enabled)

	if character_preview:
		character_preview.setup(look["fur"], look["eyes"], look["pants"])
		character_preview.set_outfit(Global.get_player_hero_id(look_slot))
		character_preview.set_team_color(_character_team_tint(look_slot))
		character_preview.set_tusk_shape(str(look.get("tusk_shape", "small")))
		character_preview.apply_parts(parts)
		if character_preview_voxel:
			var vspec := VoxelBoar.spec_from_look(look, parts)
			vspec["outfit"] = Global.get_player_hero_id(look_slot)
			var tint := _character_team_tint(look_slot)
			if tint.a > 0.0:
				vspec["accent"] = tint
			character_preview_voxel.build_spec(vspec)
	if character_preview_wand:
		character_preview_wand.setup(look["wand_tip_shape"], look["wand_tip_color"])
		character_preview_wand.set_grip_color(_character_team_tint(look_slot))

	if character_hero_icon:
		character_hero_icon.visible = can_customize
		if can_customize:
			character_hero_icon.texture = _get_hero_icon(Global.get_player_hero_id(_character_slot))

	if character_slot_label:
		if can_customize:
			var hero := Global.get_hero(Global.get_player_hero_id(_character_slot))
			character_slot_label.text = "SLOT %d  ·  %s  ·  %s" % [
				_character_slot, _character_kind_text(_character_slot).to_upper(), hero.name.to_upper(),
			]
		else:
			character_slot_label.text = "ZUSCHAUER"

	if character_hint:
		if not can_customize:
			character_hint.text = "Zuschauer können keine Spielfigur anpassen."
		elif Global.network_mode:
			character_hint.text = "Du kannst deinen eigenen Slot anpassen. Charakter, Lötspitze und Schussfarbe werden mit dem Host synchronisiert und automatisch gespeichert."
		elif slots.size() > 1:
			character_hint.text = "Wähle oben den Spieler-Slot. Alle Anpassungen gelten sofort fürs Match; der eigene Slot wird automatisch gespeichert."
		else:
			character_hint.text = "Charakter, Lötspitze und Schussfarbe werden sofort übernommen und automatisch gespeichert."

	tabs.set_tab_disabled(1, slots.is_empty())
	if slots.is_empty() and tabs.current_tab == 1:
		tabs.current_tab = 0

func _on_lobby_tab_changed(tab: int) -> void:
	if tab == 1:
		_refresh_character_tab()
	if levels_tab != null and tabs.get_tab_control(tab) == levels_tab:
		# Vorschauen erst rendern, wenn der Reiter wirklich angesehen wird.
		_request_level_previews()

func _on_character_slot_selected(index: int) -> void:
	if _updating_character_ui or character_slot_option == null or index < 0:
		return
	_character_slot = character_slot_option.get_item_id(index)
	SoundManager.play_sound("click")
	_refresh_character_tab()

func _on_pig_appearance_changed(slot: int) -> void:
	if slot == _character_slot:
		_refresh_character_tab()

func _on_character_color_changed(_color: Color) -> void:
	_commit_character_appearance()

func _on_character_wand_shape_changed(_index: int) -> void:
	_commit_character_appearance()

func _on_character_tusk_shape_changed(_index: int) -> void:
	_commit_character_appearance()

func _selected_tusk_shape() -> String:
	if tusk_shape_option == null:
		return "small"
	var index := clampi(tusk_shape_option.selected, 0, Global.TUSK_SHAPES.size() - 1)
	return Global.TUSK_SHAPES[index]

func _on_player_name_submitted(_text: String) -> void:
	_commit_player_name()
	player_name_edit.release_focus()

func _commit_player_name() -> void:
	if _updating_character_ui or not _character_ui_ready or player_name_edit == null:
		return
	var slot := _character_slot
	if not _can_customize_character_slot(slot) or Global.is_bot_slot(slot):
		return
	Global.set_player_name(slot, player_name_edit.text)
	player_name_edit.text = Global.get_custom_player_name(slot)
	if NetworkManager.is_client and slot == Global.local_player_index:
		NetworkManager.request_player_name(Global.get_custom_player_name(slot))

func _selected_wand_tip_shape() -> String:
	if wand_shape_option == null:
		return "orb"
	var index := clampi(wand_shape_option.selected, 0, Global.WAND_TIP_SHAPES.size() - 1)
	return Global.WAND_TIP_SHAPES[index]

func _commit_character_appearance() -> void:
	if _updating_character_ui or not _character_ui_ready:
		return
	var slot := _character_slot
	if not _can_customize_character_slot(slot):
		return

	var shape := _selected_wand_tip_shape()
	var tip_color := wand_tip_picker.color
	var shot_color := shot_color_picker.color
	Global.set_pig_appearance(
		slot,
		fur_picker.color,
		eye_picker.color,
		pants_picker.color,
		shape,
		tip_color,
		shot_color,
		_selected_tusk_shape()
	)
	if NetworkManager.is_client and slot == Global.local_player_index:
		NetworkManager.request_pig_appearance(
			fur_picker.color,
			eye_picker.color,
			pants_picker.color,
			shape,
			tip_color,
			shot_color,
			_selected_tusk_shape()
		)

func _on_reset_character_colors() -> void:
	if not _can_customize_character_slot(_character_slot):
		return
	var slot := _character_slot
	Global.reset_pig_appearance(slot)
	_refresh_character_tab()
	if NetworkManager.is_client and slot == Global.local_player_index:
		NetworkManager.request_pig_parts(Global.get_pig_parts(slot))
		var look := Global.get_pig_appearance(slot)
		NetworkManager.request_pig_appearance(
			look["fur"],
			look["eyes"],
			look["pants"],
			look["wand_tip_shape"],
			look["wand_tip_color"],
			look["shot_color"],
			str(look["tusk_shape"])
		)

func _refresh_host_controls() -> void:
	# Match-Regeln und Karten darf nur der Host ändern.
	var is_host := Global.is_local_host()
	for spin in [score_spin, survival_spin, kill_spin, base_hp_spin, base_damage_spin, picks_spin, offer_spin, pre_draft_spin]:
		if spin != null:
			spin.editable = is_host
	for rarity in rarity_spins.keys():
		rarity_spins[rarity].editable = is_host
	player_count_spin.editable = is_host
	if map_option != null:
		map_option.disabled = not is_host or Global.is_horde_mode()
	if mode_option != null:
		mode_option.disabled = not is_host
	unban_btn.disabled = not is_host
	all_pools_btn.disabled = not is_host
	for cb in pool_checks.values():
		var pool_check := cb as CheckButton
		if pool_check != null:
			pool_check.disabled = not is_host
	for card_id in ban_checks.keys():
		var check := ban_checks[card_id] as CheckButton
		if check != null:
			check.disabled = not is_host or _is_card_melee_locked(CardDatabase.get_card(card_id))
	if blind_pick_check != null:
		blind_pick_check.disabled = not is_host or not Global.network_mode
	if melee_enabled_check != null:
		melee_enabled_check.disabled = not is_host
	# Der Nahkampf-Pool lässt sich nur schalten, solange Nahkampf aktiv ist.
	if pool_checks.has("Nahkampf"):
		var melee_pool_check := pool_checks["Nahkampf"] as CheckButton
		if melee_pool_check != null:
			melee_pool_check.disabled = not is_host or not Global.melee_enabled
	if random_pick_check != null:
		random_pick_check.disabled = not is_host
	if gamble_check != null:
		gamble_check.disabled = not is_host
	if element_reactions_check != null:
		element_reactions_check.disabled = not is_host
	if draft_catchup_check != null:
		draft_catchup_check.disabled = not is_host
	if pre_draft_random_check != null:
		pre_draft_random_check.disabled = not is_host or Global.pre_draft_picks <= 0
	_refresh_challenge_controls()
	_refresh_modifier_controls()
	_refresh_level_controls()
	_refresh_powerup_controls()
	_refresh_handicap_controls()
	_refresh_loadout_enabled()

## Map-Auswahl: "Zufällig" plus die Karten der aktuellen Einstellung
## (Seitenansicht, Draufsicht oder beides). Die Horde hat feste Gebiete.
func _map_ids() -> Array[String]:
	var ids: Array[String] = [Global.MAP_RANDOM]
	if not Global.is_horde_mode():
		ids.append_array(Global.get_lobby_maps())
	return ids

## Baut die Einträge der Map-Auswahl neu, wenn sich die Kartenliste geändert hat.
func _rebuild_map_options() -> void:
	if map_option == null:
		return
	var ids := _map_ids()
	if ids == _map_option_ids:
		return
	_map_option_ids = ids
	map_option.clear()
	var mixed := Global.is_mixed_mode()
	for map_id in ids:
		var label := Global.get_map_name(map_id)
		if mixed and map_id != Global.MAP_RANDOM:
			label += "  (Draufsicht)" if ArenaMaps.is_arena_map(map_id) else "  (Seite)"
		map_option.add_item(label)

func _on_map_selected(index: int) -> void:
	if not Global.is_local_host():
		_refresh_map_controls()
		return
	var ids := _map_ids()
	if index < 0 or index >= ids.size():
		return
	Global.set_selected_map(ids[index])
	SoundManager.play_sound("click")
	_refresh_map_controls()
	_update_status()

func _on_map_changed() -> void:
	_refresh_map_controls()
	_update_status()

func _refresh_map_controls() -> void:
	if map_option == null:
		return
	_rebuild_map_options()
	map_option.disabled = not Global.is_local_host() or Global.is_horde_mode()
	var ids := _map_ids()
	# Abgeschaltete Levels (Reiter "Levels") lassen sich nicht als feste Map wählen.
	for i in range(mini(ids.size(), map_option.item_count)):
		map_option.set_item_disabled(i, ids[i] != Global.MAP_RANDOM and not Global.is_map_enabled(ids[i]))
	var selected := maxi(0, ids.find(Global.selected_map_id))
	map_option.selected = selected
	if map_option.item_count > selected:
		map_option.text = map_option.get_item_text(selected)
	if map_info_label != null:
		if Global.is_horde_mode():
			map_info_label.text = Global.get_map_description(Global.MAP_RANDOM)
		else:
			map_info_label.text = "%s — %s" % [
				Global.get_map_name(Global.selected_map_id),
				Global.get_map_description(Global.selected_map_id),
			]
			if Global.is_mixed_mode() and Global.selected_map_id != Global.MAP_RANDOM:
				map_info_label.text += " Runden in der anderen Ansicht nehmen eine zufällige Karte."

func _on_game_mode_selected(index: int) -> void:
	if not Global.is_local_host():
		_refresh_game_mode_controls()
		return
	if index < 0 or index >= Global.GAME_MODE_ORDER.size():
		return
	Global.set_game_mode(Global.GAME_MODE_ORDER[index])
	SoundManager.play_sound("click")

func _on_game_mode_changed(_mode: String) -> void:
	_refresh_game_mode_controls()
	_refresh_map_controls()
	_update_status()

func _refresh_game_mode_controls() -> void:
	if game_mode_option == null:
		return
	# Die Horde spielt immer in der Draufsicht.
	var shown := Global.GAME_MODE_ARENA if Global.is_horde_mode() else Global.game_mode
	var idx := maxi(0, Global.GAME_MODE_ORDER.find(shown))
	game_mode_option.selected = idx
	game_mode_option.disabled = not Global.is_local_host() or Global.is_horde_mode()
	if game_mode_info_label != null:
		var info := str(Global.GAME_MODES.get(Global.game_mode, Global.GAME_MODES[Global.GAME_MODE_SIDE]).get("description", ""))
		if Global.is_horde_mode():
			info = "Horde: immer Draufsicht, Gebiete in fester Reihenfolge (siehe Reiter „Levels“)."
		else:
			info += " Welche Karten drankommen, steht im Reiter „Levels“."
		game_mode_info_label.text = info
	_sync_level_cards()

func _on_match_mode_changed() -> void:
	_refresh_mode_controls()
	_refresh_map_controls()
	_update_titles()
	_update_status()
	_refresh_character_tab()

func _on_mode_selected(index: int) -> void:
	if not Global.is_local_host():
		_refresh_mode_controls()
		return
	if index < 0 or index >= Global.MATCH_MODE_ORDER.size():
		return
	var mode := Global.MATCH_MODE_ORDER[index]
	Global.set_match_mode(mode)
	var required := Global.get_mode_required_players(mode)
	if required > 0:
		_on_player_count_changed(float(required))
	SoundManager.play_sound("click")
	_refresh_mode_controls()
	_update_titles()
	_update_status()

func _refresh_mode_controls() -> void:
	_refresh_game_mode_controls()
	# Horde: auch allein spielbar.
	player_count_spin.min_value = 1 if Global.is_horde_mode() else Global.MIN_PLAYERS
	if mode_option == null:
		return
	var selected := maxi(0, Global.MATCH_MODE_ORDER.find(Global.match_mode))
	mode_option.selected = selected
	if mode_option.item_count > selected:
		mode_option.text = mode_option.get_item_text(selected)
	if mode_info_label != null:
		var info := Global.get_match_mode_description()
		var required := Global.get_mode_required_players()
		if required > 0:
			info += " Genau %d Spieler." % required
		if Global.is_team_mode() and not Global.is_horde_mode():
			var groups: Array[String] = []
			for team in range(1, Global.get_team_count() + 1):
				var members: Array[String] = []
				for slot in Global.get_team_members(team):
					members.append(str(slot))
				groups.append(" + ".join(members))
			info += " Teams: %s." % " vs ".join(groups)
		mode_info_label.text = info

func _slot_name_suffix(slot: int) -> String:
	var custom := Global.get_custom_player_name(slot)
	var title := Global.get_player_title_text(slot)
	var suffix := "" if custom.is_empty() else " · %s" % custom
	if not title.is_empty():
		suffix += " «%s»" % title
	return suffix

func _update_titles() -> void:
	for i in range(1, Global.MAX_PLAYERS + 1):
		if not slot_nodes.has(i):
			continue
		var title: Label = slot_nodes[i]["title"]
		var hero_icon: TextureRect = slot_nodes[i]["hero_icon"]
		if hero_icon != null:
			hero_icon.texture = _get_hero_icon(Global.get_player_hero_id(i))
		var team_prefix := ""
		if Global.is_team_mode() and not Global.is_horde_mode():
			team_prefix = "[%s] " % Global.get_team_name(Global.get_team_for_slot(i))
		if i == 1 and Global.is_bot_test_active():
			title.text = team_prefix + "SPIELER 1 / BOT (BOT-TEST)%s" % ("" if not Global.bot_test_random_loadouts else " — HELD ZUFÄLLIG")
			title.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6, 1.0))
		elif i == 1:
			title.text = team_prefix + ("SPIELER 1 (HOST)%s" if Global.network_mode else "SPIELER 1%s") % _slot_name_suffix(1)
			title.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2, 1.0))
		elif Global.is_bot_slot(i):
			title.text = team_prefix + "SLOT %d / BOT" % i
			title.add_theme_color_override("font_color", Color(0.65, 0.7, 0.8, 1.0))
		elif Global.network_mode:
			var you := " (DU)" if i == Global.local_player_index else ""
			var state := "verbunden" if NetworkManager.has_client_slot(i) else "warte auf Mitspieler"
			title.text = team_prefix + "SLOT %d / MENSCH%s%s — %s" % [i, _slot_name_suffix(i), you, state]
			title.add_theme_color_override("font_color", Color(0.35, 0.75, 1.0, 1.0))
		else:
			title.text = team_prefix + "SPIELER %d%s" % [i, _slot_name_suffix(i)]
			title.add_theme_color_override("font_color", Color(0.35, 0.75, 1.0, 1.0))

# --- Regeln-Tab ---

func _build_rules_tab() -> void:
	_clear_children(rules_tab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rules_tab.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	_build_game_mode_section(body)
	body.add_child(HSeparator.new())

	_build_loadout_section(body)
	body.add_child(HSeparator.new())

	_build_bot_test_section(body)

	_add_section_title(body, "MATCH-REGELN", Color(1.0, 0.72, 0.3, 1.0))
	# Nahkampf-Schalter weit oben: schaltet Taste E und den Kartenpool "Nahkampf" gemeinsam.
	melee_enabled_check = CheckButton.new()
	melee_enabled_check.text = "Nahkampfwaffen (Taste E) und Nahkampf-Karten"
	melee_enabled_check.tooltip_text = "Aus: Niemand kann mit E zuschlagen, und Karten aus dem Pool „Nahkampf“ werden nicht angeboten."
	melee_enabled_check.add_theme_font_size_override("font_size", UiTheme.FS_M)
	melee_enabled_check.button_pressed = Global.melee_enabled
	melee_enabled_check.toggled.connect(_on_melee_enabled_toggled)
	# Nahkampf hängt jetzt am Helden, die Lobby-Regel entfällt.
	melee_enabled_check.visible = false
	body.add_child(melee_enabled_check)

	var rules_grid := GridContainer.new()
	rules_grid.columns = 3
	rules_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_grid.add_theme_constant_override("h_separation", 18)
	rules_grid.add_theme_constant_override("v_separation", 8)
	body.add_child(rules_grid)

	score_spin = _add_spin_row(
		rules_grid, "Punkte für Match-Sieg:", 100, 5000, 50,
		Global.points_to_win, "Wer zuerst diese Punktzahl erreicht, gewinnt das Match."
	)
	survival_spin = _add_spin_row(
		rules_grid, "Punkte für Überleben:", 0, 500, 5,
		Global.survival_points, "Bonus am Rundenende. In Team-Modi erhalten alle Mitglieder des Siegerteams den Bonus."
	)
	kill_spin = _add_spin_row(
		rules_grid, "Punkte pro Kill:", 0, 500, 5,
		Global.kill_points, "Wird dem Schützen sofort gutgeschrieben."
	)
	base_hp_spin = _add_spin_row(
		rules_grid, "Basis-HP-Faktor (%):", 50, 300, 5,
		Global.base_hp_percent, "100 % = Heldenwert. Helden behalten ihre Klassenunterschiede."
	)
	base_damage_spin = _add_spin_row(
		rules_grid, "Basis-Schaden pro Schuss:", 1, 200, 1,
		Global.base_damage, "Grundschaden vor Helden- und Kartenmodifikatoren."
	)

	score_spin.value_changed.connect(_on_scoring_changed)
	survival_spin.value_changed.connect(_on_scoring_changed)
	kill_spin.value_changed.connect(_on_scoring_changed)
	base_hp_spin.value_changed.connect(_on_base_hp_percent_changed)
	base_damage_spin.value_changed.connect(_on_base_damage_changed)

	body.add_child(HSeparator.new())
	_add_section_title(body, "KARTEN-DRAFT", Color(0.45, 0.8, 1.0, 1.0))
	var draft_row := HBoxContainer.new()
	draft_row.add_theme_constant_override("separation", 12)
	body.add_child(draft_row)

	var draft_label := Label.new()
	draft_label.text = "Auswahl:"
	draft_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	draft_row.add_child(draft_label)

	picks_spin = SpinBox.new()
	picks_spin.custom_minimum_size = Vector2(100, 0)
	picks_spin.min_value = 1
	picks_spin.max_value = 10
	picks_spin.step = 1
	picks_spin.value = Global.draft_picks
	picks_spin.value_changed.connect(_on_picks_changed)
	draft_row.add_child(picks_spin)

	var von_label := Label.new()
	von_label.text = "von"
	von_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	draft_row.add_child(von_label)

	offer_spin = SpinBox.new()
	offer_spin.custom_minimum_size = Vector2(100, 0)
	offer_spin.min_value = 1
	offer_spin.max_value = 10
	offer_spin.step = 1
	offer_spin.value = Global.cards_per_draft
	offer_spin.value_changed.connect(_on_offer_changed)
	draft_row.add_child(offer_spin)

	var draft_hint := Label.new()
	draft_hint.text = "Karten pro Spieler und angebotene Karten pro Draft."
	draft_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	draft_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	draft_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	draft_row.add_child(draft_hint)

	var pre_draft_row := HBoxContainer.new()
	pre_draft_row.add_theme_constant_override("separation", 12)
	body.add_child(pre_draft_row)

	var pre_draft_label := Label.new()
	pre_draft_label.text = "Pre-Draft:"
	pre_draft_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	pre_draft_row.add_child(pre_draft_label)

	pre_draft_spin = SpinBox.new()
	pre_draft_spin.custom_minimum_size = Vector2(100, 0)
	pre_draft_spin.min_value = 0
	pre_draft_spin.max_value = Global.PRE_DRAFT_MAX_PICKS
	pre_draft_spin.step = 1
	pre_draft_spin.value = Global.pre_draft_picks
	pre_draft_spin.tooltip_text = "So viele Karten draftet jeder Spieler vor der ersten Runde. 0 = aus."
	pre_draft_spin.value_changed.connect(_on_pre_draft_picks_changed)
	pre_draft_row.add_child(pre_draft_spin)

	pre_draft_random_check = CheckButton.new()
	pre_draft_random_check.text = "Pre-Draft-Karten zufällig wählen"
	pre_draft_random_check.tooltip_text = "Die Pre-Draft-Picks werden automatisch zufällig aus dem Angebot gezogen. Gilt nur für den Pre-Draft, die Drafts nach den Runden bleiben normal."
	pre_draft_random_check.button_pressed = Global.pre_draft_random
	pre_draft_random_check.toggled.connect(_on_pre_draft_random_toggled)
	pre_draft_row.add_child(pre_draft_random_check)

	var pre_draft_hint := Label.new()
	pre_draft_hint.text = "Picks pro Spieler vor Matchbeginn (0 = aus)."
	pre_draft_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pre_draft_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	pre_draft_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	pre_draft_hint.autowrap_mode = 2
	pre_draft_row.add_child(pre_draft_hint)

	body.add_child(HSeparator.new())
	_add_section_title(body, "DRAFT-MODIFIER", Color(0.82, 0.62, 1.0, 1.0))
	var modifier_intro := Label.new()
	modifier_intro.text = "Modifier gelten für alle Drafts. Blind pick verdeckt Angebot und Auswahl online vor anderen menschlichen Spielern; lokal gegen Bots bleibt er ohne Wirkung. Random pick zieht automatisch eine zufällige Karte. Gamble legt die Karten verdeckt aus: aufdecken von links, wer weiterdreht, verkohlt die offene Karte."
	modifier_intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	modifier_intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	modifier_intro.autowrap_mode = 2
	body.add_child(modifier_intro)

	var modifier_grid := GridContainer.new()
	modifier_grid.columns = 2
	modifier_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modifier_grid.add_theme_constant_override("h_separation", 18)
	modifier_grid.add_theme_constant_override("v_separation", 8)
	body.add_child(modifier_grid)

	blind_pick_check = CheckButton.new()
	blind_pick_check.text = "Blind pick (online)"
	blind_pick_check.tooltip_text = "Nur online gegen menschliche Spieler: Andere sehen weder das Kartenangebot noch die gewählte Karte. Der aktive Spieler sieht seine Auswahl weiterhin. Lokal gegen Bots ohne Wirkung."
	blind_pick_check.button_pressed = Global.blind_pick_enabled and Global.network_mode
	blind_pick_check.toggled.connect(_on_blind_pick_toggled)
	modifier_grid.add_child(blind_pick_check)

	var blind_hint := Label.new()
	blind_hint.text = "Nur online gegen menschliche Spieler wirksam; lokal mit Bots ohne Effekt."
	blind_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blind_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	blind_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	blind_hint.autowrap_mode = 2
	modifier_grid.add_child(blind_hint)

	random_pick_check = CheckButton.new()
	random_pick_check.text = "Random pick"
	random_pick_check.tooltip_text = "Beim Draft wird automatisch eine zufällige Karte aus dem Angebot gezogen. Manuelle Auswahl ist deaktiviert; der Host entscheidet online autoritativ."
	random_pick_check.button_pressed = Global.random_pick_enabled
	random_pick_check.toggled.connect(_on_random_pick_toggled)
	modifier_grid.add_child(random_pick_check)

	var random_hint := Label.new()
	random_hint.text = "Automatische Zufallswahl statt manuellem Picken."
	random_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	random_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	random_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	random_hint.autowrap_mode = 2
	modifier_grid.add_child(random_hint)

	gamble_check = CheckButton.new()
	gamble_check.text = "Gamble"
	gamble_check.tooltip_text = "Die Karten liegen verdeckt, die Rückseite zeigt die Farbe der Seltenheit. Von links nach rechts deckt man einzeln auf: Entweder die offene Karte nehmen oder die nächste umdrehen, dann verkohlt die offene und ist weg. Die letzte Karte muss man nehmen. Mit Random pick ohne Wirkung."
	gamble_check.button_pressed = Global.gamble_enabled
	gamble_check.toggled.connect(_on_gamble_toggled)
	modifier_grid.add_child(gamble_check)

	var gamble_hint := Label.new()
	gamble_hint.text = "Verdeckt aufdecken: nehmen oder weiterdrehen, die vorherige Karte verkohlt."
	gamble_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gamble_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	gamble_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	gamble_hint.autowrap_mode = 2
	modifier_grid.add_child(gamble_hint)

	element_reactions_check = CheckButton.new()
	element_reactions_check.text = "Element-Reaktionen"
	element_reactions_check.tooltip_text = "Elemente verschiedener Spieler reagieren miteinander, zum Beispiel Feuer von A in der Giftwolke von B = Gasexplosion. Aus: Nur wer beide Elemente selbst hat, bekommt die Kombination."
	element_reactions_check.button_pressed = Global.element_reactions_enabled
	element_reactions_check.toggled.connect(_on_element_reactions_toggled)
	modifier_grid.add_child(element_reactions_check)

	var element_hint := Label.new()
	element_hint.text = "Synergie-Matrix auch zwischen Spielern (Gasbrand, Dampf, Plasma ...). Eigene Kombinationen wirken immer."
	element_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	element_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	element_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	element_hint.autowrap_mode = 2
	modifier_grid.add_child(element_hint)

	draft_catchup_check = CheckButton.new()
	draft_catchup_check.text = "Aufholbonus"
	draft_catchup_check.tooltip_text = "Wer weit hinter dem Führenden liegt, sieht im Draft öfter epische und legendäre Karten. Ab 20 % Rückstand (gemessen am Punkteziel) x1,25, ab 40 % x1,5."
	draft_catchup_check.button_pressed = Global.draft_catchup_enabled
	draft_catchup_check.toggled.connect(_on_draft_catchup_toggled)
	modifier_grid.add_child(draft_catchup_check)

	var catchup_hint := Label.new()
	catchup_hint.text = "Deutlicher Rückstand: öfter seltene Karten. Seltene Karten sind ungewöhnlicher, nicht stärker."
	catchup_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	catchup_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	catchup_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	catchup_hint.autowrap_mode = 2
	modifier_grid.add_child(catchup_hint)

	var info := Label.new()
	info.text = "Kills geben sofort Punkte. In FFA erhält der Überlebende den Bonus, in Team-Modi alle Mitglieder des Siegerteams. Bei einem Doppel-KO gibt es keinen Überlebensbonus."
	info.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	info.add_theme_font_size_override("font_size", UiTheme.FS_S)
	info.autowrap_mode = 2
	body.add_child(info)

# --- Lobby-Loadouts ---

# Spielart, Modus und Map stehen ganz oben im Regeln-Tab (Jochen 2026-11-25).
func _build_game_mode_section(body: VBoxContainer) -> void:
	_add_section_title(body, "SPIELMODUS & SPIELFELD", Color(1.0, 0.55, 0.55, 1.0))
	# Spielart (Ansicht): Seitenansicht, Draufsicht oder Beides (pro Runde
	# zufällig). Gleiche Karten und Helden.
	var view_row := HBoxContainer.new()
	view_row.add_theme_constant_override("separation", 12)
	body.add_child(view_row)
	var view_label := Label.new()
	view_label.text = "Spielart:"
	view_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	view_row.add_child(view_label)
	game_mode_option = OptionButton.new()
	game_mode_option.custom_minimum_size = Vector2(200, 0)
	for gm_id in Global.GAME_MODE_ORDER:
		game_mode_option.add_item(Global.get_game_mode_name(gm_id))
	game_mode_option.item_selected.connect(_on_game_mode_selected)
	view_row.add_child(game_mode_option)
	game_mode_info_label = Label.new()
	game_mode_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game_mode_info_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	game_mode_info_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	game_mode_info_label.autowrap_mode = 2
	view_row.add_child(game_mode_info_label)
	# Modus und Map stehen nebeneinander, darunter jeweils ihre Erklärung.
	var choice_row := HBoxContainer.new()
	choice_row.add_theme_constant_override("separation", 24)
	body.add_child(choice_row)

	var mode_column := VBoxContainer.new()
	mode_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_column.size_flags_stretch_ratio = 1.0
	choice_row.add_child(mode_column)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 12)
	mode_column.add_child(mode_row)

	var mode_label := Label.new()
	mode_label.text = "Modus:"
	mode_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	mode_row.add_child(mode_label)

	mode_option = OptionButton.new()
	mode_option.custom_minimum_size = Vector2(200, 0)
	for mode_id in Global.MATCH_MODE_ORDER:
		mode_option.add_item(Global.get_match_mode_name(mode_id))
	mode_option.item_selected.connect(_on_mode_selected)
	mode_row.add_child(mode_option)

	mode_info_label = Label.new()
	mode_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_info_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	mode_info_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	mode_info_label.autowrap_mode = 2
	mode_column.add_child(mode_info_label)

	var map_column := VBoxContainer.new()
	map_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_column.size_flags_stretch_ratio = 1.0
	choice_row.add_child(map_column)
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 12)
	map_column.add_child(map_row)

	var map_label := Label.new()
	map_label.text = "Map:"
	map_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	map_row.add_child(map_label)

	map_option = OptionButton.new()
	map_option.custom_minimum_size = Vector2(200, 0)
	_map_option_ids.clear()
	_rebuild_map_options()
	map_option.item_selected.connect(_on_map_selected)
	map_row.add_child(map_option)

	map_info_label = Label.new()
	map_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_info_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	map_info_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	map_info_label.autowrap_mode = 2
	map_column.add_child(map_info_label)

	_build_challenge_rows(body)

## Challenge-Runden (Jochen 2026-11-26): Häufigkeit plus einzelne Arten.
func _build_challenge_rows(body: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	body.add_child(row)
	var label := Label.new()
	label.text = "Challenge-Runden:"
	label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	row.add_child(label)
	challenge_option = OptionButton.new()
	challenge_option.custom_minimum_size = Vector2(160, 0)
	for freq_name in ChallengeDefs.FREQUENCY_NAMES:
		challenge_option.add_item(freq_name)
	challenge_option.selected = Global.challenge_frequency
	challenge_option.tooltip_text = "Ab und zu kommt statt einer normalen Runde eine Challenge. Der Sieger bekommt die normalen Rundenpunkte, Kills bringen in Challenges nur 25 % der Punkte. Nie in der ersten Runde, nie zweimal hintereinander, nie am Matchpunkt und nie im Stechen."
	challenge_option.item_selected.connect(_on_challenge_frequency_selected)
	row.add_child(challenge_option)
	var hint := Label.new()
	hint.text = "Wettrennen, Bällebad und Co. zwischen den normalen Runden (FFA und Teams)."
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	hint.autowrap_mode = 2
	row.add_child(hint)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 14)
	body.add_child(flow)
	challenge_checks.clear()
	for id in ChallengeDefs.ORDER:
		var check := CheckButton.new()
		check.text = ChallengeDefs.display_name(id)
		check.tooltip_text = str(ChallengeDefs.get_def(id).get("short", ""))
		check.button_pressed = Global.is_challenge_enabled(id)
		check.toggled.connect(_on_challenge_toggled.bind(id))
		flow.add_child(check)
		challenge_checks[id] = check
	_refresh_challenge_controls()

func _refresh_challenge_controls() -> void:
	if challenge_option == null:
		return
	var is_host := Global.is_local_host()
	var horde := Global.is_horde_mode()
	challenge_option.selected = Global.challenge_frequency
	challenge_option.disabled = not is_host or horde
	for id in challenge_checks.keys():
		var check := challenge_checks[id] as CheckButton
		check.set_pressed_no_signal(Global.is_challenge_enabled(id))
		check.disabled = not is_host or horde or Global.challenge_frequency <= 0

func _on_challenge_frequency_selected(index: int) -> void:
	if not Global.is_local_host():
		_refresh_challenge_controls()
		return
	Global.set_challenge_frequency(index)
	_refresh_challenge_controls()

func _on_challenge_toggled(pressed: bool, id: String) -> void:
	if not Global.is_local_host():
		_refresh_challenge_controls()
		return
	Global.set_challenge_enabled(id, pressed)
	_refresh_challenge_controls()


func _build_loadout_section(body: VBoxContainer) -> void:
	_add_section_title(body, "LOBBY-LOADOUTS", Color(0.85, 0.65, 1.0, 1.0))

	var intro := Label.new()
	intro.text = "Gespeicherte Presets für Modus, Spielerzahl, Punkte, Draft inkl. Modifier, Kartenpools, Sperren, Map sowie HP und Schaden. Die aktuellen Regeln werden automatisch als \"Last\" gespeichert und beim nächsten Start geladen. Nur der Host kann Loadouts laden, speichern oder löschen."
	intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	intro.autowrap_mode = 2
	body.add_child(intro)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 12)
	body.add_child(preset_row)

	var preset_label := Label.new()
	preset_label.text = "Preset:"
	preset_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	preset_row.add_child(preset_label)

	loadout_option = OptionButton.new()
	loadout_option.custom_minimum_size = Vector2(260, 0)
	loadout_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loadout_option.item_selected.connect(_on_loadout_selected)
	preset_row.add_child(loadout_option)

	loadout_load_btn = Button.new()
	loadout_load_btn.text = "LADEN"
	loadout_load_btn.tooltip_text = "Ausgewähltes Loadout auf die aktuelle Lobby anwenden."
	loadout_load_btn.pressed.connect(_on_loadout_load_pressed)
	preset_row.add_child(loadout_load_btn)

	loadout_delete_btn = Button.new()
	loadout_delete_btn.text = "LÖSCHEN"
	loadout_delete_btn.tooltip_text = "Ausgewähltes Loadout dauerhaft entfernen."
	loadout_delete_btn.pressed.connect(_on_loadout_delete_pressed)
	preset_row.add_child(loadout_delete_btn)

	var save_row := HBoxContainer.new()
	save_row.add_theme_constant_override("separation", 12)
	body.add_child(save_row)

	var name_label := Label.new()
	name_label.text = "Name:"
	name_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	save_row.add_child(name_label)

	loadout_name_edit = LineEdit.new()
	loadout_name_edit.placeholder_text = "z. B. Turnier-Regeln"
	loadout_name_edit.max_length = 40
	loadout_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_row.add_child(loadout_name_edit)

	loadout_save_btn = Button.new()
	loadout_save_btn.text = "SPEICHERN"
	loadout_save_btn.tooltip_text = "Aktuelle Lobby-Einstellungen unter diesem Namen speichern."
	loadout_save_btn.pressed.connect(_on_loadout_save_pressed)
	save_row.add_child(loadout_save_btn)

	loadout_desc_label = Label.new()
	loadout_desc_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	loadout_desc_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	loadout_desc_label.autowrap_mode = 2
	body.add_child(loadout_desc_label)

	loadout_status = Label.new()
	loadout_status.add_theme_font_size_override("font_size", UiTheme.FS_S)
	loadout_status.autowrap_mode = 2
	body.add_child(loadout_status)

	var reset_row := HBoxContainer.new()
	reset_row.add_theme_constant_override("separation", 12)
	body.add_child(reset_row)

	loadout_reset_btn = Button.new()
	loadout_reset_btn.text = "AUF STANDARD ZURÜCKSETZEN"
	loadout_reset_btn.tooltip_text = "Setzt alle Regeln auf die Standardwerte zurück. Das automatische \"Last\"-Loadout wird dabei überschrieben."
	loadout_reset_btn.pressed.connect(_on_loadout_reset_pressed)
	reset_row.add_child(loadout_reset_btn)

	_refresh_loadout_controls(Global.LOBBY_LAST_LOADOUT)

func _selected_loadout_name() -> String:
	if loadout_option == null or loadout_option.item_count == 0:
		return ""
	var index := loadout_option.selected
	if index < 0 or index >= loadout_option.item_count:
		return ""
	var preset_name := loadout_option.get_item_text(index)
	if not Global.has_lobby_loadout(preset_name):
		return ""
	return preset_name

func _refresh_loadout_controls(preferred_name: String = "") -> void:
	if loadout_option == null:
		return
	var previous := preferred_name
	if previous.is_empty():
		previous = _selected_loadout_name()
	var names := Global.get_lobby_loadout_names()
	loadout_refreshing = true
	loadout_option.clear()
	if names.is_empty():
		loadout_option.add_item("Keine Loadouts")
		loadout_option.set_item_disabled(0, true)
		loadout_option.selected = 0
	else:
		for preset_name in names:
			loadout_option.add_item(preset_name)
		var index := names.find(previous)
		if index < 0:
			index = 0
		loadout_option.selected = index
		loadout_option.text = names[index]
	loadout_refreshing = false
	_refresh_loadout_description()
	_refresh_loadout_enabled()

func _refresh_loadout_description() -> void:
	if loadout_desc_label == null:
		return
	var preset_name := _selected_loadout_name()
	if preset_name.is_empty():
		if Global.get_lobby_loadout_names().is_empty():
			loadout_desc_label.text = "Noch keine Loadouts gespeichert. Stelle die gewünschten Regeln ein und speichere sie oben."
		else:
			loadout_desc_label.text = "Wähle ein Preset, um die gespeicherten Einstellungen zu sehen."
		return
	loadout_desc_label.text = Global.get_lobby_loadout_summary(preset_name)

func _refresh_loadout_enabled() -> void:
	var is_host := Global.is_local_host()
	var selected := _selected_loadout_name()
	var has_selection := not selected.is_empty()
	var is_last := selected == Global.LOBBY_LAST_LOADOUT
	if loadout_option != null:
		loadout_option.disabled = not is_host
	if loadout_name_edit != null:
		loadout_name_edit.editable = is_host
	if loadout_load_btn != null:
		loadout_load_btn.disabled = not is_host or not has_selection
	if loadout_save_btn != null:
		loadout_save_btn.disabled = not is_host
	if loadout_delete_btn != null:
		loadout_delete_btn.disabled = not is_host or not has_selection or is_last
		loadout_delete_btn.tooltip_text = (
			"Das automatisch gespeicherte Loadout \"Last\" kann nicht gelöscht werden."
			if is_last else "Ausgewähltes Loadout dauerhaft entfernen."
		)
	if loadout_reset_btn != null:
		loadout_reset_btn.disabled = not is_host

func _on_loadout_selected(_index: int) -> void:
	if loadout_refreshing:
		return
	_refresh_loadout_description()
	_refresh_loadout_enabled()

func _on_lobby_loadouts_changed() -> void:
	_refresh_loadout_controls()

# "Last" wurde neu geschrieben: nur die Vorschau aktualisieren, damit ein
# offenes Preset-Dropdown nicht durch einen Listen-Rebuild zurückspringt.
func _on_last_loadout_saved() -> void:
	if _selected_loadout_name() == Global.LOBBY_LAST_LOADOUT:
		_refresh_loadout_description()

func _set_loadout_status(message: String, is_error: bool = false) -> void:
	if loadout_status == null:
		return
	loadout_status.text = message
	loadout_status.add_theme_color_override(
		"font_color", Color(1.0, 0.55, 0.5, 1.0) if is_error else Color(0.55, 0.9, 0.65, 1.0)
	)

func _on_loadout_save_pressed() -> void:
	if not Global.is_local_host():
		return
	var preset_name := loadout_name_edit.text.strip_edges()
	if preset_name.is_empty():
		preset_name = _selected_loadout_name()
	if preset_name.is_empty():
		preset_name = "Mein Loadout"
	if not Global.save_lobby_loadout(preset_name):
		_set_loadout_status("Loadout konnte nicht gespeichert werden.", true)
		SoundManager.play_sound("bounce", 0.2, 0.0)
		return
	loadout_name_edit.text = preset_name
	_refresh_loadout_controls(preset_name)
	_set_loadout_status("Loadout '%s' gespeichert." % preset_name)
	SoundManager.play_sound("confirm")

func _on_loadout_delete_pressed() -> void:
	if not Global.is_local_host():
		return
	var preset_name := _selected_loadout_name()
	if preset_name.is_empty():
		return
	if not Global.delete_lobby_loadout(preset_name):
		_set_loadout_status("Loadout konnte nicht gelöscht werden.", true)
		SoundManager.play_sound("bounce", 0.2, 0.0)
		return
	_refresh_loadout_controls()
	_set_loadout_status("Loadout '%s' gelöscht." % preset_name)
	SoundManager.play_sound("click")

func _on_loadout_reset_pressed() -> void:
	if not Global.is_local_host():
		return
	Global.apply_default_lobby_settings()
	_sync_from_global()
	_refresh_loadout_controls()
	_set_loadout_status("Alle Regeln auf Standard zurückgesetzt.")
	SoundManager.play_sound("confirm")

func _on_loadout_load_pressed() -> void:
	if not Global.is_local_host():
		return
	var preset_name := _selected_loadout_name()
	if preset_name.is_empty():
		return
	if not _apply_lobby_loadout(preset_name):
		return
	_set_loadout_status("Loadout '%s' geladen." % preset_name)
	SoundManager.play_sound("confirm")

func _apply_lobby_loadout(preset_name: String) -> bool:
	var data := Global.get_lobby_loadout(preset_name)
	if data.is_empty():
		_set_loadout_status("Loadout '%s' ist nicht verfügbar." % preset_name, true)
		return false
	var mode := str(data.get("match_mode", Global.match_mode))
	Global.set_match_mode(mode)
	var desired := Global.get_mode_required_players(mode)
	if desired <= 0:
		desired = clampi(int(data.get("player_count", Global.player_count)), 1 if mode == Global.MATCH_MODE_HORDE else Global.MIN_PLAYERS, Global.MAX_PLAYERS)
	if Global.network_mode:
		for i in range(desired + 1, Global.MAX_PLAYERS + 1):
			if NetworkManager.has_client_slot(i):
				NetworkManager.kick_slot(i)
	Global.apply_lobby_settings(data)
	# Sofort als "Last" übernehmen, damit ein Neustart das geladene Preset lädt.
	if Global.lobby_autosave_enabled:
		Global.save_last_lobby_settings()
	_sync_from_global()
	return true

func _add_spin_row(grid: GridContainer, label_text: String, min_value: float, max_value: float, step: float, value: float, hint_text: String) -> SpinBox:
	var label := Label.new()
	label.text = label_text
	label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	grid.add_child(label)

	var spin := SpinBox.new()
	spin.custom_minimum_size = Vector2(130, 0)
	spin.min_value = min_value
	spin.max_value = max_value
	spin.step = step
	spin.value = value
	grid.add_child(spin)

	var hint := Label.new()
	hint.text = hint_text
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	hint.autowrap_mode = 2
	grid.add_child(hint)
	return spin

# --- Modifier-Tab ---

func _build_modifier_tab() -> void:
	_clear_children(modifier_tab)
	modifier_checks.clear()

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	modifier_tab.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	_add_section_title(body, "RUNDEN-MODIFIER", Color(1.0, 0.55, 0.9, 1.0))
	var intro := Label.new()
	intro.text = "Lege fest, wie oft und mit welchen Modifiern eine Runde startet. Die Rate wirkt auf die bisherige Verteilung: 0 % deaktiviert Modifier, 100 % entspricht dem Standard, 200 % garantiert einen zusätzlichen Modifier."
	intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)

	var rate_row := HBoxContainer.new()
	rate_row.add_theme_constant_override("separation", 12)
	body.add_child(rate_row)

	var rate_label := Label.new()
	rate_label.text = "Modifier-Rate:"
	rate_label.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	rate_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rate_row.add_child(rate_label)

	modifier_rate_spin = SpinBox.new()
	modifier_rate_spin.custom_minimum_size = Vector2(150, 0)
	modifier_rate_spin.min_value = LevelModifierDefsClass.RATE_MIN_PERCENT
	modifier_rate_spin.max_value = LevelModifierDefsClass.RATE_MAX_PERCENT
	modifier_rate_spin.step = 10
	modifier_rate_spin.suffix = " %"
	modifier_rate_spin.value = Global.level_modifier_rate_percent
	modifier_rate_spin.value_changed.connect(_on_modifier_rate_changed)
	rate_row.add_child(modifier_rate_spin)

	var rate_hint := Label.new()
	rate_hint.text = "0 % = aus  |  100 % = Standard  |  200 % = garantiert +1"
	rate_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rate_hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	rate_hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
	rate_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rate_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rate_row.add_child(rate_hint)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	body.add_child(header)

	modifier_count_label = Label.new()
	modifier_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modifier_count_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	modifier_count_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	modifier_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(modifier_count_label)

	modifier_all_btn = Button.new()
	modifier_all_btn.text = "ALLE"
	modifier_all_btn.tooltip_text = "Alle verfügbaren Runden-Modifier aktivieren."
	modifier_all_btn.pressed.connect(_on_all_modifiers_pressed)
	header.add_child(modifier_all_btn)

	modifier_none_btn = Button.new()
	modifier_none_btn.text = "KEINE"
	modifier_none_btn.tooltip_text = "Alle Runden-Modifier deaktivieren. Die Rate bleibt unverändert."
	modifier_none_btn.pressed.connect(_on_none_modifiers_pressed)
	header.add_child(modifier_none_btn)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	body.add_child(grid)

	for id in LevelModifierDefsClass.modifier_ids():
		var definition: Dictionary = LevelModifierDefsClass.MODIFIERS[id]
		var check := CheckButton.new()
		check.text = "%s  %s" % [
			str(definition.get("icon", "?")),
			str(definition.get("title", id)),
		]
		check.tooltip_text = LevelModifierDefsClass.tooltip_text(id)
		check.button_pressed = Global.is_level_modifier_enabled(id)
		check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		check.add_theme_font_size_override("font_size", UiTheme.FS_M)
		check.toggled.connect(_on_modifier_toggled.bind(id))
		grid.add_child(check)
		modifier_checks[id] = check

	var note := Label.new()
	note.text = "Nicht kombinierbar: Höhle + Der Boden ist Lava sowie Mondgravitation + Schwerewelt."
	note.add_theme_color_override("font_color", Color(0.6, 0.55, 0.5, 1.0))
	note.add_theme_font_size_override("font_size", UiTheme.FS_S)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)

	_refresh_modifier_controls()

func _refresh_modifier_controls() -> void:
	if modifier_rate_spin == null:
		return
	var is_host := Global.is_local_host()
	modifier_rate_spin.set_value_no_signal(Global.level_modifier_rate_percent)
	modifier_rate_spin.editable = is_host
	for id in modifier_checks.keys():
		var check := modifier_checks[id] as CheckButton
		if check != null:
			check.set_pressed_no_signal(Global.is_level_modifier_enabled(str(id)))
			check.disabled = not is_host
	if modifier_all_btn != null:
		modifier_all_btn.disabled = not is_host
	if modifier_none_btn != null:
		modifier_none_btn.disabled = not is_host
	if modifier_count_label != null:
		var active_count := Global.get_enabled_level_modifier_count()
		var total_count := LevelModifierDefsClass.MODIFIERS.size()
		if Global.level_modifier_rate_percent <= 0:
			modifier_count_label.text = "Modifier-Rate 0 % - Runden-Modifier sind deaktiviert."
		else:
			modifier_count_label.text = "%d von %d Modifiern aktiv  |  Rate %d %%" % [
				active_count,
				total_count,
				Global.level_modifier_rate_percent,
			]

func _on_modifier_rate_changed(value: float) -> void:
	if not Global.is_local_host():
		_refresh_modifier_controls()
		return
	Global.set_level_modifier_rate_percent(int(round(value)))
	SoundManager.play_sound("click")
	_refresh_modifier_controls()
	_update_status()

func _on_modifier_toggled(pressed: bool, id: String) -> void:
	if not Global.is_local_host():
		_refresh_modifier_controls()
		return
	Global.set_level_modifier_enabled(id, pressed)
	SoundManager.play_sound("click")
	_refresh_modifier_controls()
	_update_status()

func _on_all_modifiers_pressed() -> void:
	if not Global.is_local_host():
		return
	Global.set_enabled_level_modifiers(LevelModifierDefsClass.modifier_ids())
	SoundManager.play_sound("click")
	_refresh_modifier_controls()
	_update_status()

func _on_none_modifiers_pressed() -> void:
	if not Global.is_local_host():
		return
	Global.set_enabled_level_modifiers([])
	SoundManager.play_sound("click")
	_refresh_modifier_controls()
	_update_status()

# --- Levels-Tab ---

func _build_levels_tab() -> void:
	if levels_tab == null:
		levels_tab = VBoxContainer.new()
		levels_tab.name = "Levels"
		levels_tab.add_theme_constant_override("separation", 8)
		tabs.add_child(levels_tab)
		tabs.set_tab_title(tabs.get_tab_idx_from_control(levels_tab), "Levels")
	_clear_children(levels_tab)
	level_cards.clear()
	_level_card_ids.clear()

	if level_preview_renderer == null:
		level_preview_renderer = LevelPreviewRendererScript.new()
		level_preview_renderer.name = "LevelPreviewRenderer"
		add_child(level_preview_renderer)
		level_preview_renderer.preview_ready.connect(_on_level_preview_ready)

	_level_card_on = _make_status_style(Color(0.1, 0.13, 0.17, 1.0), Color(0.3, 0.9, 0.55, 0.9))
	_level_card_off = _make_status_style(Color(0.08, 0.08, 0.1, 1.0), Color(0.35, 0.35, 0.4, 0.6))

	level_scroll = ScrollContainer.new()
	level_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	level_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	level_scroll.resized.connect(_update_level_grid_columns)
	levels_tab.add_child(level_scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	level_scroll.add_child(body)

	_add_section_title(body, "LEVELS", Color(0.4, 0.95, 0.6, 1.0))
	level_intro_label = Label.new()
	level_intro_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	level_intro_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	level_intro_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(level_intro_label)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	body.add_child(header)

	level_count_label = Label.new()
	level_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_count_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	level_count_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	level_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(level_count_label)

	level_all_btn = Button.new()
	level_all_btn.text = "ALLE AN"
	level_all_btn.tooltip_text = "Alle Levels wieder aktivieren."
	level_all_btn.pressed.connect(_on_all_levels_pressed)
	header.add_child(level_all_btn)

	level_none_btn = Button.new()
	level_none_btn.text = "ALLE AUS"
	level_none_btn.tooltip_text = "Alle Levels abschalten, um danach gezielt einzelne einzuschalten."
	level_none_btn.pressed.connect(_on_no_levels_pressed)
	header.add_child(level_none_btn)

	level_grid = GridContainer.new()
	level_grid.columns = 4
	level_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_grid.add_theme_constant_override("h_separation", 12)
	level_grid.add_theme_constant_override("v_separation", 12)
	body.add_child(level_grid)

	# Die Liste kommt aus Global.get_lobby_maps() und folgt der Einstellung
	# (Seitenansicht, Draufsicht, Beides, Horde). Neue Maps erscheinen ohne
	# weitere Pflege, die Bilder rendert LevelPreviewRenderer.
	for map_id in Global.get_lobby_maps():
		level_grid.add_child(_create_level_card(map_id))
		_level_card_ids.append(map_id)

	_build_level_viewer()
	_refresh_level_controls()

## Kartenliste folgt Spielart und Modus; eigene Level aus dem Karteneditor
## kommen und gehen. Kacheln nur neu aufbauen, wenn sich die Liste geändert hat.
func _sync_level_cards() -> void:
	if level_grid == null:
		return
	var ids := Global.get_lobby_maps()
	if ids == _level_card_ids:
		return
	for child in level_grid.get_children():
		level_grid.remove_child(child)
		child.queue_free()
	level_cards.clear()
	_level_card_ids = ids
	for map_id in ids:
		level_grid.add_child(_create_level_card(map_id))
	if not _level_viewer_map.is_empty() and not ids.has(_level_viewer_map):
		_close_level_viewer()
	_refresh_level_controls()
	if levels_tab != null and tabs.get_current_tab_control() == levels_tab:
		_request_level_previews()

func _create_level_card(map_id: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = Global.get_map_description(map_id)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	var thumb := Button.new()
	thumb.custom_minimum_size = LEVEL_THUMB_SIZE
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thumb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	thumb.tooltip_text = "%s — Klicken für die Großansicht." % Global.get_map_name(map_id)
	thumb.focus_mode = Control.FOCUS_NONE
	thumb.pressed.connect(_open_level_viewer.bind(map_id))
	vbox.add_child(thumb)

	var texture_rect := TextureRect.new()
	texture_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_rect.offset_left = 4
	texture_rect.offset_top = 4
	texture_rect.offset_right = -4
	texture_rect.offset_bottom = -4
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_rect.texture = LevelPreviewRendererScript.get_cached(map_id)
	thumb.add_child(texture_rect)

	var placeholder := Label.new()
	placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	placeholder.text = "Vorschau wird erstellt …"
	placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	placeholder.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	placeholder.add_theme_font_size_override("font_size", UiTheme.FS_S)
	placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placeholder.visible = texture_rect.texture == null
	thumb.add_child(placeholder)

	var off_badge := Label.new()
	off_badge.text = "AUS"
	off_badge.position = Vector2(10, 8)
	off_badge.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4, 1.0))
	off_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	off_badge.add_theme_constant_override("outline_size", 4)
	off_badge.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	off_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.add_child(off_badge)

	# Ansicht bzw. Horden-Gebiet oben rechts, damit man bei "Beides" und in der
	# Horde sieht, was man vor sich hat.
	var tag_text := ""
	var tag_color := Color(0.55, 0.85, 1.0, 1.0)
	var stage := Global.get_horde_stage_number(map_id) if Global.is_horde_mode() else 0
	if stage > 0:
		tag_text = "GEBIET %d" % stage
		tag_color = Color(1.0, 0.7, 0.35, 1.0)
	elif Global.is_mixed_mode():
		var arena := ArenaMaps.is_arena_map(map_id)
		tag_text = "DRAUFSICHT" if arena else "SEITE"
		tag_color = Color(0.5, 1.0, 0.7, 1.0) if arena else Color(0.55, 0.85, 1.0, 1.0)
	if not tag_text.is_empty():
		var view_badge := Label.new()
		view_badge.text = tag_text
		view_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		view_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		view_badge.offset_left = -160
		view_badge.offset_right = -10
		view_badge.offset_top = 8
		view_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		view_badge.add_theme_color_override("font_color", tag_color)
		view_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
		view_badge.add_theme_constant_override("outline_size", 4)
		view_badge.add_theme_font_size_override("font_size", UiTheme.FS_S)
		view_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.add_child(view_badge)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vbox.add_child(row)

	var name_label := Label.new()
	name_label.text = Global.get_map_name(map_id)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	name_label.clip_text = true
	row.add_child(name_label)

	var check := CheckButton.new()
	check.tooltip_text = "Level an- oder abschalten."
	check.button_pressed = Global.is_map_enabled(map_id)
	check.toggled.connect(_on_level_toggled.bind(map_id))
	# Horden-Gebiete sind fest: nur ansehen, nicht schalten.
	check.visible = Global.get_switchable_maps().has(map_id)
	row.add_child(check)

	level_cards[map_id] = {
		"card": card,
		"texture": texture_rect,
		"placeholder": placeholder,
		"badge": off_badge,
		"name": name_label,
		"check": check,
	}
	return card

func _update_level_grid_columns() -> void:
	if level_grid == null or level_scroll == null:
		return
	var card_width := LEVEL_THUMB_SIZE.x + 24.0 + float(level_grid.get_theme_constant("h_separation"))
	level_grid.columns = clampi(int(floor((level_scroll.size.x - 12.0) / card_width)), 1, 6)

func _refresh_level_controls() -> void:
	if level_count_label == null:
		return
	var is_host := Global.is_local_host()
	for map_id in level_cards.keys():
		var nodes: Dictionary = level_cards[map_id]
		var enabled := Global.is_map_enabled(str(map_id))
		var check := nodes["check"] as CheckButton
		check.set_pressed_no_signal(enabled)
		check.disabled = not is_host
		var card := nodes["card"] as PanelContainer
		card.add_theme_stylebox_override("panel", _level_card_on if enabled else _level_card_off)
		var texture_rect := nodes["texture"] as TextureRect
		texture_rect.modulate = Color(1, 1, 1, 1) if enabled else Color(0.55, 0.55, 0.6, 0.45)
		var badge := nodes["badge"] as Label
		badge.visible = not enabled
		(nodes["name"] as Label).add_theme_color_override(
			"font_color", Color(0.92, 0.95, 1.0, 1.0) if enabled else Color(0.5, 0.52, 0.58, 1.0)
		)
	var horde := Global.is_horde_mode()
	var lobby_maps := Global.get_lobby_maps()
	var total := lobby_maps.size()
	var active := Global.get_enabled_map_ids().size()
	if level_all_btn != null:
		level_all_btn.visible = not horde
		level_all_btn.disabled = not is_host or active == total
	if level_none_btn != null:
		level_none_btn.visible = not horde
		level_none_btn.disabled = not is_host or active == 0
	if level_intro_label != null:
		if horde:
			level_intro_label.text = "Horde: Die Gebiete kommen in dieser Reihenfolge, nach jedem besiegten Boss geht es ins nächste. Wo zwei Karten dieselbe Nummer haben, wird eine davon zufällig gewählt. Ein Klick auf ein Vorschaubild zeigt das Gebiet groß."
		else:
			var view_text := "Seitenansicht"
			if Global.game_mode == Global.GAME_MODE_ARENA:
				view_text = "Draufsicht"
			elif Global.is_mixed_mode():
				view_text = "Seitenansicht und Draufsicht"
			level_intro_label.text = "Karten für %s (Spielart im Regeln-Reiter). Abgeschaltete Levels kommen bei Map „Zufällig“ nicht mehr dran. Ein Klick auf ein Vorschaubild zeigt das Level groß. Ohne aktives Level lässt sich das Match nicht starten." % view_text
	var text := "%d von %d Levels aktiv" % [active, total]
	if horde:
		text = "%d Horden-Gebiete" % HordeDefs.STAGE_MAPS.size()
	elif active == 0:
		text = "Kein Level aktiv – das Match kann so nicht starten."
	elif Global.is_mixed_mode():
		var side_on := Global.get_enabled_side_maps().size()
		var arena_on := Global.get_enabled_arena_maps().size()
		text += " (Seite %d, Draufsicht %d)" % [side_on, arena_on]
		if side_on == 0 or arena_on == 0:
			text += " – es kommt nur die Ansicht mit aktiven Levels dran"
	if not horde and Global.selected_map_id != Global.MAP_RANDOM:
		text += "  |  Feste Map: %s (Regeln-Reiter)" % Global.get_map_name(Global.selected_map_id)
	if not is_host and not horde:
		text += "  |  Nur der Host kann Levels schalten."
	level_count_label.text = text
	_refresh_level_viewer()

func _request_level_previews() -> void:
	if level_preview_renderer == null:
		return
	var missing: Array[String] = []
	for map_id in Global.get_lobby_maps():
		if not LevelPreviewRendererScript.has_cached(map_id):
			missing.append(map_id)
	if not missing.is_empty():
		level_preview_renderer.request(missing)

func _on_level_preview_ready(map_id: String, texture: Texture2D) -> void:
	if level_cards.has(map_id):
		var nodes: Dictionary = level_cards[map_id]
		var texture_rect := nodes["texture"] as TextureRect
		texture_rect.texture = texture
		var placeholder := nodes["placeholder"] as Label
		placeholder.visible = false
	if map_id == _level_viewer_map:
		_refresh_level_viewer()

func _on_level_toggled(pressed: bool, map_id: String) -> void:
	if not Global.is_local_host():
		_refresh_level_controls()
		return
	Global.set_map_enabled(map_id, pressed)
	SoundManager.play_sound("click")
	_refresh_level_controls()
	_update_status()

func _on_all_levels_pressed() -> void:
	if not Global.is_local_host():
		return
	# Nur die Karten der aktuellen Spielart; die andere Ansicht bleibt wie sie ist.
	var lobby_maps := Global.get_lobby_maps()
	var keep: Array[String] = []
	for map_id in Global.disabled_map_ids:
		if not lobby_maps.has(map_id):
			keep.append(map_id)
	Global.set_disabled_maps(keep)
	SoundManager.play_sound("click")
	_refresh_level_controls()
	_update_status()

func _on_no_levels_pressed() -> void:
	if not Global.is_local_host():
		return
	var target: Array[String] = Global.disabled_map_ids.duplicate()
	for map_id in Global.get_lobby_maps():
		if not target.has(map_id):
			target.append(map_id)
	Global.set_disabled_maps(target)
	SoundManager.play_sound("click")
	_refresh_level_controls()
	_update_status()

func _on_map_pool_changed() -> void:
	_refresh_level_controls()
	_refresh_map_controls()
	_update_status()

# --- Powerups-Tab ---

func _build_powerups_tab() -> void:
	if powerups_tab == null:
		powerups_tab = VBoxContainer.new()
		powerups_tab.name = "Powerups"
		powerups_tab.add_theme_constant_override("separation", 8)
		tabs.add_child(powerups_tab)
		tabs.set_tab_title(tabs.get_tab_idx_from_control(powerups_tab), "Powerups")
	_clear_children(powerups_tab)
	powerup_cards.clear()

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	powerups_tab.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	_add_section_title(body, "POWERUPS", Color(1.0, 0.8, 0.3, 1.0))
	var intro := Label.new()
	intro.text = "Powerups liegen zufällig in der Arena, fallen aus Kisten und kommen beim Modifier „Powerup-Regen“. Abgeschaltete Powerups erscheinen nicht mehr. Sind alle aus, gibt es keine Powerups, keinen Powerup-Regen und keine Powerup-Karten im Draft."
	intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	body.add_child(header)

	powerup_count_label = Label.new()
	powerup_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	powerup_count_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	powerup_count_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	powerup_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	powerup_count_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(powerup_count_label)

	powerup_all_btn = Button.new()
	powerup_all_btn.text = "ALLE AN"
	powerup_all_btn.tooltip_text = "Alle Powerups wieder aktivieren."
	powerup_all_btn.pressed.connect(_on_all_powerups_pressed)
	header.add_child(powerup_all_btn)

	powerup_none_btn = Button.new()
	powerup_none_btn.text = "ALLE AUS"
	powerup_none_btn.tooltip_text = "Alle Powerups abschalten: Runden ohne Powerups."
	powerup_none_btn.pressed.connect(_on_no_powerups_pressed)
	header.add_child(powerup_none_btn)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	body.add_child(grid)

	for kind in Global.POWERUP_KINDS:
		grid.add_child(_create_powerup_card(kind))

	_refresh_powerup_controls()

func _create_powerup_card(kind: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = Global.get_powerup_description(kind)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	card.add_child(vbox)

	# Vorschau: dasselbe Powerup wie in der Arena, nur ohne Kollision.
	var preview := Control.new()
	preview.custom_minimum_size = POWERUP_PREVIEW_SIZE
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(preview)

	var powerup := PowerupScene.instantiate()
	powerup.set("kind", kind)
	powerup.set("is_replica", true)
	powerup.position = Vector2(POWERUP_PREVIEW_SIZE.x * 0.5, POWERUP_PREVIEW_SIZE.y * 0.5 - 10.0)
	preview.add_child(powerup)
	# Die Vorschau bleibt mittig, auch wenn die Karte breiter wird.
	preview.resized.connect(func() -> void:
		if is_instance_valid(powerup):
			powerup.position = Vector2(preview.size.x * 0.5, preview.size.y * 0.5 - 10.0)
	)

	var off_badge := Label.new()
	off_badge.text = "AUS"
	off_badge.position = Vector2(6, 4)
	off_badge.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4, 1.0))
	off_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	off_badge.add_theme_constant_override("outline_size", 4)
	off_badge.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	off_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.add_child(off_badge)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	vbox.add_child(row)

	var name_label := Label.new()
	name_label.text = Global.get_powerup_name(kind)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	name_label.clip_text = true
	row.add_child(name_label)

	var check := CheckButton.new()
	check.tooltip_text = "Powerup an- oder abschalten."
	check.button_pressed = Global.is_powerup_enabled(kind)
	check.toggled.connect(_on_powerup_toggled.bind(kind))
	row.add_child(check)

	var desc := Label.new()
	desc.text = Global.get_powerup_description(kind)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(POWERUP_PREVIEW_SIZE.x, 0)
	desc.add_theme_font_size_override("font_size", UiTheme.FS_S)
	vbox.add_child(desc)

	powerup_cards[kind] = {
		"card": card,
		"preview": powerup,
		"badge": off_badge,
		"name": name_label,
		"desc": desc,
		"check": check,
	}
	return card

func _refresh_powerup_controls() -> void:
	if powerup_count_label == null:
		return
	var is_host := Global.is_local_host()
	for kind in powerup_cards.keys():
		var nodes: Dictionary = powerup_cards[kind]
		var enabled := Global.is_powerup_enabled(str(kind))
		# Auto-Angriff ohne Nahkampfwaffe erscheint trotz Schalter nicht.
		var melee_blocked: bool = str(kind) == "auto_attack" and not Global.melee_enabled
		var active := enabled and not melee_blocked
		var check := nodes["check"] as CheckButton
		check.set_pressed_no_signal(enabled)
		check.disabled = not is_host
		var card := nodes["card"] as PanelContainer
		card.add_theme_stylebox_override("panel", _level_card_on if active else _level_card_off)
		var preview := nodes["preview"] as Node2D
		if is_instance_valid(preview):
			preview.modulate = Color(1, 1, 1, 1) if active else Color(0.55, 0.55, 0.6, 0.45)
		var badge := nodes["badge"] as Label
		badge.visible = not active
		badge.text = "NAHKAMPF AUS" if enabled and melee_blocked else "AUS"
		(nodes["name"] as Label).add_theme_color_override(
			"font_color", Color(0.92, 0.95, 1.0, 1.0) if active else Color(0.5, 0.52, 0.58, 1.0)
		)
		(nodes["desc"] as Label).add_theme_color_override(
			"font_color", Color(0.66, 0.7, 0.8, 1.0) if active else Color(0.45, 0.47, 0.52, 1.0)
		)
	if powerup_all_btn != null:
		powerup_all_btn.disabled = not is_host or Global.disabled_powerup_kinds.is_empty()
	if powerup_none_btn != null:
		powerup_none_btn.disabled = not is_host \
			or Global.disabled_powerup_kinds.size() >= Global.POWERUP_KINDS.size()
	var total := Global.POWERUP_KINDS.size()
	var active_count := Global.get_active_powerup_kinds().size()
	var text := "%d von %d Powerups aktiv" % [active_count, total]
	if active_count == 0:
		text = "Keine Powerups aktiv – Runden laufen ohne Powerups."
	if not Global.melee_enabled and Global.is_powerup_enabled("auto_attack"):
		text += "  |  Auto-Angriff ruht, solange Nahkampf aus ist."
	if not is_host:
		text += "  |  Nur der Host kann Powerups schalten."
	powerup_count_label.text = text

func _on_powerup_toggled(pressed: bool, kind: String) -> void:
	if not Global.is_local_host():
		_refresh_powerup_controls()
		return
	Global.set_powerup_enabled(kind, pressed)
	SoundManager.play_sound("click")
	_refresh_powerup_controls()

func _on_all_powerups_pressed() -> void:
	if not Global.is_local_host():
		return
	Global.set_disabled_powerups([])
	SoundManager.play_sound("click")
	_refresh_powerup_controls()

func _on_no_powerups_pressed() -> void:
	if not Global.is_local_host():
		return
	Global.set_disabled_powerups(Global.POWERUP_KINDS)
	SoundManager.play_sound("click")
	_refresh_powerup_controls()

func _on_powerup_pool_changed() -> void:
	_refresh_powerup_controls()
	# Powerup-Karten hängen davon ab, ob überhaupt Powerups aktiv sind.
	_refresh_ban_states()

# --- Handicaps: Leben und Schaden pro Spieler (nur Host) ---

func _build_handicaps_tab() -> void:
	if handicaps_tab == null:
		handicaps_tab = VBoxContainer.new()
		handicaps_tab.name = "Handicaps"
		handicaps_tab.add_theme_constant_override("separation", 8)
		tabs.add_child(handicaps_tab)
	_clear_children(handicaps_tab)
	handicap_rows.clear()
	_handicap_row_signature = ""

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	handicaps_tab.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	scroll.add_child(body)

	_add_section_title(body, "HANDICAPS", Color(1.0, 0.62, 0.35, 1.0))
	var intro := Label.new()
	intro.text = "Gleicht unterschiedlich starke Spieler aus. LEBEN skaliert die maximalen Leben nach Helden- und Kartenwerten, SCHADEN skaliert jeden Schaden, den der Spieler anderen zufügt (Schüsse, Nahkampf, Fähigkeiten, Flächen). Erlaubt sind %d %% bis %d %%." % [
		Global.HANDICAP_PERCENT_MIN, Global.HANDICAP_PERCENT_MAX,
	]
	intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(intro)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	body.add_child(header)

	handicap_summary_label = Label.new()
	handicap_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	handicap_summary_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	handicap_summary_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	handicap_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	handicap_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(handicap_summary_label)

	handicap_reset_btn = Button.new()
	handicap_reset_btn.text = "ALLE 100 %"
	handicap_reset_btn.tooltip_text = "Alle Handicaps zurücksetzen."
	handicap_reset_btn.pressed.connect(_on_handicaps_reset_pressed)
	header.add_child(handicap_reset_btn)

	handicap_rows_box = VBoxContainer.new()
	handicap_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	handicap_rows_box.add_theme_constant_override("separation", 8)
	body.add_child(handicap_rows_box)

	_refresh_handicap_controls()

func _rebuild_handicap_rows(slots: Array[int]) -> void:
	_clear_children(handicap_rows_box)
	handicap_rows.clear()
	for slot in slots:
		handicap_rows_box.add_child(_create_handicap_row(slot))

func _create_handicap_row(slot: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _level_card_on)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	card.add_child(row)

	var name_box := VBoxContainer.new()
	name_box.custom_minimum_size = Vector2(230, 0)
	name_box.add_theme_constant_override("separation", 2)
	row.add_child(name_box)

	var name_label := Label.new()
	name_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	name_label.clip_text = true
	name_box.add_child(name_label)

	var info_label := Label.new()
	info_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	info_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	name_box.add_child(info_label)

	var hp := _add_handicap_slider(row, "LEBEN", "Maximale Leben dieses Spielers.")
	(hp[0] as HSlider).value_changed.connect(_on_handicap_hp_changed.bind(slot))
	var dmg := _add_handicap_slider(row, "SCHADEN", "Schaden, den dieser Spieler anderen zufügt.")
	(dmg[0] as HSlider).value_changed.connect(_on_handicap_damage_changed.bind(slot))

	var auto := CheckButton.new()
	auto.text = "BARRIERE AUTO"
	auto.tooltip_text = "Barriere automatisch: Ist sie bereit, zündet ein Treffer sie selbst und sie fängt ihn ab (praktisch im Horden-Modus). Gift- und Brandticks lösen sie nicht aus. Jeder Spieler stellt das für sich ein, der Host für alle."
	auto.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	auto.toggled.connect(_on_barrier_auto_toggled.bind(slot))
	row.add_child(auto)

	var reset := Button.new()
	reset.text = "100 %"
	reset.tooltip_text = "Handicap dieses Spielers zurücksetzen."
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(_on_handicap_slot_reset.bind(slot))
	row.add_child(reset)

	handicap_rows[slot] = {
		"card": card,
		"name": name_label,
		"info": info_label,
		"hp_slider": hp[0],
		"hp_value": hp[1],
		"dmg_slider": dmg[0],
		"dmg_value": dmg[1],
		"reset": reset,
		"barrier_auto": auto,
	}
	return card

# Gibt [HSlider, Wert-Label] zurück.
func _add_handicap_slider(row: HBoxContainer, caption: String, tooltip: String) -> Array:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 2)
	box.tooltip_text = tooltip
	row.add_child(box)

	var top := HBoxContainer.new()
	box.add_child(top)
	var cap := Label.new()
	cap.text = caption
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cap.add_theme_font_size_override("font_size", UiTheme.FS_S)
	cap.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	top.add_child(cap)
	var value := Label.new()
	value.add_theme_font_size_override("font_size", UiTheme.FS_M)
	top.add_child(value)

	var slider := HSlider.new()
	slider.min_value = Global.HANDICAP_PERCENT_MIN
	slider.max_value = Global.HANDICAP_PERCENT_MAX
	slider.step = Global.HANDICAP_PERCENT_STEP
	slider.tick_count = int((Global.HANDICAP_PERCENT_MAX - Global.HANDICAP_PERCENT_MIN) / 50) + 1
	slider.ticks_on_borders = true
	slider.value = Global.HANDICAP_PERCENT_DEFAULT
	slider.custom_minimum_size = Vector2(160, 24)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.tooltip_text = tooltip
	box.add_child(slider)
	return [slider, value]

func _handicap_value_color(percent: int) -> Color:
	if percent > Global.HANDICAP_PERCENT_DEFAULT:
		return Color(1.0, 0.78, 0.35, 1.0)
	if percent < Global.HANDICAP_PERCENT_DEFAULT:
		return Color(0.5, 0.78, 1.0, 1.0)
	return Color(0.75, 0.78, 0.85, 1.0)

func _refresh_handicap_controls() -> void:
	if handicaps_tab == null or handicap_rows_box == null:
		return
	var slots: Array[int] = Global.get_active_player_indices()
	var signature := str(slots)
	if signature != _handicap_row_signature:
		_handicap_row_signature = signature
		_rebuild_handicap_rows(slots)
	var is_host := Global.is_local_host()
	var changed_count := 0
	for slot_key in handicap_rows.keys():
		var slot := int(slot_key)
		var nodes: Dictionary = handicap_rows[slot_key]
		var hp_pct := Global.get_hp_handicap_percent(slot)
		var dmg_pct := Global.get_damage_handicap_percent(slot)
		if hp_pct != Global.HANDICAP_PERCENT_DEFAULT or dmg_pct != Global.HANDICAP_PERCENT_DEFAULT:
			changed_count += 1
		var name_label := nodes["name"] as Label
		name_label.text = _slot_short_name(slot)
		var tint := _character_team_tint(slot)
		name_label.add_theme_color_override("font_color", tint.lightened(0.35) if tint.a > 0.0 else Color(0.92, 0.95, 1.0, 1.0))
		var hero := Global.get_hero(Global.get_player_hero_id(slot))
		var base_hp := float(Global.get_effective_base_hp(hero))
		var hero_name := hero.name if hero != null else "?"
		(nodes["info"] as Label).text = "%s · %d Leben · %d Schuss" % [
			hero_name,
			int(round(base_hp * float(hp_pct) / 100.0)),
			int(round(Global.base_damage * float(dmg_pct) / 100.0)),
		]
		for pair in [["hp_slider", "hp_value", hp_pct], ["dmg_slider", "dmg_value", dmg_pct]]:
			var slider := nodes[pair[0]] as HSlider
			slider.set_value_no_signal(int(pair[2]))
			slider.editable = is_host
			var value := nodes[pair[1]] as Label
			value.text = "%d %%" % int(pair[2])
			value.add_theme_color_override("font_color", _handicap_value_color(int(pair[2])))
		var auto := nodes["barrier_auto"] as CheckButton
		auto.set_pressed_no_signal(Global.get_barrier_auto(slot))
		auto.disabled = not Global.can_edit_barrier_auto(slot)
		var reset := nodes["reset"] as Button
		reset.disabled = not is_host \
			or (hp_pct == Global.HANDICAP_PERCENT_DEFAULT and dmg_pct == Global.HANDICAP_PERCENT_DEFAULT)
		reset.visible = is_host
	if handicap_reset_btn != null:
		handicap_reset_btn.disabled = not is_host or not Global.has_handicaps()
		handicap_reset_btn.visible = is_host
	var text := "Alle Spieler auf 100 %."
	if changed_count > 0:
		text = "%d Spieler mit Handicap." % changed_count
	if not is_host:
		text += "  |  Nur der Host kann Handicaps einstellen, BARRIERE AUTO stellt jeder für sich."
	handicap_summary_label.text = text
	var idx := tabs.get_tab_idx_from_control(handicaps_tab)
	if idx >= 0:
		tabs.set_tab_title(idx, "Handicaps •" if Global.has_handicaps() else "Handicaps")

func _on_handicap_hp_changed(value: float, slot: int) -> void:
	if not Global.is_local_host():
		_refresh_handicap_controls()
		return
	Global.set_hp_handicap(slot, int(value))

func _on_handicap_damage_changed(value: float, slot: int) -> void:
	if not Global.is_local_host():
		_refresh_handicap_controls()
		return
	Global.set_damage_handicap(slot, int(value))

func _on_barrier_auto_toggled(enabled: bool, slot: int) -> void:
	if not Global.can_edit_barrier_auto(slot):
		_refresh_handicap_controls()
		return
	if Global.network_mode and not Global.is_local_host():
		NetworkManager.request_barrier_auto(enabled)
	Global.set_barrier_auto(slot, enabled)
	SoundManager.play_sound("click")

func _on_handicap_slot_reset(slot: int) -> void:
	if not Global.is_local_host():
		return
	Global.set_hp_handicap(slot, Global.HANDICAP_PERCENT_DEFAULT)
	Global.set_damage_handicap(slot, Global.HANDICAP_PERCENT_DEFAULT)
	SoundManager.play_sound("click")

func _on_handicaps_reset_pressed() -> void:
	if not Global.is_local_host():
		return
	Global.reset_handicaps()
	SoundManager.play_sound("click")

# Großansicht: liegt als eigenes Overlay über dem gesamten Lobby-Panel.
func _build_level_viewer() -> void:
	if level_viewer != null:
		return
	level_viewer = Control.new()
	level_viewer.name = "LevelViewer"
	level_viewer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_viewer.visible = false
	level_viewer.mouse_filter = Control.MOUSE_FILTER_STOP
	level_viewer.gui_input.connect(_on_level_viewer_gui_input)
	add_child(level_viewer)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.8)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(_on_level_viewer_backdrop_input)
	level_viewer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_viewer.add_child(center)

	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_status_style(Color(0.07, 0.08, 0.11, 0.98), Color(0.4, 0.95, 0.6, 0.9)))
	center.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.tooltip_text = "Vorheriges Level (Pfeil links)"
	prev_btn.pressed.connect(_step_level_viewer.bind(-1))
	header.add_child(prev_btn)

	level_viewer_title = Label.new()
	level_viewer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_viewer_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_viewer_title.add_theme_font_size_override("font_size", UiTheme.FS_XL)
	level_viewer_title.add_theme_color_override("font_color", Color(0.4, 0.95, 0.6, 1.0))
	header.add_child(level_viewer_title)

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.tooltip_text = "Nächstes Level (Pfeil rechts)"
	next_btn.pressed.connect(_step_level_viewer.bind(1))
	header.add_child(next_btn)

	level_viewer_close_btn = Button.new()
	level_viewer_close_btn.text = "✕"
	level_viewer_close_btn.tooltip_text = "Schließen (Esc)"
	level_viewer_close_btn.pressed.connect(_close_level_viewer)
	header.add_child(level_viewer_close_btn)

	var image_frame := Control.new()
	image_frame.name = "ImageFrame"
	vbox.add_child(image_frame)
	level_viewer_texture = TextureRect.new()
	level_viewer_texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_viewer_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	level_viewer_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	level_viewer_texture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	level_viewer_texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image_frame.add_child(level_viewer_texture)
	level_viewer_placeholder = Label.new()
	level_viewer_placeholder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	level_viewer_placeholder.text = "Vorschau wird erstellt …"
	level_viewer_placeholder.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_viewer_placeholder.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_viewer_placeholder.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	level_viewer_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image_frame.add_child(level_viewer_placeholder)

	level_viewer_desc = Label.new()
	level_viewer_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	level_viewer_desc.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	level_viewer_desc.add_theme_font_size_override("font_size", UiTheme.FS_M)
	vbox.add_child(level_viewer_desc)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)

	level_viewer_check = CheckButton.new()
	level_viewer_check.text = "Level aktiv"
	level_viewer_check.add_theme_font_size_override("font_size", UiTheme.FS_M)
	level_viewer_check.toggled.connect(_on_level_viewer_toggled)
	footer.add_child(level_viewer_check)

	level_viewer_status = Label.new()
	level_viewer_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_viewer_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_viewer_status.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	level_viewer_status.add_theme_font_size_override("font_size", UiTheme.FS_S)
	footer.add_child(level_viewer_status)

func _open_level_viewer(map_id: String) -> void:
	if level_viewer == null or not Global.get_lobby_maps().has(map_id):
		return
	_level_viewer_map = map_id
	# Bildgröße an das Fenster anpassen (16:9, Platz für Kopf- und Fußzeile).
	var screen := get_viewport().get_visible_rect().size
	var width := minf(screen.x * 0.82, (screen.y - 220.0) * 16.0 / 9.0)
	width = maxf(width, 320.0)
	var frame := level_viewer_texture.get_parent() as Control
	frame.custom_minimum_size = Vector2(width, width * 9.0 / 16.0)
	level_viewer_desc.custom_minimum_size = Vector2(width, 0)
	level_viewer.visible = true
	level_viewer_close_btn.grab_focus()
	if level_preview_renderer != null and not LevelPreviewRendererScript.has_cached(map_id):
		level_preview_renderer.prioritize(map_id)
	SoundManager.play_sound("click")
	_refresh_level_viewer()

func _close_level_viewer() -> void:
	if level_viewer == null:
		return
	level_viewer.visible = false
	_level_viewer_map = ""

func _step_level_viewer(direction: int) -> void:
	var ids := Global.get_lobby_maps()
	if _level_viewer_map.is_empty() or ids.is_empty():
		return
	var index := ids.find(_level_viewer_map)
	_open_level_viewer(ids[posmod(index + direction, ids.size())])

func _refresh_level_viewer() -> void:
	if level_viewer == null or not level_viewer.visible or _level_viewer_map.is_empty():
		return
	var map_id := _level_viewer_map
	var ids := Global.get_lobby_maps()
	var index := ids.find(map_id)
	level_viewer_title.text = "%s  (%d/%d)" % [Global.get_map_name(map_id), index + 1, ids.size()]
	level_viewer_desc.text = Global.get_map_description(map_id)
	var texture := LevelPreviewRendererScript.get_cached(map_id)
	level_viewer_texture.texture = texture
	level_viewer_placeholder.visible = texture == null
	var enabled := Global.is_map_enabled(map_id)
	level_viewer_texture.modulate = Color(1, 1, 1, 1) if enabled else Color(0.6, 0.6, 0.65, 0.6)
	level_viewer_check.set_pressed_no_signal(enabled)
	level_viewer_check.disabled = not Global.is_local_host()
	level_viewer_check.visible = Global.get_switchable_maps().has(map_id)
	if Global.is_horde_mode():
		var stage := Global.get_horde_stage_number(map_id)
		level_viewer_status.text = "Horden-Gebiet %d." % stage if stage > 0 else ""
	elif ArenaMaps.is_arena_map(map_id):
		level_viewer_status.text = "Draufsicht: Raster der Karte von oben." if Global.is_local_host() else "Nur der Host kann Levels schalten."
	elif not Global.is_local_host():
		level_viewer_status.text = "Nur der Host kann Levels schalten."
	elif not Global.has_enabled_maps():
		level_viewer_status.text = "Kein Level aktiv – das Match kann so nicht starten."
	else:
		level_viewer_status.text = "Beispiel-Aufbau: Zusatzplattformen und Objekte wechseln jede Runde."

func _on_level_viewer_toggled(pressed: bool) -> void:
	if _level_viewer_map.is_empty():
		return
	_on_level_toggled(pressed, _level_viewer_map)

func _on_level_viewer_backdrop_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_close_level_viewer()
		get_viewport().set_input_as_handled()

# Tasten erreichen das Overlay über den fokussierten Schließen-Button.
func _on_level_viewer_gui_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_close_level_viewer()
		level_viewer.accept_event()
	elif event.is_action_pressed("ui_left"):
		_step_level_viewer(-1)
		level_viewer.accept_event()
	elif event.is_action_pressed("ui_right"):
		_step_level_viewer(1)
		level_viewer.accept_event()

# --- Karten-Tab ---

func _build_cards_tab() -> void:
	_clear_children(cards_tab)
	rarity_spins.clear()
	ban_checks.clear()
	ban_icons.clear()
	ban_panels.clear()
	ban_meta_labels.clear()
	pool_checks.clear()

	# Ganzer Tab-Inhalt in einem ScrollContainer, damit Pools und Seltenheiten
	# beim Scrollen mitwandern statt dauerhaft Platz zu belegen.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cards_tab.add_child(scroll)

	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)

	_add_section_title(body, "KARTENPOOLS", Color(0.45, 0.9, 1.0, 1.0))
	var pool_intro := Label.new()
	pool_intro.text = "Nur Karten aus aktiven Pools erscheinen im Draft. Mindestens ein Pool bleibt aktiv; Ausbaukarten erben den Pool ihrer Grundkarte. Karten eines abgeschalteten Pools sind unten gesperrt und lassen sich einzeln wieder freigeben."
	pool_intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	pool_intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	pool_intro.autowrap_mode = 2
	body.add_child(pool_intro)

	var pool_header := HBoxContainer.new()
	pool_header.add_theme_constant_override("separation", 12)
	body.add_child(pool_header)

	pool_count_label = Label.new()
	pool_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_count_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	pool_count_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	pool_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pool_header.add_child(pool_count_label)

	all_pools_btn = Button.new()
	all_pools_btn.text = "Alle Pools"
	all_pools_btn.tooltip_text = "Aktiviert alle Kartenpools für den Draft."
	all_pools_btn.pressed.connect(_on_all_card_pools_pressed)
	pool_header.add_child(all_pools_btn)

	var pool_grid := GridContainer.new()
	# Vier Pools in einer Reihe.
	pool_grid.columns = 4
	pool_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pool_grid.add_theme_constant_override("h_separation", 12)
	pool_grid.add_theme_constant_override("v_separation", 2)
	body.add_child(pool_grid)

	for pool in Global.CARD_POOLS:
		var cb := CheckButton.new()
		cb.text = pool
		cb.button_pressed = Global.is_card_pool_enabled(pool)
		cb.tooltip_text = Global.CARD_POOL_DESCRIPTIONS.get(pool, "")
		cb.add_theme_font_size_override("font_size", UiTheme.FS_M)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.toggled.connect(_on_card_pool_toggled.bind(pool, cb))
		pool_grid.add_child(cb)
		pool_checks[pool] = cb

	var chart_intro := Label.new()
	chart_intro.text = "Verteilung aller aktuell verfügbaren Karten (aktive Pools und Freigaben, ohne Sperren): Haupt-Tags, Sub-Tags je Haupt-Tag und Seltenheiten."
	chart_intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	chart_intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	chart_intro.autowrap_mode = 2
	body.add_child(chart_intro)
	pool_charts_box = VBoxContainer.new()
	pool_charts_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(pool_charts_box)

	body.add_child(HSeparator.new())
	_add_section_title(body, "SELTENHEITEN", Color(1.0, 0.72, 0.3, 1.0))
	var intro := Label.new()
	intro.text = "Prozentsatz pro Seltenheit im Kartenangebot. Die Summe wird automatisch normalisiert; alle 0 % bedeutet Gleichverteilung."
	intro.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	intro.add_theme_font_size_override("font_size", UiTheme.FS_S)
	intro.autowrap_mode = 2
	body.add_child(intro)

	var rarity_grid := GridContainer.new()
	rarity_grid.columns = 5
	rarity_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rarity_grid.add_theme_constant_override("h_separation", 12)
	rarity_grid.add_theme_constant_override("v_separation", 4)
	body.add_child(rarity_grid)

	for rarity in Global.RARITY_ORDER:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_theme_constant_override("separation", 3)
		rarity_grid.add_child(cell)

		var label := Label.new()
		label.text = rarity
		label.add_theme_color_override("font_color", CardDatabase.get_rarity_color(rarity))
		label.add_theme_font_size_override("font_size", UiTheme.FS_M)
		cell.add_child(label)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		cell.add_child(row)

		var spin := SpinBox.new()
		spin.custom_minimum_size = Vector2(110, 0)
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		spin.min_value = 0
		spin.max_value = 100
		spin.step = 0.1
		spin.value = Global.get_rarity_percent(rarity)
		spin.value_changed.connect(_on_rarity_percent_changed.bind(rarity))
		# Deutsches Komma ("0,5") beim Tippen in einen Punkt wandeln, sonst
		# verwirft die SpinBox die Eingabe.
		var spin_edit := spin.get_line_edit()
		spin_edit.text_changed.connect(func(text: String) -> void:
			if text.contains(","):
				var caret := spin_edit.caret_column
				spin_edit.text = text.replace(",", ".")
				spin_edit.caret_column = caret
		)
		row.add_child(spin)
		rarity_spins[rarity] = spin

		var percent := Label.new()
		percent.text = "%"
		percent.add_theme_font_size_override("font_size", UiTheme.FS_M)
		row.add_child(percent)

	rarity_sum_label = Label.new()
	rarity_sum_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	rarity_sum_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	body.add_child(rarity_sum_label)

	var legend := Label.new()
	legend.text = "Kartenrahmen: außen = Seltenheit, innen = Effektfarbe der Karte."
	legend.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	legend.add_theme_font_size_override("font_size", UiTheme.FS_S)
	body.add_child(legend)

	body.add_child(HSeparator.new())

	var ban_header := HBoxContainer.new()
	ban_header.add_theme_constant_override("separation", 12)
	body.add_child(ban_header)

	var ban_title := Label.new()
	ban_title.text = "Powerup-Karten sperren:"
	ban_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ban_title.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	ban_header.add_child(ban_title)

	ban_count = Label.new()
	ban_count.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	ban_count.add_theme_font_size_override("font_size", UiTheme.FS_S)
	ban_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ban_header.add_child(ban_count)

	unban_btn = Button.new()
	unban_btn.text = "Alle entsperren"
	unban_btn.tooltip_text = "Hebt alle Einzelsperren auf. Karten aus abgeschalteten Pools bleiben gesperrt."
	unban_btn.pressed.connect(_on_unban_all)
	ban_header.add_child(unban_btn)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 10)
	body.add_child(filter_row)

	ban_filter_btn = MenuButton.new()
	ban_filter_btn.text = "Filter ▾"
	ban_filter_btn.flat = false
	ban_filter_btn.tooltip_text = "Kartenliste nach Haupt-Tags (Pools) und Sub-Tags filtern."
	filter_row.add_child(ban_filter_btn)
	_build_ban_filter_menu()

	ban_filter_label = Label.new()
	ban_filter_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ban_filter_label.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	ban_filter_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	ban_filter_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ban_filter_label.autowrap_mode = 2
	filter_row.add_child(ban_filter_label)

	var filter_reset := Button.new()
	filter_reset.text = "Filter zurücksetzen"
	filter_reset.pressed.connect(_on_ban_filter_reset)
	filter_row.add_child(filter_reset)

	ban_sections = VBoxContainer.new()
	ban_sections.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ban_sections.add_theme_constant_override("separation", 4)
	body.add_child(ban_sections)

	_build_ban_sections()

func _on_card_rarity_changed() -> void:
	# Automatische Aufwertungen können während eines Matches passieren. Die
	# Kartenliste wird deshalb im Hintergrund neu gruppiert, damit die Lobby
	# beim nächsten Öffnen sofort die aktuelle Seltenheit zeigt.
	if ban_sections != null and is_instance_valid(ban_sections):
		_build_ban_sections()
		_refresh_host_controls()

func _build_ban_sections() -> void:
	_clear_children(ban_sections)
	ban_checks.clear()
	ban_icons.clear()
	ban_panels.clear()
	ban_meta_labels.clear()

	var grouped: Dictionary = {}
	var shown := 0
	for card in CardDatabase.all_cards:
		if not _card_matches_ban_filter(card):
			continue
		shown += 1
		if not grouped.has(card.rarity):
			grouped[card.rarity] = []
		grouped[card.rarity].append(card)

	for rarity in Global.RARITY_ORDER:
		if grouped.has(rarity):
			_add_ban_section(rarity, grouped[rarity])
			grouped.erase(rarity)
	for rarity in grouped.keys():
		_add_ban_section(str(rarity), grouped[rarity])
	_update_ban_filter_label(shown)
	if shown == 0:
		var empty := Label.new()
		empty.text = "Keine Karte passt zum Filter."
		empty.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		empty.add_theme_font_size_override("font_size", UiTheme.FS_S)
		ban_sections.add_child(empty)
	_refresh_ban_states()

# --- Filter der Powerup-Kartenliste ---

func _build_ban_filter_menu() -> void:
	var popup := ban_filter_btn.get_popup()
	popup.clear()
	popup.hide_on_checkable_item_selection = false
	_ban_filter_item_tags.clear()
	var next_id := 0
	popup.add_separator("Haupt-Tags")
	for pool in Global.CARD_POOLS:
		popup.add_check_item(pool, next_id)
		popup.set_item_checked(popup.get_item_index(next_id), ban_filter_main.has(pool))
		popup.set_item_tooltip(popup.get_item_index(next_id), Global.CARD_POOL_DESCRIPTIONS.get(pool, ""))
		_ban_filter_item_tags[next_id] = ["main", pool]
		next_id += 1
	var groups: Array = Global.CARD_POOLS.duplicate()
	groups.append("Allgemein")
	for group in groups:
		var tags: Array = []
		if group == "Allgemein":
			tags.append_array(CardDatabase.SHARED_SUB_TAGS)
		else:
			tags.append_array(CardDatabase.SUB_TAG_GROUPS.get(group, []))
		popup.add_separator("Sub-Tags · %s" % group)
		for tag in tags:
			popup.add_check_item(str(tag), next_id)
			popup.set_item_checked(popup.get_item_index(next_id), ban_filter_sub.has(str(tag)))
			popup.set_item_tooltip(popup.get_item_index(next_id), CardDatabase.SUB_TAG_DESCRIPTIONS.get(str(tag), ""))
			_ban_filter_item_tags[next_id] = ["sub", str(tag)]
			next_id += 1
	if not popup.id_pressed.is_connected(_on_ban_filter_id_pressed):
		popup.id_pressed.connect(_on_ban_filter_id_pressed)

func _on_ban_filter_id_pressed(id: int) -> void:
	if not _ban_filter_item_tags.has(id):
		return
	var entry: Array = _ban_filter_item_tags[id]
	var kind := str(entry[0])
	var tag := str(entry[1])
	var target: Array[String] = ban_filter_main if kind == "main" else ban_filter_sub
	if target.has(tag):
		target.erase(tag)
	else:
		target.append(tag)
	var popup := ban_filter_btn.get_popup()
	popup.set_item_checked(popup.get_item_index(id), target.has(tag))
	SoundManager.play_sound("click")
	_build_ban_sections()
	_refresh_host_controls()

func _on_ban_filter_reset() -> void:
	if ban_filter_main.is_empty() and ban_filter_sub.is_empty():
		return
	ban_filter_main.clear()
	ban_filter_sub.clear()
	SoundManager.play_sound("click")
	_build_ban_filter_menu()
	_build_ban_sections()
	_refresh_host_controls()

func _card_matches_ban_filter(card: CardData) -> bool:
	if card == null:
		return false
	if not ban_filter_main.is_empty() and not ban_filter_main.has(card.pool):
		return false
	if not ban_filter_sub.is_empty():
		for tag in ban_filter_sub:
			if card.sub_tags.has(tag):
				return true
		return false
	return true

func _update_ban_filter_label(shown: int) -> void:
	if ban_filter_label == null:
		return
	var parts: Array[String] = []
	parts.append_array(ban_filter_main)
	parts.append_array(ban_filter_sub)
	if parts.is_empty():
		ban_filter_label.text = "Kein Filter · %d Karten" % shown
		ban_filter_btn.text = "Filter ▾"
	else:
		ban_filter_label.text = "%s · %d von %d Karten" % [", ".join(parts), shown, CardDatabase.all_cards.size()]
		ban_filter_btn.text = "Filter (%d) ▾" % parts.size()

func _add_ban_section(rarity: String, cards: Array) -> void:
	cards.sort_custom(func(a, b): return a.title < b.title)
	var header := Label.new()
	header.text = "%s  ·  %d Karten" % [rarity, cards.size()]
	header.add_theme_color_override("font_color", CardDatabase.get_rarity_color(rarity))
	header.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	header.custom_minimum_size = Vector2(0, 26)
	ban_sections.add_child(header)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	ban_sections.add_child(grid)

	for card in cards:
		grid.add_child(_create_ban_card(card))

func _create_ban_card(card: CardData) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(0, 66)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Wie im Draft: äußerer Rahmen in Seltenheitsfarbe, innen die Effektfarbe.
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.14, 0.96)
	style.set_corner_radius_all(8)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = CardDatabase.get_rarity_color(card.rarity)
	panel.add_theme_stylebox_override("panel", style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 5)
	margin.add_theme_constant_override("margin_bottom", 5)
	panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	margin.add_child(row)

	var card_icon := CardIcon.new()
	card_icon.setup(card, 42.0, false)
	row.add_child(card_icon)
	ban_icons[card.id] = card_icon

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 0)
	row.add_child(text_box)

	var title := Label.new()
	title.text = card.title
	title.add_theme_color_override("font_color", card.color)
	title.add_theme_font_size_override("font_size", UiTheme.FS_S)
	title.clip_text = true
	text_box.add_child(title)

	var meta := Label.new()
	meta.text = _ban_meta_text(card)
	meta.add_theme_color_override("font_color", CardDatabase.get_rarity_color(card.rarity))
	meta.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
	text_box.add_child(meta)
	ban_meta_labels[card.id] = meta

	if not card.sub_tags.is_empty():
		var tags := Label.new()
		tags.text = " · ".join(card.sub_tags)
		tags.add_theme_color_override("font_color", Color(0.55, 0.78, 0.95, 1.0))
		tags.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
		tags.clip_text = true
		text_box.add_child(tags)

	var evolution_banner := CardMechanics.make_evolution_banner(card, 9)
	if evolution_banner != null:
		text_box.add_child(evolution_banner)

	var unlock_label := CardMechanics.make_unlock_label(card, 9, false)
	if unlock_label != null:
		text_box.add_child(unlock_label)

	var description := Label.new()
	description.text = CardMechanics.format_description(card.description)
	description.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	description.add_theme_font_size_override("font_size", UiTheme.FS_XXS)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_box.add_child(description)

	var cb := CheckButton.new()
	cb.button_pressed = Global.is_card_locked(card)
	cb.set_meta("card_id", card.id)
	cb.toggled.connect(_on_ban_toggled.bind(card.id, cb))
	row.add_child(cb)
	ban_checks[card.id] = cb
	ban_panels[card.id] = panel
	CardMechanics.apply_tooltip(panel, card, true)
	return panel

func _on_card_pool_toggled(pressed: bool, pool: String, checkbox: CheckButton) -> void:
	if not Global.is_local_host():
		_refresh_pool_states()
		return
	if not pressed and Global.enabled_card_pools.size() <= 1:
		checkbox.set_pressed_no_signal(true)
		SoundManager.play_sound("bounce", 0.2, 0.0)
		status_label.text = "Mindestens ein Kartenpool muss aktiv bleiben."
		return

	var previous := Global.enabled_card_pools.duplicate()
	Global.set_card_pool_enabled(pool, pressed)
	if not pressed:
		var needed := maxi(1, Global.cards_per_draft)
		var available := Global.get_available_card_count_for_match()
		if available < needed:
			Global.set_enabled_card_pools(previous)
			checkbox.set_pressed_no_signal(true)
			SoundManager.play_sound("bounce", 0.2, 0.0)
			status_label.text = "Pool bleibt aktiv: Sonst blieben nur %d von %d benötigten Karten übrig." % [available, needed]
			return

	SoundManager.play_sound("click")
	_update_pool_summary()
	_update_status()

func _on_all_card_pools_pressed() -> void:
	if not Global.is_local_host():
		return
	SoundManager.play_sound("click")
	Global.set_all_card_pools(true)
	_update_pool_summary()
	_update_status()

func _on_card_pools_changed() -> void:
	_refresh_pool_states()
	_refresh_ban_states()
	_update_pool_summary()
	_update_status()

func _refresh_pool_states() -> void:
	for pool in pool_checks.keys():
		var cb := pool_checks[pool] as CheckButton
		if cb != null:
			cb.set_pressed_no_signal(Global.is_card_pool_enabled(pool))

func _update_pool_summary() -> void:
	if pool_count_label == null:
		return
	var total := 0
	var base_cards := 0
	for card in CardDatabase.all_cards:
		if not CardDatabase.is_card_pool_enabled(card):
			continue
		total += 1
		if card.parent_card_id.is_empty():
			base_cards += 1
	var active := "Alle" if Global.enabled_card_pools.size() == Global.CARD_POOLS.size() else ", ".join(Global.enabled_card_pools)
	var unlocked_text := ""
	if not Global.pool_unlocked_card_ids.is_empty():
		unlocked_text = "  ·  %d einzeln freigegeben" % Global.pool_unlocked_card_ids.size()
	pool_count_label.text = "Aktiv: %s  ·  %d Karten (%d Grundkarten)%s" % [active, total, base_cards, unlocked_text]
	_update_pool_charts()

func _update_pool_charts() -> void:
	if pool_charts_box == null or not is_instance_valid(pool_charts_box):
		return
	_clear_children(pool_charts_box)
	var cards: Array = []
	for card in CardDatabase.all_cards:
		if Global.is_card_locked(card):
			continue
		cards.append(card)
	pool_charts_box.add_child(RadarChartScript.build_card_charts(cards, 4, Vector2(230, 200)))

func _on_player_count_changed(value: float) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	var new_count := int(value)
	var required := Global.get_mode_required_players()
	if Global.is_team_mode() and required > 0 and new_count != required:
		_sync_from_global()
		status_label.text = "%s benötigt genau %d Spieler. Andere Spielerzahl zuerst im Modus auf FFA stellen." % [
			Global.get_match_mode_name(), required,
		]
		return
	if Global.network_mode:
		# Clients jenseits der neuen Spielerzahl freigeben.
		for i in range(new_count + 1, Global.MAX_PLAYERS + 1):
			if NetworkManager.has_client_slot(i):
				NetworkManager.kick_slot(i)
	Global.set_player_count(new_count)
	_sync_from_global()

func _on_scoring_changed(_value: float) -> void:
	if not Global.is_local_host():
		return
	Global.set_scoring_config(int(score_spin.value), int(survival_spin.value), int(kill_spin.value))
	_update_status()

func _on_base_hp_percent_changed(value: float) -> void:
	if not Global.is_local_host():
		return
	Global.set_base_hp_percent(int(value))
	_refresh_hero_stats_text()
	_update_status()

func _on_base_damage_changed(value: float) -> void:
	if not Global.is_local_host():
		return
	Global.set_base_damage(value)
	_refresh_hero_stats_text()
	_update_status()

func _on_rarity_percent_changed(value: float, rarity: String) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_rarity_percent(rarity, value)
	_update_rarity_sum()
	_update_status()

func _on_offer_changed(value: float) -> void:
	if not Global.is_local_host():
		return
	var offered := int(value)
	picks_spin.max_value = offered
	if int(picks_spin.value) > offered:
		picks_spin.set_value_no_signal(offered)
	Global.set_draft_config(int(picks_spin.value), offered)
	_update_status()

func _on_picks_changed(value: float) -> void:
	if not Global.is_local_host():
		return
	Global.set_draft_config(int(value), int(offer_spin.value))
	_update_status()

func _on_pre_draft_picks_changed(value: float) -> void:
	if not Global.is_local_host():
		pre_draft_spin.set_value_no_signal(Global.pre_draft_picks)
		return
	Global.set_pre_draft_picks(int(value))
	_refresh_host_controls()
	_update_status()

func _on_pre_draft_random_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_pre_draft_random(pressed)
	SoundManager.play_sound("click")
	_update_status()

func _on_melee_enabled_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_melee_enabled(pressed)
	SoundManager.play_sound("click")
	_refresh_host_controls()
	_update_status()

func _on_blind_pick_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_blind_pick_enabled(pressed)
	SoundManager.play_sound("click")
	_update_status()

func _on_random_pick_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_random_pick_enabled(pressed)
	SoundManager.play_sound("click")
	_update_status()

func _on_draft_catchup_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_draft_catchup_enabled(pressed)
	SoundManager.play_sound("click")
	_update_status()

func _on_element_reactions_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_element_reactions_enabled(pressed)
	SoundManager.play_sound("click")
	_update_status()

func _on_gamble_toggled(pressed: bool) -> void:
	if not Global.is_local_host():
		_sync_from_global()
		return
	Global.set_gamble_enabled(pressed)
	SoundManager.play_sound("click")
	_update_status()

# --- Karten sperren ---

# Schalter an = Karte gesperrt. Gesperrt ist eine Karte, wenn der Host sie
# gebannt hat oder ihr Pool aus ist; Letzteres hebt eine Einzelfreigabe auf.
func _on_ban_toggled(pressed: bool, card_id: String, checkbox: CheckButton) -> void:
	if not Global.is_local_host():
		_refresh_ban_states()
		return
	var card := CardDatabase.get_card(card_id)
	if card == null:
		return
	if pressed:
		# Es müssen immer genug Karten für das komplette Angebot verfügbar bleiben.
		var available_after := Global.get_available_card_count_for_match(card_id)
		var needed := maxi(1, Global.cards_per_draft)
		if available_after < needed:
			checkbox.set_pressed_no_signal(false)
			SoundManager.play_sound("bounce", 0.2, 0.0)
			status_label.text = "Mindestens %d Karte(n) müssen für das Angebot verfügbar bleiben." % needed
			return
		if Global.pool_unlocked_card_ids.has(card_id):
			Global.set_card_pool_unlocked(card_id, false)
		# Noch über die Grundkarte freigegeben oder Pool aktiv: normal sperren.
		if CardDatabase.is_card_pool_enabled(card):
			Global.set_card_banned(card_id, true)
	else:
		if _is_card_melee_locked(card):
			checkbox.set_pressed_no_signal(true)
			SoundManager.play_sound("bounce", 0.2, 0.0)
			status_label.text = "Nahkampf ist aus — Nahkampf-Karten lassen sich erst nach dem Einschalten freigeben."
			return
		Global.set_card_banned(card_id, false)
		if not CardDatabase.is_card_pool_enabled(card):
			Global.set_card_pool_unlocked(card_id, true)
	SoundManager.play_sound("click")

func _is_card_melee_locked(card: CardData) -> bool:
	return card != null and card.pool == "Nahkampf" and not Global.melee_enabled

func _is_card_pool_locked(card: CardData) -> bool:
	return card != null and not CardDatabase.is_card_pool_enabled(card)

func _ban_meta_text(card: CardData) -> String:
	var text := "%s · %s" % [card.rarity, card.pool]
	if _is_card_melee_locked(card):
		text += " · Nahkampf aus"
	elif _is_card_pool_locked(card):
		text += " · Pool aus"
	elif CardDatabase.is_powerup_card_locked(card):
		text += " · Powerups aus"
	elif not Global.is_card_pool_enabled(card.pool):
		text += " · freigegeben"
	return text

func _on_banned_cards_changed() -> void:
	_refresh_ban_states()
	_update_pool_summary()
	_update_status()

func _refresh_ban_states() -> void:
	for card_id in ban_checks.keys():
		var card := CardDatabase.get_card(card_id)
		var cb := ban_checks[card_id] as CheckButton
		if cb != null:
			cb.set_pressed_no_signal(Global.is_card_locked(card))
			if _is_card_pool_locked(card):
				cb.tooltip_text = "Gesperrt, weil der Pool „%s“ aus ist. Ausschalten gibt die Karte einzeln frei." % card.pool
			else:
				cb.tooltip_text = "An = gesperrt."
		if ban_meta_labels.has(card_id):
			var meta := ban_meta_labels[card_id] as Label
			if meta != null:
				meta.text = _ban_meta_text(card)
		if ban_panels.has(card_id):
			var panel := ban_panels[card_id] as Control
			if panel != null:
				# Durch den Pool gesperrte Karten deutlich abdunkeln.
				panel.modulate = Color(1, 1, 1, 0.5) if _is_card_pool_locked(card) else Color.WHITE

func _on_unban_all() -> void:
	SoundManager.play_sound("click")
	if Global.banned_card_ids.is_empty():
		return
	Global.banned_card_ids.clear()
	Global.banned_cards_changed.emit()

# --- Status / Sync ---

func _sync_from_global() -> void:
	player_count_spin.set_value_no_signal(Global.player_count)
	score_spin.set_value_no_signal(Global.points_to_win)
	survival_spin.set_value_no_signal(Global.survival_points)
	kill_spin.set_value_no_signal(Global.kill_points)
	base_hp_spin.set_value_no_signal(Global.base_hp_percent)
	base_damage_spin.set_value_no_signal(Global.base_damage)
	offer_spin.set_value_no_signal(Global.cards_per_draft)
	picks_spin.max_value = Global.cards_per_draft
	picks_spin.set_value_no_signal(Global.draft_picks)
	if blind_pick_check != null:
		blind_pick_check.set_pressed_no_signal(Global.blind_pick_enabled and Global.network_mode)
	if random_pick_check != null:
		random_pick_check.set_pressed_no_signal(Global.random_pick_enabled)
	if gamble_check != null:
		gamble_check.set_pressed_no_signal(Global.gamble_enabled)
	if element_reactions_check != null:
		element_reactions_check.set_pressed_no_signal(Global.element_reactions_enabled)
	if draft_catchup_check != null:
		draft_catchup_check.set_pressed_no_signal(Global.draft_catchup_enabled)
	if pre_draft_spin != null:
		pre_draft_spin.set_value_no_signal(Global.pre_draft_picks)
	if pre_draft_random_check != null:
		pre_draft_random_check.set_pressed_no_signal(Global.pre_draft_random)
	_refresh_challenge_controls()
	if melee_enabled_check != null:
		melee_enabled_check.set_pressed_no_signal(Global.melee_enabled)
	for rarity in rarity_spins.keys():
		rarity_spins[rarity].set_value_no_signal(Global.get_rarity_percent(rarity))
	_update_rarity_sum()
	_refresh_pool_states()
	_update_pool_summary()
	_refresh_map_controls()
	_refresh_mode_controls()
	_refresh_slot_visibility()
	_refresh_hero_highlights()
	_refresh_ban_states()
	_refresh_ready_checks()
	_refresh_kind_options()
	_refresh_host_controls()
	_refresh_hero_controls()
	_refresh_hero_stats_text()
	_refresh_character_tab()
	_refresh_network_status()
	_refresh_bot_test_controls()
	_update_titles()
	_update_status()

func _update_rarity_sum() -> void:
	if rarity_sum_label == null:
		return
	var total := Global.get_rarity_percent_total()
	if total <= 0.0:
		rarity_sum_label.text = "Summe: 0 % — alle Seltenheiten werden gleich behandelt."
	elif absf(total - 100.0) < 0.01:
		rarity_sum_label.text = "Summe: 100 %"
	else:
		rarity_sum_label.text = "Summe: %s %% — wird automatisch auf 100 %% normalisiert." % String.num(total, 1).replace(".", ",")

func _refresh_network_status() -> void:
	if not Global.network_mode:
		net_label.visible = false
		_refresh_online_code_row()
		footer_hint.text = "Lokal: Spieler 1 stellt die Lobby ein. Slots 2-6 sind Bots (Slot 2 optional lokaler Mensch)."
		return

	net_label.visible = true
	var role := "HOST" if Global.is_local_host() else ("ZUSCHAUER" if Global.is_spectator else "CLIENT")
	var info := NetworkManager.network_info
	if info.is_empty():
		info = Global.network_info
	var status := "ONLINE (%s, Slot %d): %s" % [role, Global.local_player_index, info]
	if Global.is_spectator:
		status = "ONLINE (ZUSCHAUER): %s" % info
	if Global.is_local_host() and NetworkManager.get_spectator_count() > 0:
		status += "  ·  Zuschauer: %d" % NetworkManager.get_spectator_count()
	var ping_text := NetworkManager.get_ping_text()
	if not ping_text.is_empty():
		status += "  ·  " + ping_text
	var build_mismatch := not Global.is_local_host() and not NetworkManager.host_build_id.is_empty() \
		and NetworkManager.host_build_id != BuildInfo.get_build_id()
	if build_mismatch:
		status += "  ·  ACHTUNG: andere Version als der Host (Host %s, du %s)" % [NetworkManager.host_build_id, BuildInfo.get_build_id()]
	net_label.text = status
	net_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35) if build_mismatch else Color(0.45, 0.75, 1, 1))
	_refresh_online_code_row()
	if Global.is_spectator:
		footer_hint.text = "Zuschauer: Du siehst die Lobby und das Match, steuerst aber keinen Spieler-Slot."
	else:
		footer_hint.text = "Online: Der Host konfiguriert jeden Slot als Bot oder Mensch. Jeder Mensch wählt seinen Helden und bestätigt Bereit."

func _map_summary_text() -> String:
	var text := Global.get_map_name(Global.selected_map_id)
	if Global.selected_map_id == Global.MAP_RANDOM and not Global.is_horde_mode() and Global.get_enabled_map_ids().size() < Global.get_lobby_maps().size():
		text += " (%d/%d)" % [Global.get_enabled_map_ids().size(), Global.get_lobby_maps().size()]
	return text

func _update_status() -> void:
	var total_cards := CardDatabase.all_cards.size()
	var available_total := Global.get_available_card_count()
	var available := Global.get_available_card_count_for_match()
	var pool_locked := 0
	for card in CardDatabase.all_cards:
		if not Global.is_card_banned(card.id) and not CardDatabase.is_card_pool_enabled(card):
			pool_locked += 1
	var pool_locked_text := ""
	if pool_locked > 0:
		pool_locked_text = " (+%d durch Pools)" % pool_locked
	ban_count.text = "%d von %d gesperrt%s · %d Grundkarten · min. %d je Held" % [
		Global.banned_card_ids.size(), total_cards, pool_locked_text, available_total, available,
	]
	var active_modifiers: Array[String] = []
	if Global.blind_pick_enabled and Global.network_mode:
		active_modifiers.append("Blind")
	if Global.random_pick_enabled:
		active_modifiers.append("Random")
	if Global.gamble_enabled:
		active_modifiers.append("Gamble")
	var modifier_summary := ""
	if not active_modifiers.is_empty():
		modifier_summary = "  ·  Modifier: %s" % ", ".join(active_modifiers)
	if Global.pre_draft_picks > 0:
		modifier_summary += "  ·  Pre-Draft %d%s" % [Global.pre_draft_picks, " (zufällig)" if Global.pre_draft_random else ""]
	if Global.challenge_frequency > 0:
		modifier_summary += "  ·  Challenges %s" % ChallengeDefs.FREQUENCY_NAMES[Global.challenge_frequency].to_lower()
	modifier_summary += "  ·  Level-Mod %d %% (%d/%d)" % [
		Global.level_modifier_rate_percent,
		Global.get_enabled_level_modifier_count(),
		LevelModifierDefsClass.MODIFIERS.size(),
	]
	draft_summary.text = "Modus %s  ·  Spieler %d  ·  Draft %d/%d  ·  Ziel %d P (Überleben +%d, Kill +%d)  ·  HP %d %%  ·  DMG %d  ·  Map %s  ·  Pool min. %d/Held%s" % [
		Global.get_match_mode_name(), Global.player_count, Global.draft_picks, Global.cards_per_draft,
		Global.points_to_win, Global.survival_points, Global.kill_points,
		Global.base_hp_percent, int(Global.base_damage),
		_map_summary_text(), available, modifier_summary,
	]

	var enough_cards := available >= Global.cards_per_draft
	var has_levels := Global.has_enabled_maps()
	var is_host := Global.is_local_host()
	var all_ready := Global.all_players_ready()
	var missing: Array[int] = []
	if Global.network_mode:
		missing = NetworkManager.missing_human_slots()
	start_btn.disabled = not (enough_cards and has_levels and is_host and all_ready and missing.is_empty())

	if Global.is_spectator:
		status_label.text = "Zuschauer — du siehst das Match, steuerst aber keinen Spieler-Slot."
	elif not has_levels:
		status_label.text = "Kein Level aktiv — im Reiter „Levels“ mindestens eins einschalten."
	elif not enough_cards:
		status_label.text = "Zu wenige Karten — Pools/Sperren prüfen: mindestens %d müssen für alle Helden verfügbar sein." % Global.cards_per_draft
	elif not is_host:
		if Global.network_mode and not Global.is_player_ready(Global.local_player_index):
			status_label.text = "Wähle deinen Helden und setze dich bereit."
		else:
			status_label.text = "Bereit — warte auf den Host, er startet das Match."
	elif not missing.is_empty():
		var names: Array[String] = []
		for slot in missing:
			names.append("Slot %d" % slot)
		status_label.text = "Warte auf Mitspieler für %s ..." % ", ".join(names)
	elif not all_ready:
		var waiting: Array[String] = []
		for i in Global.get_active_player_indices():
			if not Global.is_player_ready(i):
				waiting.append("Slot %d" % i)
		status_label.text = "Warte auf: %s" % ", ".join(waiting)
	else:
		var prefix := "Online-Match" if Global.network_mode else "Match"
		status_label.text = "%s: Alle bereit — der Host kann starten." % prefix

# --- Bestätigen / Verlassen ---

func _on_start_pressed() -> void:
	if not Global.is_local_host():
		status_label.text = "Nur der Host kann das Match starten."
		SoundManager.play_sound("bounce", 0.2, 0.0)
		return
	if Global.network_mode:
		var missing := NetworkManager.missing_human_slots()
		if not missing.is_empty():
			status_label.text = "Es fehlen noch Mitspieler: %s" % str(missing)
			SoundManager.play_sound("bounce", 0.2, 0.0)
			return
	if not Global.has_enabled_maps():
		status_label.text = "Kein Level aktiv — im Reiter „Levels“ mindestens eins einschalten."
		SoundManager.play_sound("bounce", 0.2, 0.0)
		return
	if not Global.all_players_ready():
		status_label.text = "Alle Spieler müssen bereit sein."
		SoundManager.play_sound("bounce", 0.2, 0.0)
		return
	if Global.get_available_card_count_for_match() < Global.cards_per_draft:
		status_label.text = "Zu viele Karten gesperrt — mindestens %d müssen für alle Helden verfügbar sein." % Global.cards_per_draft
		SoundManager.play_sound("bounce", 0.2, 0.0)
		return

	Global.randomize_bot_melee_weapons()
	# Die neuen Bot-Waffen müssen vor dem Matchstart bei den Clients sein.
	if Global.network_mode:
		NetworkManager.sync_lobby()
	SoundManager.play_sound("confirm")
	visible = false
	get_tree().paused = false
	lobby_confirmed.emit()

func _on_back_pressed() -> void:
	SoundManager.play_sound("click")
	visible = false
	get_tree().paused = false
	lobby_cancelled.emit()

# --- Helpers ---

func _clear_children(container: Node) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

# --- Bot-Test (nur lokal) ---

func _build_bot_test_section(body: VBoxContainer) -> void:
	bot_test_section = VBoxContainer.new()
	bot_test_section.add_theme_constant_override("separation", 6)
	body.add_child(bot_test_section)
	_add_section_title(bot_test_section, "BOT-TEST (BALANCE)", Color(0.55, 1.0, 0.6, 1.0))

	bot_test_check = CheckButton.new()
	bot_test_check.text = "Nur Bots spielen lassen (auch Spieler 1)"
	bot_test_check.tooltip_text = "Alle aktiven Slots werden von Bots gesteuert. Nach jedem Match startet automatisch das nächste, bis du über ESC ins Hauptmenü gehst.\nDie Runden landen markiert im Runden-Protokoll (STATISTIK → „Nur Bot-Test“) und ändern die Karten-Seltenheiten nicht.\nWird nicht im Loadout gespeichert."
	bot_test_check.add_theme_font_size_override("font_size", UiTheme.FS_M)
	bot_test_check.toggled.connect(func(pressed: bool):
		SoundManager.play_sound("click")
		Global.set_bot_test_mode(pressed)
	)
	bot_test_section.add_child(bot_test_check)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	bot_test_section.add_child(row)

	bot_test_random_check = CheckButton.new()
	bot_test_random_check.text = "Klassen und Nahkampfwaffen pro Match zufällig"
	bot_test_random_check.tooltip_text = "An: Jedes Match bekommt jeder Slot zufällig Held und Waffe, gleichmäßig verteilt (alle kommen gleich oft dran, kein Held doppelt im selben Match).\nAus: Die Helden aus dem Reiter Spieler bleiben, Waffen sind wie bei Bots üblich zufällig."
	bot_test_random_check.add_theme_font_size_override("font_size", UiTheme.FS_M)
	bot_test_random_check.toggled.connect(func(pressed: bool):
		SoundManager.play_sound("click")
		Global.set_bot_test_random_loadouts(pressed)
	)
	row.add_child(bot_test_random_check)

	var speed_label := Label.new()
	speed_label.text = "Tempo:"
	speed_label.add_theme_font_size_override("font_size", UiTheme.FS_M)
	speed_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(speed_label)
	bot_test_speed_option = OptionButton.new()
	for speed in Global.BOT_TEST_SPEEDS:
		bot_test_speed_option.add_item("%dx" % int(speed))
	bot_test_speed_option.tooltip_text = "Spielgeschwindigkeit im Bot-Test. Die Physik rechnet weiter in 1/60-s-Schritten, nur mehr davon pro Sekunde. Ruckelt es, eine Stufe runter."
	bot_test_speed_option.item_selected.connect(func(index: int):
		SoundManager.play_sound("click")
		Global.set_bot_test_speed(Global.BOT_TEST_SPEEDS[index])
	)
	row.add_child(bot_test_speed_option)

	bot_test_info_label = Label.new()
	bot_test_info_label.add_theme_font_size_override("font_size", UiTheme.FS_S)
	bot_test_info_label.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
	bot_test_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bot_test_section.add_child(bot_test_info_label)
	bot_test_section.add_child(HSeparator.new())
	_refresh_bot_test_controls()

func _refresh_bot_test_controls() -> void:
	if bot_test_section == null:
		return
	# Online gibt es keinen Bot-Test: Menschen sollen mitspielen können.
	bot_test_section.visible = not Global.network_mode
	bot_test_check.set_pressed_no_signal(Global.bot_test_mode)
	bot_test_random_check.set_pressed_no_signal(Global.bot_test_random_loadouts)
	bot_test_random_check.disabled = not Global.bot_test_mode
	var speed_index := Global.BOT_TEST_SPEEDS.find(Global.bot_test_speed)
	bot_test_speed_option.select(maxi(0, speed_index))
	bot_test_speed_option.disabled = not Global.bot_test_mode
	if Global.bot_test_mode:
		var played := ""
		if Global.bot_test_matches_played > 0:
			played = " Bisher %d Bot-Test-Matches." % Global.bot_test_matches_played
		bot_test_info_label.text = "Aktiv: Alle %d Slots spielen als Bot. Abbrechen mit ESC → Hauptmenü. Auswertung: Optionen → STATISTIK → „Nur Bot-Test“.%s" % [Global.get_active_player_indices().size(), played]
	else:
		bot_test_info_label.text = "Aus. Für 1-gegen-1-Balance Spieleranzahl 2 wählen, für Gedränge mehr."

func _add_section_title(parent: VBoxContainer, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", UiTheme.FS_BODY)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)

# --- Epic-Online-Code (nur Host) ---

var online_code_row: HBoxContainer = null
var online_code_label: Label = null
var online_code_copy_btn: Button = null

func _current_online_code() -> String:
	if not Global.network_mode or not Global.is_local_host() or not NetworkManager.online_mode:
		return ""
	var epic := NetworkManager.get_node_or_null("EpicOnline")
	if epic == null:
		return ""
	return str(epic.online_code)

# Große Code-Anzeige mit Kopieren-Button direkt unter der Statuszeile.
func _refresh_online_code_row() -> void:
	var code := _current_online_code()
	if code.is_empty():
		if online_code_row != null:
			online_code_row.visible = false
		return
	if online_code_row == null:
		online_code_row = HBoxContainer.new()
		online_code_row.add_theme_constant_override("separation", 12)
		var caption := Label.new()
		caption.text = "Online-Code:"
		caption.add_theme_font_size_override("font_size", UiTheme.FS_XL)
		caption.add_theme_color_override("font_color", UiTheme.TEXT_SOFT)
		online_code_label = Label.new()
		online_code_label.add_theme_font_size_override("font_size", UiTheme.FS_H2)
		online_code_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55, 1))
		online_code_copy_btn = Button.new()
		online_code_copy_btn.text = "Kopieren"
		online_code_copy_btn.pressed.connect(func():
			DisplayServer.clipboard_set(online_code_label.text)
			online_code_copy_btn.text = "Kopiert!"
			get_tree().create_timer(1.5).timeout.connect(func(): online_code_copy_btn.text = "Kopieren")
		)
		var hint := Label.new()
		hint.text = "an Mitspieler schicken, sie geben ihn bei \"Mit Code beitreten\" ein"
		hint.add_theme_font_size_override("font_size", UiTheme.FS_S)
		hint.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
		for node in [caption, online_code_label, online_code_copy_btn, hint]:
			node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			online_code_row.add_child(node)
		var parent := net_label.get_parent()
		parent.add_child(online_code_row)
		parent.move_child(online_code_row, net_label.get_index() + 1)
	online_code_label.text = code
	online_code_row.visible = true
