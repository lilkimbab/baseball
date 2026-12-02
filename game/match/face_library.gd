class_name FaceLibrary
extends RefCounted
## The players' faces (the user, 2026-12-02: "it does not look like a person's face at all";
## "every Korean player's face different, every one as real as the others"). Each is a face
## photograph of a made-up person (SFHQ, synthetic) laid on the model's head and set into a base
## head and skin made from a photographed one (Microsoft Rocketbox, MIT) the same way for every
## face (tools/blender/face_project.py, tools/face_photo_composite.py, tools/face_pack.py).
##
## assets/faces/faces.json: the head's rectangle in the model's UV map, each group's base skin,
## and the faces: id, group (east_asian, white, black, latino), the gain that brings the body's
## skin to the face's complexion.

const DIR := "res://assets/faces/"

static var _data: Dictionary = {}
static var _by_group: Dictionary = {}
static var _textures: Dictionary = {}
## Faces given out per club roster (FaceLibrary.assign).
static var _given: Dictionary = {}


static func _load() -> void:
	if not _data.is_empty() or not FileAccess.file_exists(DIR + "faces.json"):
		return
	_data = JSON.parse_string(FileAccess.get_file_as_string(DIR + "faces.json"))
	for f: Dictionary in _data.get("faces", []):
		var group := str(f["group"])
		if not _by_group.has(group):
			_by_group[group] = []
		(_by_group[group] as Array).append(f)


static func available() -> bool:
	_load()
	return not _by_group.is_empty()


## The head's rectangle in the model's UV map (x, y, width, height).
static func rect() -> Vector4:
	_load()
	var r: Array = _data.get("rect", [0.0, 0.0, 1.0, 1.0])
	return Vector4(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


## The face for a player: one of his group's, chosen by his id; with his club known, one none of
## his club-mates has (FaceLibrary.assign). Empty with no faces packed.
static func pick(player_id: String, group: String, team: Team = null) -> Dictionary:
	_load()
	var pool: Array = _by_group.get(group, _by_group.get("east_asian", []))
	if pool.is_empty():
		return {}
	if team != null:
		var given := assign(team)
		if given.has(player_id):
			return given[player_id]
	return pool[absi(hash(player_id + ":photo")) % pool.size()]


## Every man of a club his face: in the order of their ids, each the first of his own preference
## (from his id) that no one before him took, so the same club gives the same faces whatever
## order its men are drawn in.
static func assign(team: Team) -> Dictionary:
	_load()
	var ids: Array[String] = []
	for p: Player in team.players:
		ids.append(p.id)
	ids.sort()
	var key := team.id + ":" + ",".join(ids)
	if _given.has(key):
		return _given[key]
	var out := {}
	var used := {}
	for id: String in ids:
		var p := team.player(id)
		var pool: Array = _by_group.get(group_of(p), _by_group.get("east_asian", []))
		if pool.is_empty():
			continue
		# His preference from his id; the first one nobody has, or (a club with more men than
		# faces) the one fewest have.
		var start := absi(hash(id + ":photo")) % pool.size()
		var chosen: Dictionary = pool[start]
		var fewest := 1 << 30
		for k: int in pool.size():
			var f: Dictionary = pool[(start + k) % pool.size()]
			var n := int(used.get(str(f["id"]), 0))
			if n < fewest:
				fewest = n
				chosen = f
				if n == 0:
					break
		used[str(chosen["id"])] = fewest + 1
		out[id] = chosen
	_given[key] = out
	return out


## A face's texture (loaded once).
static func texture(face: Dictionary) -> Texture2D:
	var id := str(face.get("id", ""))
	if id == "":
		return null
	if not _textures.has(id):
		var path := DIR + id + ".jpg"
		_textures[id] = load(path) if ResourceLoader.exists(path) else null
	return _textures[id]


## A group's base skin (the body and the head round every face of the group).
static func base(group: String) -> Texture2D:
	_load()
	var bases: Dictionary = _data.get("bases", {})
	var file := str(bases.get(group, bases.get("east_asian", "")))
	if file == "":
		return null
	var key := "base:" + file
	if not _textures.has(key):
		_textures[key] = load(DIR + file) if ResourceLoader.exists(DIR + file) else null
	return _textures[key]


## Which faces a player gets (the user, 2026-12-02: "foreign batters as the man they are modelled
## on: white, Black or Latino"): the roster pack's "face" when it says; else a foreign player by
## his name — a Spanish or Portuguese name, first or last, a Latin American's; any other, a white
## or a Black American's (about one in three, as among the league's American players); an Asia-
## quota player and everyone else Korean.
static func group_of(p: Player) -> String:
	if p == null:
		return "east_asian"
	if p.face_group != "":
		return p.face_group
	if p.origin != &"foreign":
		return "east_asian"
	for part: String in p.name.split(" "):
		if HISPANIC.has(part):
			return "latino"
	return "black" if absi(hash(p.id + ":group")) % 100 < 32 else "white"


## Spanish and Portuguese names as they are written in Hangul (first names and surnames), and as
## the renamed real rosters write them (their first and last sounds moved to a neighbour).
const HISPANIC := {
	"가르시아": true, "로드리게스": true, "에레라": true, "페레스": true, "곤살레스": true, "곤잘레스": true,
	"에르난데스": true, "마르티네스": true, "로페스": true, "산체스": true, "라미레스": true, "토레스": true,
	"플로레스": true, "리베라": true, "고메스": true, "디아스": true, "크루스": true, "모랄레스": true,
	"오르티스": true, "구티에레스": true, "차베스": true, "라모스": true, "루이스": true, "알바레스": true,
	"카스티요": true, "히메네스": true, "바르가스": true, "로하스": true, "멘도사": true, "메디나": true,
	"아길라르": true, "소사": true, "페냐": true, "레예스": true, "누녜스": true, "게레로": true,
	"피게로아": true, "벨라스케스": true, "카브레라": true, "카마초": true, "에스피노사": true,
	"칼데론": true, "몬테로": true, "마르테": true, "알몬테": true, "산타나": true, "벨트레": true,
	"에스코바르": true, "파레데스": true, "카라스코": true, "세스페데스": true, "수아레스": true,
	"카스트로": true, "아브레우": true, "피네다": true, "로블레스": true, "오수나": true, "피메엔텔": true,
	"미겔": true, "호세": true, "후안": true, "카를로스": true, "페드로": true, "라파엘": true,
	"에두아르도": true, "펠릭스": true, "라몬": true, "마누엘": true, "안드레스": true, "헤수스": true,
	"프란시스코": true, "알레한드로": true, "리카르도": true, "에르네스토": true, "호르헤": true,
	"빅토르": true, "세르히오": true, "하비에르": true, "오스왈도": true, "요안": true, "엔리케": true,
	"페르난도": true, "다리엘": true, "헤르난": true, "아도니스": true, "라울": true, "마르셀로": true,
	"윌메르": true, "프랑키": true, "디에고": true, "알베르토": true, "로베르토": true, "에밀리오": true,
	"구스타보": true, "곤살로": true, "이스마엘": true, "오마르": true, "라자로": true, "알프레도": true,
	# (The same names as a renamed real roster writes them: tools/kbo/names.py foreign.)
	"가라스고": true,
	"가를로즈": true,
	"가마조": true,
	"가브레러": true,
	"가스트루": true,
	"가스티효": true,
	"갈데룬": true,
	"그루즈": true,
	"나모즈": true,
	"나미레즈": true,
	"나본": true,
	"나자루": true,
	"나파헬": true,
	"나훌": true,
	"네예즈": true,
	"노드리게즈": true,
	"노베르도": true,
	"노블레즈": true,
	"노페즈": true,
	"노하즈": true,
	"누이즈": true,
	"니베러": true,
	"니카르토": true,
	"도레즈": true,
	"루녜즈": true,
	"바누헬": true,
	"바레데즈": true,
	"바르데": true,
	"바르셀루": true,
	"바르티네즈": true,
	"베드루": true,
	"베디라": true,
	"베랴": true,
	"베레즈": true,
	"베르난토": true,
	"벤도자": true,
	"벨릭즈": true,
	"보랄레즈": true,
	"본테루": true,
	"브란시스고": true,
	"브랑기": true,
	"블로레즈": true,
	"비게로하": true,
	"비네타": true,
	"비메엔델": true,
	"비켈": true,
	"아비에루": true,
	"어길라루": true,
	"어도니즈": true,
	"어브레후": true,
	"언드레즈": true,
	"얼레한드루": true,
	"얼몬데": true,
	"얼바레즈": true,
	"얼베르도": true,
	"얼프레토": true,
	"에두아르토": true,
	"에레러": true,
	"에르난데즈": true,
	"에르네스도": true,
	"에르란": true,
	"에밀리호": true,
	"에수즈": true,
	"에스코바루": true,
	"에스피노자": true,
	"엔리게": true,
	"오르에": true,
	"오제": true,
	"요한": true,
	"우르티즈": true,
	"우마루": true,
	"우수라": true,
	"우스왈토": true,
	"우한": true,
	"윌메루": true,
	"의스마헬": true,
	"이메네즈": true,
	"자베즈": true,
	"잔체즈": true,
	"잔타라": true,
	"제르히호": true,
	"제스페데즈": true,
	"조자": true,
	"주아레즈": true,
	"카르시하": true,
	"케레루": true,
	"코메즈": true,
	"콘살레즈": true,
	"콘살루": true,
	"콘잘레즈": true,
	"쿠스타포": true,
	"쿠티에레즈": true,
	"타리헬": true,
	"티아즈": true,
	"티에코": true,
	"파르가즈": true,
	"펠라스케즈": true,
	"펠트리": true,
	"픽토루": true,
}
