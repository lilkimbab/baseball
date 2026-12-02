class_name PlayerLooks
extends RefCounted
## A player's looks on his figure: build and height (SkinnedPuppet.set_body), hair, face,
## complexion and beard. Everyone's come from his id, except the career's player, who chose
## his on the creation screen (CareerPlayer.appearance: the user, 2026-12-01: "the looks I
## pick are not on him"): his complexion, hair and beard are those chosen.

## The creation screen's choices (data/career.ko.json): complexion from fair (0) to dark (1);
## hair as the model's style (1 to 4: the locks shown bare-headed; 0 none, only the crop on
## the scalp) and how much of the crop shows; beard 0 none, 1 a moustache, 2 a full beard.
const SKIN := {"밝은": 0.08, "보통": 0.5, "어두운": 0.95}
const HAIR := {"짧은 머리": [2, 1.0], "스포츠머리": [1, 0.85], "긴 머리": [4, 1.0], "삭발": [0, 0.3]}
const BEARD := {"없음": 0, "콧수염": 1, "턱수염": 2}


## The looks chosen for this player, or empty (drawn from his id).
static func of(p: Player) -> Dictionary:
	if p == null:
		return {}
	var c := CareerSession.career
	if c != null and c.player != null and c.player.id == p.id:
		return c.appearance
	return {}


## Puts a player's hair, face and chosen looks on a figure; `looks` in place of his own
## (the creation screen's preview, before the career begins).
static func dress(model: SkinnedPuppet, p: Player, age: int, looks: Dictionary = {}, team: Team = null) -> void:
	if model == null or p == null:
		return
	var chosen: Dictionary = looks if not looks.is_empty() else of(p)
	var hair: Array = HAIR.get(str(chosen.get("hair", "")), [1 + absi(hash(p.id)) % 4, 1.0])
	model.set_hair(int(hair[0]), MatchScene.hair_color_of(p))
	model.set_face(p.id, age, FaceLibrary.group_of(p), team)
	if not chosen.is_empty():
		model.set_looks(float(SKIN.get(str(chosen.get("skin", "")), 0.5)), int(BEARD.get(str(chosen.get("beard", "")), 0)), float(hair[1]))
