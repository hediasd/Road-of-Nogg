## The face of a raised card in the formation battle: the arc prototype's, with
## the unit's label in the formation battle's name font.

extends "res://battle/arc_prototype/world/ArcBoardCard.gd"

const Fonts = preload("res://battle/formation/FormationFonts.gd")


## The base asks for Nogg Herald where a name goes; it gets the name font, on
## the same baseline.
func text(pos: Vector2i, value: String, color: Color, shadow: Color = Color.BLACK,
		font: Font = TERMINAL, size: int = TERMINAL_SIZE) -> void:
	if font == HERALD:
		font = Fonts.name_font()
		size = Fonts.NAME_FONT_SIZE
		pos.y += Fonts.BASELINE - int(font.get_ascent(size))
	super(pos, value, color, shadow, font, size)
