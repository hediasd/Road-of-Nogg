## The player's team's Resonance at the bottom of the screen: a tab for each element its
## living units have, as `ui/ElementCharges.gd` draws them everywhere. The tabs of the
## elements the acting unit can use are bright, the others dimmed.
##
## They stand in the two corners, since only five fit in a row, a team often has more,
## and the menu keeps its place between them. It draws what `show_charges` was given and
## does not read the rules.

extends "res://battle/arc_prototype/hud/ArcPixelDraw.gd"

const Charges = preload("res://ui/ElementCharges.gd")
const SpellWindow = preload("res://battle/arc_prototype/hud/ArcSpellWindow.gd")
const ElementCode = preload("res://content/ElementReferences.gd")

const GAP := SpellWindow.TAB_GAP

## Element -> charge, in the order of the tabs.
var charges := {}
var _bright: Array = []
var _cubes := Charges.new()


## `now`: element -> charge 0-3; `bright`: the elements the acting unit has.
func show_charges(now: Dictionary, bright: Array) -> void:
	if now == charges and now.keys() == charges.keys() and bright == _bright:
		return
	charges = now
	_bright = bright
	queue_redraw()


## The tabs' boxes, in the order of `charges`: down the left corner, then down the right,
## which has one less when they are odd. The lowest stand on the margin.
func tab_rects() -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	var elements := charges.keys()
	var left := ceili(elements.size() / 2.0)
	for k in elements.size():
		var tab := Charges.tab_size(self, ElementCode.code(elements[k]))
		var below := left - 1 - k if k < left else elements.size() - 1 - k
		out.append(Rect2i(SCREEN_MARGIN if k < left else int(size.x) - SCREEN_MARGIN - tab.x,
			int(size.y) - SCREEN_MARGIN - tab.y - below * (tab.y + GAP), tab.x, tab.y))
	return out


func _process(delta: float) -> void:
	if _cubes.advance(charges, delta):
		queue_redraw()


func _draw() -> void:
	var tabs := tab_rects()
	var elements := charges.keys()
	for k in tabs.size():
		var bright := _bright.has(elements[k])
		_cubes.draw_tab(self, tabs[k], ElementCode.code(elements[k]), elements[k], int(charges[elements[k]]),
			SpellWindow.INK if bright else SpellWindow.SOFT, Color.WHITE if bright else SpellWindow.INACTIVE_TINT)
