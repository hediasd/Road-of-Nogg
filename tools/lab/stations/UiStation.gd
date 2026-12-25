## UI - one window or screen of the formation battle, standing still.
##
## The selection screen, the spell window and the Options window stand over a flat
## backdrop, built from the battle's own scripts. The `battle_*` states put up the battle
## itself and get there with key presses, as a player would.
##
## Playing lets the texts of a window scroll. Of the states that do more, `select_refused`
## makes the fifth pick, `battle_auto` hands the team to the AI for a round, and
## `battle_full` aims a spell across the crowd and casts it.
##
## Nothing is drawn or laid out here: the windows do that.

extends "res://tools/lab/LabStation.gd"

const Battle = preload("res://battle/formation/FormationBattle.gd")
const Pool = preload("res://battle/formation/FormationPool.gd")
const Rules = preload("res://battle/formation/FormationRules.gd")
const Select = preload("res://battle/formation/FormationTeamSelect.gd")
const SpellWindow = preload("res://battle/formation/FormationSpellWindow.gd")
const Options = preload("res://battle/formation/FormationOptionsWindow.gd")
const Spells = preload("res://content/SpellReferences.gd")
const Canvas = preload("res://battle/formation/FormationCanvas.gd")
const Fonts = preload("res://battle/formation/FormationFonts.gd")
const Marquee = preload("res://battle/formation/FormationMarquee.gd")
const Menu = preload("res://battle/arc_prototype/hud/ArcActionMenu.gd")

const SELECT_EMPTY := "select_empty"
const SELECT_FULL := "select_full"
const SELECT_START := "select_start"
const SELECT_REFUSED := "select_refused"
const SELECT_CARD := "select_card"
const SPELL_WINDOW := "spell_window"
const SPELL_LONG := "spell_long"
const OPTIONS := "options"
const BATTLE_SELECT := "battle_select"
const BATTLE_MENU := "battle_menu"
const BATTLE_MOVE := "battle_move"
const BATTLE_WINDOW := "battle_window"
const BATTLE_AIM := "battle_aim"
const BATTLE_OPTIONS := "battle_options"
const BATTLE_AUTO := "battle_auto"
const BATTLE_FULL := "battle_full"
const BATTLE_OVER := "battle_over"
const STATES := [SELECT_EMPTY, SELECT_FULL, SELECT_START, SELECT_REFUSED, SELECT_CARD, SPELL_WINDOW, SPELL_LONG,
	OPTIONS, BATTLE_SELECT, BATTLE_MENU, BATTLE_MOVE, BATTLE_WINDOW, BATTLE_AIM, BATTLE_OPTIONS, BATTLE_AUTO,
	BATTLE_FULL, BATTLE_OVER]
## Which states each of the other fields says something about.
const WITH_SLOT := [SELECT_EMPTY, SELECT_CARD, SPELL_WINDOW, BATTLE_MENU, BATTLE_MOVE, BATTLE_WINDOW, BATTLE_AIM,
	BATTLE_OPTIONS, BATTLE_AUTO, BATTLE_OVER]
const WITH_SPELL := [SELECT_CARD, SPELL_WINDOW, BATTLE_WINDOW, BATTLE_AIM]
const WITH_ANY_SPELL := [SPELL_WINDOW, BATTLE_WINDOW, BATTLE_AIM]
const WITH_CHARGES := [SPELL_WINDOW, BATTLE_MENU, BATTLE_WINDOW]
const WITH_HP := [BATTLE_MENU, BATTLE_MOVE, BATTLE_WINDOW, BATTLE_AIM, BATTLE_OPTIONS, BATTLE_AUTO, BATTLE_FULL]
const HP := ["full", "half", "one"]

const BACKDROP := Color8(52, 74, 58)
## Seconds for a window's fade and the selection screen's.
const FADE_WAIT := 0.25
## Seconds the long texts are given to scroll.
const SCROLL_PLAY := 3.0
## Room between the two windows of `spell_long`, in canvas pixels: the upper one stands
## clear of the lower one's tabs.
const WINDOW_GAP := 22
## How much the turns that are only passed through are hurried.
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
## Whose turn it is there, of that team, and what it casts.
const FULL_FIGHTER := 1
const FULL_SPELL := "Aurora Veil"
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
	var state: String = setup.get("state", SELECT_EMPTY)
	if state in WITH_SLOT:
		var monsters := range(_pool.size()).map(func(slot: int) -> Dictionary:
			return {"value": slot, "label": str(_info(slot)["monster"])})
		out.append({"key": "slot", "label": "Monster", "kind": "choice", "options": monsters, "default": 0})
	if state in WITH_SPELL:
		var names := _offered(setup.get("slot", 0), state in WITH_ANY_SPELL)
		out.append({"key": "spell", "label": "Spell", "kind": "choice", "options": names, "default": names[0]})
	if state in WITH_ANY_SPELL:
		out.append({"key": "more", "label": "More spells", "kind": "number", "options": [0, Spells.getNames().size()], "default": 0})
	if state in WITH_CHARGES:
		out.append({"key": "charges", "label": "Charges", "kind": "number", "options": [0, 3], "default": 0})
	if state in WITH_HP:
		out.append({"key": "hp", "label": "HP", "kind": "choice", "options": HP, "default": HP[0]})
	return out


## The monster's own spells first; then, where it may cast `any`, the basic actions and the
## rest of the catalog.
func _offered(slot: int, any: bool) -> Array:
	var out := _spell_names(slot)
	if any:
		out.append_array(Rules.BASIC_ACTIONS.map(func(basic: Dictionary) -> String: return basic["name"]))
		for spell_name in Spells.getNames():
			if not out.has(spell_name):
				out.append(spell_name)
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
		SELECT_EMPTY, SELECT_FULL, SELECT_START, SELECT_REFUSED, SELECT_CARD:
			await _open_select()
		SPELL_WINDOW:
			var canvas := _add_canvas()
			_add_spell_window(canvas, setup["slot"], setup["spell"], setup["charges"])
			await _wait(FADE_WAIT)
		SPELL_LONG:
			await _open_long()
		OPTIONS:
			_add_options(_add_canvas())
			await _wait(FADE_WAIT)
		BATTLE_SELECT:
			add_battle()
			await _wait(1.0)
		_:
			await _open_battle()


func play() -> void:
	if problem != "":
		return
	match setup["state"]:
		SELECT_REFUSED:
			_press("ui_accept")
		SELECT_EMPTY, SELECT_CARD, SPELL_WINDOW, SPELL_LONG, BATTLE_WINDOW:
			await _wait(SCROLL_PLAY)
		BATTLE_AUTO:
			await _play_auto()
		BATTLE_FULL:
			await _play_full()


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
	match state:
		SELECT_EMPTY:
			_point_at_monster(setup["slot"])
		SELECT_START:
			# The cursor goes down the rows to it.
			for row in _pool.size():
				if not _screen.is_on_start():
					_press("ui_down")
		SELECT_REFUSED:
			_point_at_monster(other)
		SELECT_CARD:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = Vector2((_screen.spell_rect(_spell_names(setup["slot"]).find(setup["spell"])) as Rect2i).get_center())
			_screen.handle_input(click, 1)
	await _wait(FADE_WAIT)


func _point_at_monster(slot: int) -> void:
	_screen.show_slot(slot)
	var point := InputEventMouseMotion.new()
	point.position = Vector2((_screen.cell_rect(slot) as Rect2i).get_center())
	_screen.handle_input(point, 1)


func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	_screen.handle_input(event, 1)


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
## of a battle, with every bar at `charges`.
func _add_spell_window(canvas: Control, slot: int, spell_name: String, charges: int = 0) -> Control:
	var rules := Rules.new()
	var roster := _pool.roster([slot])
	_teach(roster[0], spell_name)
	rules.setup(roster + Battle.ENEMIES, 1)
	_charge(rules, charges)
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


## Gives a roster entry the spell chosen for it, and as many `more` off the catalog.
func _teach(entry: Dictionary, spell_name: String) -> void:
	for one: String in [spell_name] + Spells.getNames().slice(0, setup.get("more", 0)):
		if Spells.hasReference(one) and not entry["extra_spells"].has(one):
			entry["extra_spells"].append(one)


func _charge(rules: Rules, charges: int) -> void:
	for element: String in rules.charges(0):
		rules._set_bar(Rules.TEAM_A, element, charges)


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
	if state in WITH_ANY_SPELL:
		_teach(roster[0], setup["spell"])
	_battle = add_battle()
	if state == BATTLE_FULL:
		_battle.spell_table = TABLE
	_battle.start_battle(roster + Battle.ENEMIES)
	# The camera stays where it is.
	_key(KEY_O)
	var speed := Engine.time_scale
	Engine.time_scale = FAST
	match state:
		BATTLE_FULL:
			await _fill_board()
		BATTLE_OVER:
			await _end_battle()
		_:
			await _my_turn(0)
			_set_hp({})
			if state in WITH_CHARGES:
				_charge(_battle.rules, setup["charges"])
				_battle._show_charges()
	if problem == "":
		await _wait(SETTLE)
		# A board counts to its new HP at a pace set by its maximum, and from the
		# inflated HP of a filled board that takes longer than the settling.
		while _battle.rules.fighters.any(func(entry: Dictionary) -> bool:
				return _battle._boards.shown_hp(int(entry["id"])) != int(entry["hp"])):
			await _wait(LOOK)
	Engine.time_scale = speed
	await _wait(AFTER_SETTLE)
	if problem != "":
		return
	match state:
		BATTLE_MOVE:
			_choose(Battle.MENU_MOVE)
			await _wait(AIM_WAIT)
		BATTLE_WINDOW:
			_open_window_on(setup["spell"])
			await _wait(FADE_WAIT)
		BATTLE_AIM:
			await _aim(0, setup["spell"])
		BATTLE_OPTIONS:
			_choose(Battle.MENU_OPTIONS)
			await _wait(FADE_WAIT)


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
		await _my_turn(FULL_FIGHTER)
	if problem == "" and _battle.rules.fighters.size() < FULL_UNITS:
		problem = "Only %d units came to the board" % _battle.rules.fighters.size()
	_set_hp(real)


## The AI plays both sides, the foes with one HP each, until nobody of them stands.
func _end_battle() -> void:
	await _my_turn()
	for id: int in _battle.rules.living(Rules.TEAM_B):
		_battle.rules.fighters[id]["hp"] = 1
	_battle._boards.sync(_battle.rules.fighters)
	_key(KEY_A)
	while _battle._phase != Battle.PHASE_OVER:
		await _wait(LOOK)


## The team on Auto until the round is over.
func _play_auto() -> void:
	var round_now: int = _battle.rules.round_number
	_key(KEY_A)
	while _battle.rules.round_number == round_now and _battle._phase != Battle.PHASE_OVER:
		await get_tree().process_frame


## Aims across the crowd and, once the camera is there, casts.
func _play_full() -> void:
	await _aim(FULL_FIGHTER, FULL_SPELL)
	if problem != "":
		return
	_key(KEY_ENTER)
	while _battle.rules.current_id == FULL_FIGHTER and _battle._phase == Battle.PHASE_BUSY:
		await get_tree().process_frame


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


## From the menu, opens what its button opens.
func _choose(button: int) -> void:
	_battle._menu.select(button)
	_key(KEY_ENTER)


## From the menu, opens the window on `spell_name`.
func _open_window_on(spell_name: String) -> void:
	_choose(Battle.MENU_ACTION)
	var window = _battle._spell_window
	for index in window._sets.size():
		_key(KEY_LEFT)
	for index in window._sets.size():
		for row in window.labels.size():
			_key(KEY_UP)
		for row in window.labels.size():
			if window.selected_spell()["name"] == spell_name:
				return
			_key(KEY_DOWN)
		_key(KEY_RIGHT)
	problem = "There is no %s in the window" % spell_name


## From the menu of `fighter`'s turn, aims `spell_name`.
func _aim(fighter: int, spell_name: String) -> void:
	if _battle.rules.target_kind(spell_name) == Rules.TARGET_SELF:
		problem = "%s is done at once; there is nothing to aim" % spell_name
		return
	# Everything castable, whatever its bars and cooldowns say at a first turn.
	_battle.rules.stand_ready(fighter)
	_battle._show_charges()
	_open_window_on(spell_name)
	if problem != "":
		return
	_key(KEY_ENTER)
	if not _battle._phase in [Battle.PHASE_TARGET, Battle.PHASE_AIM]:
		problem = "%s cannot be aimed here" % spell_name
	await _wait(AIM_WAIT)


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event, true)
