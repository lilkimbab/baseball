extends GutTest
## FormCatalog: which batting form each player is given.


func _batter(id: String, bats: StringName) -> Player:
	var p := Player.new()
	p.id = id
	p.bats = bats
	return p


func test_the_forms_not_dealt_go_to_no_one_and_everyone_else_keeps_his() -> void:
	# The user, 2026-12-06, of a left-handed batter: "이거 타격 모션이 이상하지 않아?" (b12's
	# load, knees together and feet wide). The forms listed in data/forms/forms.json as not
	# dealt are given to no batter; one the pick had given one has another of his side's, and
	# no one else's changes.
	var forms := FormCatalog.swing_forms()
	if forms.is_empty():
		pass_test("no local motion pack")
		return
	var not_dealt := FormCatalog._swing_not_dealt
	assert_true(not_dealt.has("b12"), "b12 is not dealt")
	var moved := 0
	for i: int in 400:
		for bats: StringName in [&"L", &"R"]:
			var p := _batter("p%05d" % i, bats)
			var form := FormCatalog.swing_form(p, &"R")
			assert_false(not_dealt.has(form), "%s %s got %s" % [p.id, bats, form])
			var side := "L" if bats == &"L" else "R"
			var pool := forms.filter(func(f: FormCatalog.Form) -> bool: return f.hand == side)
			var picked: String = (pool[hash(p.id + ":swing:" + side) % pool.size()] as FormCatalog.Form).id
			if not not_dealt.has(picked):
				assert_eq(form, picked, "%s keeps his form" % p.id)
			else:
				moved += 1
				assert_eq(forms.filter(func(f: FormCatalog.Form) -> bool: return f.id == form)[0].hand, side, "%s's new form is of his side" % p.id)
	assert_gt(moved, 0, "some batters were moved off them")


func test_a_player_s_own_form_is_his_even_one_not_dealt() -> void:
	var forms := FormCatalog.swing_forms()
	if forms.is_empty():
		pass_test("no local motion pack")
		return
	var p := _batter("p00001", &"L")
	p.forms["batting"] = "b12"
	assert_eq(FormCatalog.swing_form(p, &"R"), "b12")
