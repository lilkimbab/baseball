class_name PlayerLooks
extends RefCounted
## A player's looks on his figure: build and height (SkinnedPuppet.set_body), hair, face,
## complexion and beard. Everyone's come from his id, except the career's player, who chose
## his on the creation screen (CareerPlayer.appearance: the user, 2026-12-01: "the looks I
## pick are not on him"): his complexion, hair and beard are those chosen.

## The creation screen's choices (data/career.ko.json): complexion from fair (0) to dark (1);
## hair as the model's style (1 to 4: the locks shown bare-headed; 0 none, only the crop on
## the scalp) and how much of the crop shows; the beard's style (skin.gdshader beard_style).
const SKIN := {"밝은": 0.08, "보통": 0.5, "어두운": 0.95}
const HAIR := {"짧은 머리": [2, 1.0], "스포츠머리": [1, 0.85], "긴 머리": [4, 1.0], "삭발": [0, 0.3]}
const BEARD := {"없음": 0, "콧수염": 1, "턱수염": 2, "염소수염": 4, "콧수염·염소수염": 3, "입술 밑 수염": 5, "턱선 수염": 6}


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
	else:
		var g := drawn(p)
		model.set_grooming(int(g["beard"]), float(g["size"]), float(g["stubble"]), float(g["crop"]), float(g["reach"]))


## A man's beard and hair when he chose none, from his id (the user, 2026-12-02: "the faces all
## look alike — tell them apart by beards, the length of the hair and so on, keeping them East
## Asian"), as the league's players wear them: most Korean players clean-shaven, a few with a
## goatee, a moustache and goatee, a moustache or a short full beard; more of the foreign ones
## bearded; stubble from faint to dark; the hair under the cap from cut close to grown down at
## the sides and the back, now and then a head shaved close. The hair stays black (as in the
## league): only its length differs.
static func drawn(p: Player) -> Dictionary:
	var rng := Rng.new(hash(p.id + ":grooming"))
	var korean := FaceLibrary.group_of(p) == "east_asian"
	# [beard style, share] (skin.gdshader): none, goatee, goatee and moustache, soul patch, along
	# the jaw, moustache, short full beard.
	var shares: Array = [[0, 0.58], [4, 0.1], [3, 0.1], [5, 0.06], [6, 0.06], [1, 0.04], [2, 0.06]] if korean \
		else [[0, 0.35], [4, 0.08], [3, 0.17], [5, 0.04], [6, 0.08], [1, 0.05], [2, 0.23]]
	var roll := rng.next_float()
	var beard := 0
	for entry: Array in shares:
		roll -= float(entry[1])
		if roll < 0.0:
			beard = int(entry[0])
			break
	var stubble := lerpf(0.1, 0.75, rng.next_float()) if beard == 0 else lerpf(0.35, 0.7, rng.next_float())
	var shaved := rng.next_float() < 0.08
	return {"beard": beard, "size": rng.next_float(), "stubble": stubble, "crop": 0.35 if shaved else lerpf(0.85, 1.0, rng.next_float()),
		"reach": 0.0 if shaved else rng.next_float()}
