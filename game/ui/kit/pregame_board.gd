class_name PregameBoard
extends Control
## The park's scoreboard before a quick game (ui2.md, 2026-12-06: the screen before a game shows
## the game about to be played, not a table of it): the other club and the man who starts for
## it, as a KBO board introduces him — his face, his number and name, his club's emblem and
## name — large enough to read across the park. Drawn into the scoreboard's viewport by
## MenuBackdrop.show_board.

const AMBER := ScoreboardScreen.AMBER
const LED := ScoreboardScreen.LED
const DIM := ScoreboardScreen.DIM

var club: Team
var starter: Player
## "원정" or "홈": which side the other club is.
var side := ""
var _face: Texture2D


static func make(other: Team, man: Player, other_side: String) -> PregameBoard:
	var b := PregameBoard.new()
	b.club = other
	b.starter = man
	b.side = other_side
	b.set_meta(&"key", "%s|%s|%s" % [other.id, man.id if man != null else "", other_side])
	return b


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if starter != null:
		PortraitStudio.request(self, starter, club, func(face: Texture2D) -> void:
			_face = face
			queue_redraw())


func _draw() -> void:
	var font := UiTheme.face(&"board")
	var w := size.x
	var h := size.y
	var primary := club.primary if club != null else Color(0.12, 0.16, 0.3)
	var accent := club.accent if club != null else AMBER
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.025, 0.035))
	draw_rect(Rect2(0.0, 0.0, w, 104.0), primary.darkened(0.45))
	draw_rect(Rect2(0.0, 104.0, w, 6.0), accent)
	draw_string(font, Vector2(36.0, 76.0), "오늘의 상대  ·  %s" % side, HORIZONTAL_ALIGNMENT_LEFT, -1, 58, AMBER)
	# His face, framed in the club's colour.
	var frame := Rect2(36.0, 140.0, 400.0, 420.0)
	draw_rect(frame, primary.darkened(0.6))
	if _face != null:
		var fit := _face.get_size()
		var k := maxf(frame.size.x / fit.x, frame.size.y / fit.y)
		var shown := fit * k
		draw_texture_rect_region(_face, frame, Rect2((shown - frame.size) * 0.5 / k, frame.size / k))
	draw_rect(frame, accent, false, 6.0)
	# The club, then the man.
	var x := frame.end.x + 44.0
	if club != null:
		Emblem.draw_emblem(self, club, Rect2(Vector2(x, 140.0), Vector2(150.0, 150.0)))
		draw_string(font, Vector2(x + 176.0, 250.0), club.name, HORIZONTAL_ALIGNMENT_LEFT, w - x - 200.0, 104, LED)
	draw_string(font, Vector2(x, 380.0), "선발 투수", HORIZONTAL_ALIGNMENT_LEFT, -1, 56, DIM)
	if starter != null:
		draw_string(font, Vector2(x + 300.0, 380.0), "NO.%d" % starter.number, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, AMBER)
		draw_string(font, Vector2(x, 520.0), starter.name, HORIZONTAL_ALIGNMENT_LEFT, w - x - 30.0, 120, LED)
