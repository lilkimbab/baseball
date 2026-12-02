class_name UniformFonts
extends RefCounted
## The lettering sewn onto the uniforms, in faces the game may carry (the user, 2026-12-02:
## "fonts like real KBO players', as long as no copyright is broken"). Set side by side with
## photographs of KBO uniforms (tools/font_sheet.gd): names on the back in Korean, in a heavy
## gothic set wide; numbers in a block or a slanted athletic face, outlined; the nickname
## across the chest mostly in a script.
##   numbers  num_block   Giants Bold (the Lotte Giants' own face, free to pass on unaltered)
##            num_inline  Giants Inline (the same, slanted with a line inside, as on their backs)
##            num_italic  Changa One Italic
##            num_wide    Russo One
##            num_slab    Alfa Slab One
##            num_tall    Anton
##   chest    script      Yellowtail;  script_brush  Kaushan Script;  script_round  Norican
##            block       Russo One;   slab          Alfa Slab One
##   names    name        Giants Bold; name_gothic   Pretendard ExtraBold; name_square  Do Hyeon
## (The personal-use recreations of MLB faces in the local pack are no longer worn.)

const BUNDLED := "res://assets/fonts/uniform/"
const GIANTS := "res://ui/fonts/giants/"
const FACES := {
	&"num_block": GIANTS + "Giants-Bold.woff2",
	&"num_inline": GIANTS + "Giants-Inline.woff2",
	&"num_italic": BUNDLED + "ChangaOne-Italic.ttf",
	&"num_wide": BUNDLED + "RussoOne-Regular.ttf",
	&"num_slab": BUNDLED + "AlfaSlabOne-Regular.ttf",
	&"num_tall": BUNDLED + "Anton-Regular.ttf",
	&"script": BUNDLED + "Yellowtail-Regular.ttf",
	&"script_brush": BUNDLED + "KaushanScript-Regular.ttf",
	&"script_round": BUNDLED + "Norican-Regular.ttf",
	&"block": BUNDLED + "RussoOne-Regular.ttf",
	&"slab": BUNDLED + "AlfaSlabOne-Regular.ttf",
	&"name": GIANTS + "Giants-Bold.woff2",
	&"name_gothic": BUNDLED + "Pretendard-ExtraBold.otf",
	&"name_square": BUNDLED + "DoHyeon-Regular.ttf",
}
const NUMBERS: Array[StringName] = [&"num_block", &"num_inline", &"num_italic", &"num_wide", &"num_slab", &"num_tall"]
const SCRIPTS: Array[StringName] = [&"script", &"script_brush", &"script_round"]
const NAMES: Array[StringName] = [&"name", &"name_gothic", &"name_square"]

static var _cache: Dictionary[StringName, Font] = {}


static func face(kind: StringName) -> Font:
	if _cache.has(kind):
		return _cache[kind]
	var font := load(str(FACES.get(kind, FACES[&"num_block"]))) as Font
	# Korean falls back to the name face (the number and script faces have Latin letters only).
	if kind != &"name" and font is FontFile:
		var with_korean := FontVariation.new()
		with_korean.base_font = font
		with_korean.fallbacks = [face(&"name")]
		font = with_korean
	_cache[kind] = font
	return font
