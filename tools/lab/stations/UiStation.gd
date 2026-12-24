## UI - one window or screen of the formation battle, standing still.
##
## The selection screen, the spell window and the Options window stand over a flat
## backdrop, built from the battle's own scripts. The `battle_*` states put up the battle
## itself and get there with key presses, as a player would.
##
## Nothing is drawn or laid out here: the windows do that.

extends "res://tools/lab/LabStation.gd"

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Select = preload("res://battle/formation/FormationTeamSelect.gd")
const SpellWindow = preload("res://battle/formation/FormationSpellWindow.gd")
const Options = preload("res://battle/formation/FormationOptionsWindow.gd")
const Canvas = preload("res://battle/formation/FormationCanvas.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Menu = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")

const SELECT_EMPTY := "select_empty"
const SELECT_FULL := "select_full"
const SELECT_REFUSED := "select_refused"
const SELECT_CARD := "select_card"
const SPELL_WINDOW := "spell_window"
const SPELL_LONG := "spell_long"
const OPTIONS := "options"
const BATTLE_MENU := "battle_menu"
const BATTLE_AIM := "battle_aim"
const BATTLE_FULL := "battle_full"
const STATES := [SELECT_EMPTY, SELECT_FULL, SELECT_REFUSED, SELECT_CARD, SPELL_WINDOW, SPELL_LONG, OPTIONS,
	BATTLE_MENU, BATTLE_AIM, BATTLE_FULL]
const HP := ["full", "half", "one"]

const BACKDROP := Color8(52, 74, 58)
## Seconds for a window's fade and the selection screen's.
const FADE_WAIT := 0.25
## Seconds the long texts are given to scroll.
const SCROLL_PLAY := 3.0
## Room between the two windows of `spell_long`, in canvas pixels: the upper one stands
## clear of the lower one's tabs.
const WINDOW_GAP := 22
## As `capture_formation_battle.gd` hurries the turns that are only passed through.
const FAST := 8.0
## Seconds between two looks at a battle that is being waited on.
const LOOK := 0.05
const SETTLE := 6.0
const AFTER_SETTLE := 0.3
const AIM_WAIT := 1.2
## The full board: catalog spells turned into summons, and who fights.
const TABLE := {
	"Corrupting Splatter": {"SUMMON": {"MONSTER": "Humility", "BEHAVIOUR": "turret"}},
	"Ice Statue": {"SUMMON": {"MONSTER": "Megidos", "BEHAVIOUR": "monster"}},
}
const FULL_TEAM := [7, 5, 0, 2]
const FULL_UNITS := 12
const FULL_ROUNDS := 4

var _pool := Pool.new()
## `FormationPool.info` by slot, as far as it was asked for.
var _infos := {}
var _screen
var _battle
var _timer: Timer


func _init() -> void:
	_pool.load_file()


func id() -> String:
	return "ui"


func title() -> String:
	return "UI"


# --- Fields ------------------------------------------------------------------

func fields() -> Array[Dictionary]:
	var out: Array[Dictionary] = [
		{"key": "state", "label": "Show", "kind": "choice", "options": STATES, "default": SELECT_EMPTY}]
	if _pool.size() == 0:
		return out
	var monsters := range(_pool.size()).map(func(slot: int) -> Dictionary:
		return {"value": slot, "label": str(_info(slot)["monster"])})
	out.append({"key": "slot", "label": "Monster", "kind": "choice", "options": monsters, "default": 0})
	if not setup.has("slot"):
		return out
	# Its own spells first, so the default is one that the selection screen lists too.
	var names: Array = _spell_names(setup["slot"])
	names.append_array(Rules.BASIC_ACTIONS.map(func(basic: Dictionary) -> String: return basic["name"]))
	out.append({"key": "spell", "label": "Spell", "kind": "choice", "options": names, "default": names[0]})
	out.append({"key": "hp", "label": "HP in a battle", "kind": "choice", "options": HP, "default": HP[0]})
	return out


func _info(slot: int) -> Dictionary:
	if not _infos.has(slot):
		_infos[slot] = _pool.info(slot)
	return _infos[slot]


## The monster's spells in the order the selection screen lists them.
func _spell_names(slot: int) -> Array:
	var out: Array = []
	for spell_set: Dictionary in _info(slot)["sets"]:
		for spell: Dictionary in spell_set["spells"]:
			out.append(str(spell["name"]))
	return out


# --- Showing -----------------------------------------------------------------

func open(_setup: Dictionary) -> void:
	if _pool.size() == 0:
		problem = "data/formation_pool.json has a mistake"
		return
	match setup["state"]:
		SELECT_EMPTY, SELECT_FULL, SELECT_REFUSED, SELECT_CARD:
			await _open_select()
		SPELL_WINDOW:
			var canvas := _add_canvas()
			_add_spell_window(canvas, setup["slot"], setup["spell"])
			await _wait(FADE_WAIT)
		SPELL_LONG:
			await _open_long()
		OPTIONS:
			_add_options(_add_canvas())
			await _wait(FADE_WAIT)
		_:
			await _open_battle()


func play() -> void:
	if problem != "":
		return
	match setup["state"]:
		SELECT_REFUSED:
			var accept := InputEventAction.new()
			accept.action = "ui_accept"
			accept.pressed = true
			_screen.handle_input(accept, 1)
		SPELL_LONG:
			await _wait(SCROLL_PLAY)


## Waits in battle time on a timer of the station's own, which goes with the station: a
## station closed in the middle of a wait is simply never woken.
func _wait(seconds: float) -> void:
	if _timer == null:
		_timer = Timer.new()
		_timer.one_shot = true
		add_child(_timer)
	_timer.start(seconds)
	await _timer.timeout


func _view() -> Vector2i:
	return Vector2i(get_viewport().get_visible_rect().size)


## The pixel canvas over the flat backdrop, filled by the caller.
func _add_canvas(canvas: Control = Control.new()) -> Control:
	var back := ColorRect.new()
	back.color = BACKDROP
	back.size = _view()
	add_child(back)
	add_child(Canvas.build(canvas, _view()))
	return canvas


# --- The selection screen ----------------------------------------------------

func _open_select() -> void:
	_screen = Select.new()
	_add_canvas(_screen)
	var monsters: Array = []
	for slot in _pool.size():
		monsters.append(_info(slot))
	var state: String = setup["state"]
	var chosen: Array = []
	if state == SELECT_CARD:
		chosen = [setup["slot"]]
	elif state != SELECT_EMPTY:
		chosen = Array(_pool.default_team)
	var other := -1
	if state == SELECT_REFUSED:
		for slot in _pool.size():
			if chosen.size() < _pool.team_size and not chosen.has(slot):
				chosen.append(slot)
			elif other == -1 and not chosen.has(slot):
				other = slot
		if other == -1:
			problem = "Everybody is in the team, so there is no fifth to pick"
			return
	_screen.open(monsters, _pool.team_size, chosen)
	if state == SELECT_CARD:
		var index := _spell_names(setup["slot"]).find(setup["spell"])
		if index == -1:
			problem = "The selection screen does not list %s" % setup["spell"]
			return
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		click.position = Vector2((_screen.spell_rect(index) as Rect2i).get_center())
		_screen.handle_input(click, 1)
	elif state == SELECT_REFUSED:
		var point := InputEventMouseMotion.new()
		point.position = Vector2((_screen.cell_rect(other) as Rect2i).get_center())
		_screen.handle_input(point, 1)
	await _wait(FADE_WAIT)


# --- Windows on their own ----------------------------------------------------

## The main menu as the battle sets it up, only to tell the other windows its width.
func _menu_width() -> int:
	var menu := Menu.new()
	_set_up(menu)
	menu.columns = 2
	menu.labels.assign(Battle.MENU)
	var width: int = menu.window_rect().size.x
	menu.free()
	return width


func _set_up(window: Control) -> void:
	window.pitch = Battle.MENU_PITCH
	window.cell_width = Battle.MENU_CELL_WIDTH
	window.column_gap = Battle.MENU_COLUMN_GAP
	window.pad = Battle.MENU_PAD


## The battle's window on `spell_name` of the monster in `slot`, as it opens at the start
## of a battle.
func _add_spell_window(canvas: Control, slot: int, spell_name: String) -> Control:
	var rules := Rules.new()
	rules.setup(_pool.roster([slot]) + Battle.ENEMIES, 1)
	var sets: Array = [rules.basic_set(0)] + rules.spell_sets(0)
	var window := SpellWindow.new()
	_set_up(window)
	window.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(window)
	window.min_width = _menu_width()
	window.title = Battle.MENU[Battle.MENU_ACTION]
	for set_index in sets.size():
		var spells: Array = sets[set_index]["spells"]
		for row in spells.size():
			if spells[row]["name"] == spell_name:
				window.open_sets(sets, set_index, row)
				return window
	problem = "%s has no %s" % [_info(slot)["monster"], spell_name]
	return window


## Two windows, one over the other: the pool's spell with the longest name, and under it
## the one with the longest description, both measured in the font they are written in.
func _open_long() -> void:
	var longest := {"name": ["", 0, -1], "desc": ["", 0, -1]}
	for slot in _pool.size():
		for spell_set: Dictionary in _info(slot)["sets"]:
			for spell: Dictionary in spell_set["spells"]:
				for key: String in longest:
					var width := Marquee.width(str(spell.get(key, "")), Fonts.name_font(), Fonts.NAME_FONT_SIZE)
					if width > longest[key][2]:
						longest[key] = [str(spell["name"]), slot, width]
	var canvas := _add_canvas()
	var upper := _add_spell_window(canvas, longest["name"][1], longest["name"][0])
	var lower := _add_spell_window(canvas, longest["desc"][1], longest["desc"][0])
	upper.position.y -= lower.covered_rect().size.y + WINDOW_GAP
	await _wait(FADE_WAIT)


func _add_options(canvas: Control) -> void:
	var window := Options.new()
	_set_up(window)
	window.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(window)
	window.min_width = _menu_width()
	window.title = Battle.MENU[Battle.MENU_OPTIONS]
	var chosen: Array[int] = [0, 0]
	window.open_rows(Battle.OPTION_ROWS, chosen, 0)


# --- In a battle -------------------------------------------------------------

func _open_battle() -> void:
	var state: String = setup["state"]
	var slots: Array = FULL_TEAM
	if state != BATTLE_FULL:
		# The chosen one first, the default team's others beside it.
		slots = [setup["slot"]]
		for slot in _pool.default_team:
			if slot != setup["slot"] and slots.size() < _pool.team_size:
				slots.append(slot)
	var roster := _pool.roster(slots)
	if roster.is_empty():
		problem = "data/formation_pool.json cannot field this team"
		return
	_battle = add_battle()
	if state == BATTLE_FULL:
		_battle.spell_table = TABLE
	_battle.start_battle(roster + Battle.ENEMIES)
	# The camera stays where it is.
	_key(KEY_O)
	var speed := Engine.time_scale
	Engine.time_scale = FAST
	if state == BATTLE_FULL:
		await _fill_board()
	else:
		await _my_turn(0)
		_set_hp({})
	if problem == "":
		await _wait(SETTLE)
		# A board counts to its new HP at a pace set by its maximum, and from the
		# inflated HP of a filled board that takes longer than the settling.
		while _battle.rules.fighters.any(func(entry: Dictionary) -> bool:
				return _battle._boards.shown_hp(int(entry["id"])) != int(entry["hp"])):
			await _wait(LOOK)
	Engine.time_scale = speed
	await _wait(AFTER_SETTLE)
	if problem == "" and state == BATTLE_AIM:
		await _aim(setup["spell"])


## Both sides with four fighters and two summons, then the next turn of the second.
func _fill_board() -> void:
	# Nobody falls while the board fills.
	var real := {}
	for entry: Dictionary in _battle.rules.fighters:
		real[entry["id"]] = entry["max_hp"]
		entry["hp"] = 90000
		entry["max_hp"] = 90000
	await _my_turn()
	while problem == "" and _battle.rules.fighters.size() < FULL_UNITS and _battle.rules.round_number < FULL_ROUNDS:
		_key(KEY_A)
		_key(KEY_A)
		await _my_turn()
	if problem == "":
		await _my_turn(1)
	if problem == "" and _battle.rules.fighters.size() < FULL_UNITS:
		problem = "Only %d units came to the board" % _battle.rules.fighters.size()
	_set_hp(real)


## `real` holds the maximum of those whose maximum was changed.
func _set_hp(real: Dictionary) -> void:
	for entry: Dictionary in _battle.rules.fighters:
		entry["max_hp"] = real.get(entry["id"], entry["max_hp"])
		var most := int(entry["max_hp"])
		entry["hp"] = {"full": most, "half": most / 2, "one": 1}[setup["hp"]]
	_battle._boards.sync(_battle.rules.fighters)


## Waits for a turn of the player's, of fighter `id` unless it is -1, handing the others'
## to the AI.
func _my_turn(id: int = -1) -> void:
	while true:
		while _battle._phase != Battle.PHASE_COMMAND:
			if _battle._phase == Battle.PHASE_OVER:
				problem = "The battle ended before the turn came"
				return
			await _wait(LOOK)
		if id == -1 or _battle.rules.current_id == id:
			return
		_key(KEY_A)
		_key(KEY_A)


## From the menu, opens the window on `spell_name` and aims it.
func _aim(spell_name: String) -> void:
	if _battle.rules.target_kind(spell_name) == Rules.TARGET_SELF:
		problem = "%s is done at once; there is nothing to aim" % spell_name
		return
	# Everything castable, whatever its bars and cooldowns say at a first turn.
	_battle.rules.stand_ready(0)
	_battle._menu.select(Battle.MENU_ACTION)
	_key(KEY_ENTER)
	var window = _battle._spell_window
	for index in window._sets.size():
		_key(KEY_LEFT)
	for row in 16:
		_key(KEY_UP)
	for index in window._sets.size():
		for row in window.labels.size():
			if window.selected_spell()["name"] == spell_name:
				_key(KEY_ENTER)
				if not _battle._phase in [Battle.PHASE_TARGET, Battle.PHASE_AIM]:
					problem = "%s cannot be aimed here" % spell_name
				await _wait(AIM_WAIT)
				return
			_key(KEY_DOWN)
		_key(KEY_RIGHT)
		for row in 16:
			_key(KEY_UP)
	problem = "There is no %s in the window" % spell_name


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event, true)
