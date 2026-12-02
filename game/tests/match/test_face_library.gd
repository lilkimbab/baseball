extends GutTest
## The players' photographed faces (match/face_library.gd; the user, 2026-12-02: "every Korean
## player's face different", "foreign batters as the man they are modelled on").


func _club(count: int, foreign: Array = []) -> Team:
	var team := Team.new()
	team.id = "t1"
	for i: int in count:
		var p := Player.new()
		p.id = "p%03d" % i
		p.name = "선수 %d" % i
		team.players.append(p)
	for spec: Array in foreign:
		var f := Player.new()
		f.id = str(spec[0])
		f.name = str(spec[1])
		f.origin = &"foreign"
		team.players.append(f)
	return team


func test_faces_are_packed_with_their_rectangle_and_bases() -> void:
	assert_true(FaceLibrary.available(), "faces are packed")
	var r := FaceLibrary.rect()
	assert_between(r.x, 0.5, 0.7, "the head's island lies on the right of the UV map")
	assert_between(r.z * r.w, 0.2, 0.35)
	for group: String in ["east_asian", "white", "black", "latino"]:
		assert_not_null(FaceLibrary.base(group), "a base skin for %s" % group)


func test_no_two_men_of_a_club_share_a_face() -> void:
	var team := _club(20)
	var given := FaceLibrary.assign(team)
	var seen := {}
	for p: Player in team.players:
		var id := str((given[p.id] as Dictionary)["id"])
		assert_false(seen.has(id), "%s's face is his alone" % p.id)
		seen[id] = true


func test_the_same_club_gives_the_same_faces_whatever_the_order() -> void:
	var team := _club(12)
	var first := {}
	for p: Player in team.players:
		first[p.id] = FaceLibrary.pick(p.id, "east_asian", team)["id"]
	team.players.reverse()
	FaceLibrary._given.clear()
	for p: Player in team.players:
		assert_eq(FaceLibrary.pick(p.id, "east_asian", team)["id"], first[p.id], p.id)


func test_foreign_players_take_their_group_by_name_or_by_the_pack() -> void:
	var latin := Player.new()
	latin.id = "f1"
	latin.name = "미겔 머피"
	latin.origin = &"foreign"
	assert_eq(FaceLibrary.group_of(latin), "latino", "a Spanish first name")
	var other := Player.new()
	other.id = "f2"
	other.name = "브렛 월리스"
	other.origin = &"foreign"
	assert_true(FaceLibrary.group_of(other) in ["white", "black"])
	other.face_group = "black"
	assert_eq(FaceLibrary.group_of(other), "black", "the pack's word first")
	var local := Player.new()
	local.id = "k1"
	local.name = "김민수"
	assert_eq(FaceLibrary.group_of(local), "east_asian")


func test_the_face_group_is_kept_in_the_roster_file() -> void:
	var p := Player.new()
	p.id = "f3"
	p.name = "닉 워드"
	p.origin = &"foreign"
	p.face_group = "white"
	var back := RosterIO.player_from(RosterIO.player_to(p, true))
	assert_eq(back.face_group, "white")
