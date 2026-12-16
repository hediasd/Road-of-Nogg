## The one battle moment every interface sketch shows: A1's turn, command menu
## up, cursor on the first action, the party partly hurt. Labels are the
## prototype's own placeholders (fighter ids and what each action does), kept
## as they are -- names and wording are the user's to set.

extends RefCounted

const RulesScript = preload("res://battle/arc_prototype/ArcBattleRules.gd")

const PROMPT := "A1: choose an action."
const ACTING := 0
const CURSOR_ROW := 0
const PARTY := [
	{"label": "A1", "hp": 2100, "max_hp": 2100},
	{"label": "A2", "hp": 1240, "max_hp": 1700},
	{"label": "A3", "hp": 610, "max_hp": 1600},
	{"label": "A4", "hp": 380, "max_hp": 1900},
]


static func commands() -> Array[String]:
	var out: Array[String] = []
	for action: String in RulesScript.ACTIONS:
		out.append(str(RulesScript.ACTION_LABELS[action]))
	return out
