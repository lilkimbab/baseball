class_name ShopScreen
extends Screen
## The shop: points earned by playing buy things that the modes in progress use —
## gear for the career's player (each piece raises one rating, as the gear from reward boxes
## does), special training (growth points in one field), and funds for the league club.
## Laid out as a store (the user: "real 3D models, a little flashy, so it feels like buying the
## real thing"): the products on a shelf, each its own model (ProductStage) on a turntable;
## the one picked large, turning under the spotlight, in three grades — standard, pro, elite —
## dearer and better (the user: "a different design by price, a real difference in what they
## do, the dear ones finer without being garish").

const GEAR_PRICE := 400
const TRAINING_PRICE := 250
const TRAINING_GP := 10.0
const FUNDS_PRICE := 200
const FUNDS_POINTS := 50
const GRADES: Array[String] = ["스탠다드", "프로", "엘리트", "시그니처"]
const GRADE_LATIN: Array[String] = ["STANDARD", "PRO", "ELITE", "SIGNATURE"]
## The signature grade: not for sale; each piece is earned by an achievement at 올스타 or
## harder (data/achievements.ko.json) and then taken for nothing (the user: "special items by
## difficulty too").
const SIGNATURE := 3
## By grade: what gear adds to its rating and costs; growth points and price of training; the
## club points and price of funds.
const GEAR_AMOUNT: Array[int] = [1, 2, 3, 4]
const GEAR_PRICES: Array[int] = [GEAR_PRICE, 1000, 2200, 0]
const TRAINING_GPS: Array[float] = [TRAINING_GP, 25.0, 50.0]
const TRAINING_PRICES: Array[int] = [TRAINING_PRICE, 550, 1000]
const FUNDS_AMOUNTS: Array[int] = [FUNDS_POINTS, 150, 400, 1000]
const FUNDS_PRICES: Array[int] = [FUNDS_PRICE, 550, 1300, 0]

## The product picked (its base id) and the grade shown.
static var picked := ""
static var picked_grade := 0

var message := ""
var _rules: CareerRules


func setup() -> void:
	heading = "상점"
	heading_latin = "STORE"
	vantage = &"stands"
	dock_id = "shop"


## Everything on sale, every grade: id (the base id, with ":1" or ":2" for the higher grades),
## base, grade, kind, name, effect, price, and what it is (gear, field).
func items() -> Array[Dictionary]:
	if _rules == null:
		_rules = CareerIO.load_default()
	var out: Array[Dictionary] = []
	for g: Dictionary in _rules.gear:
		var rating := str(g.get("rating", ""))
		var base_name := str(g.get("name", ""))
		for grade: int in 4:
			var base := "gear:" + base_name
			out.append({"id": base + ("" if grade == 0 else ":%d" % grade), "base": base, "grade": grade, "kind": "장비",
				"base_name": base_name, "name": base_name + ("" if grade == 0 else " " + GRADES[grade]), "price": GEAR_PRICES[grade],
				"effect": "%s +%d" % [CareerScreen.RATING_NAMES.get(rating, rating), GEAR_AMOUNT[grade] * int(g.get("amount", 1))],
				"gear": g, "amount": GEAR_AMOUNT[grade] * int(g.get("amount", 1)), "field": _rules.field_of(rating)})
	for field: String in ["batting", "running", "fielding", "pitching"]:
		for grade: int in 3:
			var base := "gp:" + field
			out.append({"id": base + ("" if grade == 0 else ":%d" % grade), "base": base, "grade": grade, "kind": "훈련",
				"base_name": "%s 특별 훈련" % CareerScreen.FIELD_NAMES[field], "name": "%s 특별 훈련%s" % [CareerScreen.FIELD_NAMES[field], "" if grade == 0 else " " + GRADES[grade]],
				"price": TRAINING_PRICES[grade], "effect": "%s 성장 포인트 +%d" % [CareerScreen.FIELD_NAMES[field], roundi(TRAINING_GPS[grade])], "gp": TRAINING_GPS[grade], "field": field})
	for grade: int in 4:
		out.append({"id": "club" + ("" if grade == 0 else ":%d" % grade), "base": "club", "grade": grade, "kind": "구단", "base_name": "구단 운영 자금",
			"name": "구단 운영 자금" + ("" if grade == 0 else " " + GRADES[grade]), "price": FUNDS_PRICES[grade], "effect": "구단 포인트 +%d" % FUNDS_AMOUNTS[grade], "funds": FUNDS_AMOUNTS[grade]})
	return out


## The grade of a piece of gear the career's player already has (−1 none).
static func owned_grade(base_name: String) -> int:
	var c := CareerSession.career
	if c == null:
		return -1
	for grade: int in range(SIGNATURE, -1, -1):
		if c.gear.has(base_name + ("" if grade == 0 else " " + GRADES[grade])):
			return grade
	return -1


## Why an item cannot be bought now ("" when it can). `with_money`: paid from the career
## player's own money (gear only: CareerMoney.SHOP_RATE won a point) instead of points.
func problem(item: Dictionary, with_money: bool = false) -> String:
	var id := str(item["id"])
	if int(item["grade"]) == SIGNATURE:
		var key := "club" if id.begins_with("club") else "gear:" + str(item["base_name"])
		if not Achievements.has_item(key):
			var source := Achievements.source_of(key)
			return "업적 '%s' 달성 보상 (%s)" % [source.name, source.about] if source != null else "업적 보상"
		if id.begins_with("club") and int(Profile.owned.get(id, 0)) > 0:
			return "이미 받았습니다"
	if id.begins_with("club"):
		if LeagueSession.season == null or LeagueSession.season.club == null:
			return "리그 모드를 진행 중일 때 구매할 수 있습니다"
		return "포인트가 부족합니다" if Profile.points < int(item["price"]) else ""
	var c := CareerSession.career
	if CareerSession.career_season == null or c == null:
		return "전설의 시작을 진행 중일 때 구매할 수 있습니다"
	var pitching := str(item.get("field", "")) == "pitching"
	if pitching != c.is_pitcher():
		return "투수 전용 상품입니다" if pitching else "타자 전용 상품입니다"
	if id.begins_with("gear:") and owned_grade(str(item["base_name"])) >= int(item["grade"]):
		return "이미 보유한 장비입니다" if owned_grade(str(item["base_name"])) == int(item["grade"]) else "더 좋은 등급을 보유하고 있습니다"
	if with_money:
		if not id.begins_with("gear:"):
			return "보유 금액으로는 장비만 구매할 수 있습니다"
		if CareerSession.career_season.season.school:
			return "프로 입단 후에 보유 금액으로 구매할 수 있습니다"
		var short := money_price(item) - c.money
		return "보유 금액이 %s 원 부족합니다" % FreeAgency.money(short) if short > 0 else ""
	if Profile.points < int(item["price"]):
		return "포인트가 부족합니다"
	return ""


## Buys an item: the points are taken and the mode it belongs to gets it (a better grade of gear
## he has adds only what it adds over the one he has). Returns what to say.
func buy(id: String, with_money: bool = false) -> String:
	for item: Dictionary in items():
		if str(item["id"]) != id:
			continue
		var why := problem(item, with_money)
		if why != "":
			return why
		if with_money:
			CareerSession.career.money -= money_price(item)
		elif not Profile.spend(int(item["price"])):
			return "포인트가 부족합니다"
		Profile.owned[id] = int(Profile.owned.get(id, 0)) + 1
		Profile.save_file()
		Achievements.bought()
		if id.begins_with("club"):
			LeagueSession.season.club.points += int(item["funds"])
			LeagueSession.autosave()
		elif id.begins_with("gp:"):
			var c := CareerSession.career
			var field := str(item["field"])
			c.gp[field] = float(c.gp.get(field, 0.0)) + float(item["gp"])
			CareerSession.autosave()
		else:
			var c := CareerSession.career
			var g: Dictionary = item["gear"]
			var had := owned_grade(str(item["base_name"]))
			var already := GEAR_AMOUNT[had] * int(g.get("amount", 1)) if had >= 0 else 0
			# The better grade replaces the one he had (both were listed among his gear).
			for grade: int in SIGNATURE + 1:
				c.gear.erase(str(item["base_name"]) + ("" if grade == 0 else " " + GRADES[grade]))
			c.gear[str(item["name"])] = str(g.get("rating", ""))
			Training.grow(c.player, PackedStringArray([str(g.get("rating", ""))]), float(int(item["amount"]) - already))
			CareerSession.autosave()
			Achievements.check_career(CareerSession.career_season)
		return "%s 구매 완료" % item["name"]
	return "없는 상품입니다"


## What buying a piece of gear does to the career player's rating, as shown: [before, after]
## (the grade he has subtracted, as buy() does, and held at the ceiling: at 99 a better grade
## adds nothing). Empty when there is no career player or the item is not gear.
static func gear_gain(item: Dictionary) -> Array:
	var c := CareerSession.career
	if c == null or not str(item["id"]).begins_with("gear:"):
		return []
	var g: Dictionary = item["gear"]
	var rating := str(g.get("rating", ""))
	var had := owned_grade(str(item["base_name"]))
	var already := GEAR_AMOUNT[had] * int(g.get("amount", 1)) if had >= 0 else 0
	var copy := c.player.with_form(1.0)
	Training.grow(copy, PackedStringArray([rating]), float(int(item["amount"]) - already))
	return [UiTheme.shown(Growth.value(c.player, rating)), UiTheme.shown(Growth.value(copy, rating))]


## The grade a product opens at: for gear he has, the next one up (the one he would buy; it
## opened at the standard grade he already had: the design review, 2026-12-01).
static func opening_grade(family: Array) -> int:
	var first: Dictionary = family[0]
	if str(first["kind"]) != "장비":
		return 0
	var had := owned_grade(str(first["base_name"]))
	return clampi(had + 1, 0, mini(SIGNATURE - 1, family.size() - 1)) if had < SIGNATURE - 1 else had


## A piece of gear's price in won (10,000 won), bought with the career player's own money.
static func money_price(item: Dictionary) -> int:
	return int(item["price"]) * CareerMoney.SHOP_RATE


## Each item's model on the shelf (ProductStage): the game's own bat, gloves, spikes and guard,
## and a rosin bag, dumbbells and coins made for the shop.
const MODELS := {"가벼운 배트": "light_bat", "묵직한 배트": "heavy_bat", "가죽 장갑": "glove", "스파이크": "spikes", "보호대": "elbow_guard",
	"투수 글러브": "pitcher_glove", "로진백": "rosin"}
const KIND_COLOURS := {"장비": Color(0.95, 0.55, 0.12), "훈련": Color(0.2, 0.78, 0.42), "구단": Color(1.0, 0.78, 0.25)}

## Which side of the shop is open: what is bought for the 전설의 시작 player (&"player": gear and
## training) or for the league club (&"club": its funds). The points are one purse for every
## mode; what each item goes to was not said anywhere (the user, 2026-12-01: "I can't tell
## whether what I buy applies to the league or to my legend"). Entering from a mode opens its
## side (open_for); otherwise the side of the mode in progress.
static var destination: StringName = &""


## Opens the shop on one side: from the career screen the player's, from the league the club's.
static func open_for(side: StringName) -> void:
	destination = side
	picked = ""
	picked_grade = 0


## The side shown: the one asked for, else the mode in progress (the player's when both or
## neither are).
static func side_shown() -> StringName:
	if destination != &"":
		return destination
	if CareerSession.career == null and LeagueSession.season != null and LeagueSession.season.club != null:
		return &"club"
	return &"player"


## Who gets what is bought on a side: the career player's name, the league club's name, or ""
## when that mode is not in progress.
static func receiver(side: StringName) -> String:
	if side == &"club":
		var s := LeagueSession.season
		if s == null or s.club == null or not s.teams.has(s.my_team):
			return ""
		return s.teams[s.my_team].name
	var c := CareerSession.career
	if c == null or c.player == null:
		return ""
	return c.player.name


## (The two sides are different lists: a place on one is not kept for the other.)
func scroll_key() -> String:
	return String(side_shown())


static func side_of(item: Dictionary) -> StringName:
	return &"club" if str(item["kind"]) == "구단" else &"player"


static func model_of(item: Dictionary) -> String:
	return str(MODELS.get(str(item.get("base_name", item["name"])), "training" if str(item["kind"]) == "훈련" else ("coins" if str(item["kind"]) == "구단" else "light_bat")))


## The store as games lay one out: the kinds as tabs, the products on a shelf (each its model,
## its name, what it does and its price range); the one picked large on the right in the grade
## chosen, with the way to buy it.
func build() -> void:
	var list := items()
	var columns := UiKit.hbox(20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(columns)
	var left := UiKit.vbox(12)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var side_now := side_shown()
	var mine := receiver(&"player")
	var ours := receiver(&"club")
	left.add_child(UiKit.segmented(["player", "club"], ["내 선수" + (" · " + mine if mine != "" else ""), "내 구단" + (" · " + ours if ours != "" else "")], String(side_now), func(id: String) -> void:
		destination = StringName(id)
		picked = ""
		picked_grade = 0
		message = ""
		refresh()))
	# What this side is for, and who gets it.
	var who := mine if side_now == &"player" else ours
	var note := ""
	if side_now == &"player":
		note = "장비와 특별 훈련은 전설의 시작의 %s 선수에게 적용됩니다" % who if who != "" else "장비와 특별 훈련은 전설의 시작 선수에게 적용됩니다. 지금은 진행 중인 전설의 시작이 없습니다"
	else:
		note = "구단 운영 자금은 리그 모드의 %s 구단 포인트가 됩니다 (스카우트 레벨 업, 새 후보 보고서)" % who if who != "" else "구단 운영 자금은 리그 모드 구단의 포인트가 됩니다. 지금은 진행 중인 리그가 없습니다"
	left.add_child(UiKit.label(note + "  ·  포인트는 모든 모드가 함께 씁니다", 16, UiTheme.INK if who != "" else UiTheme.DIM, 600))
	var p := panel("", "", left, 0.0, "")
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := UiKit.scroll()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	p.body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	var grades: Dictionary = {}
	for item: Dictionary in list:
		if not grades.has(item["base"]):
			grades[item["base"]] = []
		(grades[item["base"]] as Array).append(item)
	if side_now == &"club" and grades.has("club"):
		# One product in four grades: a table of what is spent and what the club gets, not a
		# shelf with one card on it (the design review, 2026-12-01).
		grid.columns = 1
		_club_rows(grid, grades["club"])
		if picked == "":
			picked = "club"
	for base: String in grades:
		var family: Array = grades[base]
		if side_of(family[0]) != side_now or side_now == &"club":
			continue
		# Only what his own player can use (a batter's shelf without the pitchers' things).
		var c := CareerSession.career
		if side_now == &"player" and c != null and (str(family[0].get("field", "")) == "pitching") != c.is_pitcher():
			continue
		grid.add_child(_card(family, base == picked))
	var side := panel("", "", columns, 560.0, "")
	if grades.has(picked) and side_of((grades[picked] as Array)[0]) == side_now:
		var family: Array = grades[picked]
		_detail(side, family[clampi(picked_grade, 0, family.size() - 1)], family)
	else:
		_detail(side, {}, [])


## The club's funds as rows, a grade each: the shared points it costs and the balance after it,
## the club points it gives and the club's after it; under them what those points buy in the
## league (a new scouting report, the next scouting level).
func _club_rows(parent: Control, family: Array) -> void:
	var s := LeagueSession.season
	var club_points := s.club.points if s != null and s.club != null else -1
	for item: Dictionary in family:
		var grade := int(item["grade"])
		var on := picked == "club" and picked_grade == grade
		var row := Button.new()
		row.custom_minimum_size = Vector2(0.0, 74.0)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.focus_mode = Control.FOCUS_NONE
		for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color(1.0, 1.0, 1.0, 0.11 if state == "hover" else 0.05)
			if state == "focus":
				box.bg_color = Color(0, 0, 0, 0)
			box.set_corner_radius_all(6)
			if on:
				box.set_border_width_all(3)
				box.border_color = UiTheme.BRAND
			row.add_theme_stylebox_override(state, box)
		row.pressed.connect(func() -> void:
			picked = "club"
			picked_grade = grade
			message = ""
			refresh())
		var line := UiKit.hbox(14)
		line.set_anchors_preset(Control.PRESET_FULL_RECT)
		line.offset_left = 16.0
		line.offset_right = -16.0
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(line)
		var name := UiKit.latin(GRADE_LATIN[grade], 20, ProductStage.GRADE_RINGS[grade], true)
		name.custom_minimum_size.x = 150.0
		line.add_child(name)
		var price := int(item["price"])
		var cost := "업적 보상"
		if grade != SIGNATURE:
			cost = "%d P → %d P" % [Profile.points, Profile.points - price] if Profile.points >= price else "%d P (%d P 부족)" % [price, price - Profile.points]
		var spend := UiKit.label(("공통 포인트  " + cost) if grade != SIGNATURE else cost, 18, UiTheme.INK if grade == SIGNATURE or Profile.points >= int(item["price"]) else UiTheme.RED, 600)
		spend.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(spend)
		var gets := "구단 포인트 +%d" % int(item["funds"])
		if club_points >= 0:
			gets += "  (%d → %d)" % [club_points, club_points + int(item["funds"])]
		line.add_child(UiKit.label(gets, 18, UiTheme.GREEN, 700))
		for c: Node in line.find_children("*", "Control", true, false):
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(row)
	if s != null and s.club != null:
		var report := int(s.club_rules.points.get("scout_report", 60))
		var level := s.club.scout_upgrade_price(s.club_rules)
		var uses := "리그에서 쓰는 곳: 새 후보 보고서 %d · 스카우트 레벨 업 %s  ·  지금 구단 포인트 %d" % [report, str(level) if level > 0 else "최고 레벨", club_points]
		var note := UiKit.label(uses, 16, UiTheme.DIM, 500)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		parent.add_child(note)


## One product as a card on the shelf: its model (in the best grade he has, else standard), its
## name, what the grades add and what they cost.
func _card(family: Array, on: bool) -> Button:
	var first: Dictionary = family[0]
	var card := Button.new()
	card.custom_minimum_size = Vector2(0.0, 262.0)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.focus_mode = Control.FOCUS_NONE
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(1.0, 1.0, 1.0, 0.11 if state == "hover" else 0.05)
		if state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
		box.set_corner_radius_all(6)
		if on:
			box.set_border_width_all(3)
			box.border_color = UiTheme.BRAND
		card.add_theme_stylebox_override(state, box)
	card.pressed.connect(func() -> void:
		picked = str(first["base"])
		picked_grade = opening_grade(family)
		message = ""
		refresh())
	var box := UiKit.vbox(3)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 10.0
	box.offset_right = -10.0
	box.offset_top = 10.0
	box.offset_bottom = -10.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var shown := maxi(owned_grade(str(first["base_name"])), 0) if str(first["kind"]) == "장비" else 0
	box.add_child(_art_tile(family[shown], 140.0, false))
	box.add_child(UiKit.heading(str(first["base_name"]), 20))
	var top: Dictionary = family[mini(2, family.size() - 1)]
	box.add_child(UiKit.label("%s ~ %s" % [str(first["effect"]), str(top["effect"]).get_slice(" ", str(top["effect"]).get_slice_count(" ") - 1)], 16, UiTheme.GREEN, 600))
	var price := UiKit.hbox(6)
	box.add_child(price)
	price.add_child(GradeCoin.make("P", 22.0))
	price.add_child(UiKit.number("%d ~ %d" % [int(first["price"]), int(top["price"])], 22, UiTheme.ACCENT))
	if owned_grade(str(first["base_name"])) >= 0 and str(first["kind"]) == "장비":
		price.add_child(UiKit.spacer(0.0, 0.0, true))
		price.add_child(UiKit.badge(GRADES[owned_grade(str(first["base_name"]))], UiTheme.GREEN))
	for c: Node in box.find_children("*", "Control", true, false):
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return card


## The item's model on its turntable, over a fade of its kind's colour (on the shelf one frame
## is drawn: a shelf of them costs nothing once shown).
func _art_tile(item: Dictionary, height: float, faded: bool, turning: bool = false) -> Control:
	var tile := PanelContainer.new()
	tile.custom_minimum_size.y = height
	var colour: Color = KIND_COLOURS.get(str(item["kind"]), UiTheme.ACCENT)
	var back := StyleBoxFlat.new()
	# A dark showcase, the grade's colour along its foot.
	back.bg_color = Color(0.075, 0.08, 0.095, 0.95).lerp(colour.darkened(0.8), 0.25) if not faded else Color(0.12, 0.12, 0.13, 0.85)
	back.set_corner_radius_all(4)
	back.border_width_bottom = 3
	back.border_color = ProductStage.GRADE_RINGS[int(item.get("grade", 0))]
	tile.add_theme_stylebox_override("panel", back)
	var stage := ProductStage.make(height * 1.45, height, not turning)
	stage.show_item(model_of(item), int(item.get("grade", 0)))
	stage.modulate = Color(1.0, 1.0, 1.0, 1.0 if not faded else 0.4)
	tile.add_child(stage)
	return tile


## The product picked, large: the grades as tabs, the model turning, name, what it does, price,
## the points he has, the button.
func _detail(side: GlassPanel, chosen: Dictionary, _family: Array) -> void:
	var points := UiKit.hbox(8)
	side.body.add_child(points)
	points.add_child(UiKit.label("보유 포인트 (모든 모드 공통)", 18, UiTheme.DIM, 600))
	points.add_child(UiKit.spacer(0.0, 0.0, true))
	points.add_child(GradeCoin.make("P", 28.0))
	points.add_child(UiKit.number("%d" % Profile.points, 34, UiTheme.ACCENT))
	side.body.add_child(UiKit.rule())
	if chosen.is_empty():
		_guide(side)
		return
	var ids: Array = []
	var words: Array = []
	for item: Dictionary in _family:
		ids.append(str(int(item["grade"])))
		words.append(GRADES[int(item["grade"])])
	side.body.add_child(UiKit.segmented(ids, words, str(int(chosen["grade"])), func(id: String) -> void:
		picked_grade = int(id)
		message = ""
		refresh()))
	var why := problem(chosen)
	side.body.add_child(_art_tile(chosen, 300.0, false, true))
	var head := UiKit.hbox(10)
	side.body.add_child(head)
	head.add_child(UiKit.latin(GRADE_LATIN[int(chosen["grade"])], 20, ProductStage.GRADE_RINGS[int(chosen["grade"])], true))
	head.add_child(UiKit.latin(str({"장비": "GEAR", "훈련": "TRAINING", "구단": "CLUB"}[chosen["kind"]]), 18, UiTheme.DIM, true))
	side.body.add_child(UiKit.heading(str(chosen["name"]), 34))
	side.body.add_child(UiKit.label(str(chosen["effect"]), 24, UiTheme.GREEN, 700))
	# What it does for him: the grade he has to this one, and his rating before and after.
	var gain := gear_gain(chosen)
	if not gain.is_empty() and int(chosen["grade"]) != SIGNATURE:
		var had := owned_grade(str(chosen["base_name"]))
		var rating_name := str(chosen["effect"]).get_slice(" +", 0)
		var line := ""
		if had >= int(chosen["grade"]):
			line = ""
		elif roundi(gain[1]) <= roundi(gain[0]):
			line = "%s %d · 이미 최고치라 오르지 않습니다" % [rating_name, roundi(gain[0])]
		else:
			line = "%s%s %d → %d" % [("%s → %s · " % [GRADES[had], GRADES[int(chosen["grade"])]]) if had >= 0 else "", rating_name, roundi(gain[0]), roundi(gain[1])]
		if line != "":
			side.body.add_child(UiKit.label("이번 구매: " + line, 19, UiTheme.INK, 600))
	side.body.add_child(UiKit.spacer(0.0, 0.0, true))
	if why != "":
		side.body.add_child(UiKit.label(why, 18, UiTheme.RED if why.begins_with("포인트") else UiTheme.DIM, 600))
	if message != "":
		side.body.add_child(UiKit.label(message, 18, UiTheme.ACCENT, 600))
	# The button says who gets it.
	var to := receiver(side_of(chosen))
	var for_whom := ("%s 선수에게  ·  " % to if side_of(chosen) == &"player" else "%s 구단에  ·  " % to) if to != "" else ""
	var b := UiKit.button(for_whom + ("구매  ·  %d P" % int(chosen["price"]) if int(chosen["grade"]) != SIGNATURE else "받기"), func() -> void:
		message = buy(str(chosen["id"]))
		refresh(), "shopping-cart", "gold")
	b.add_theme_font_size_override("font_size", 26)
	b.disabled = why != ""
	side.body.add_child(b)
	# Gear for the career's player may be paid from his salary instead (CareerMoney).
	if str(chosen["id"]).begins_with("gear:") and int(chosen["grade"]) != SIGNATURE and CareerSession.career_season != null and CareerSession.career != null:
		var with_money := problem(chosen, true)
		var m := UiKit.button("%s 선수의 보유 금액으로  ·  %s 원" % [to, FreeAgency.money(money_price(chosen))], func() -> void:
			message = buy(str(chosen["id"]), true)
			refresh(), "coins", "button")
		m.add_theme_font_size_override("font_size", 20)
		m.disabled = with_money != ""
		side.body.add_child(m)
		side.body.add_child(UiKit.label("보유 금액 %s 원%s" % [FreeAgency.money(CareerSession.career.money), "" if with_money == "" else "  ·  " + with_money], 15, UiTheme.DIM, 500))


## Before anything is picked: how points are earned, the day's goals as they stand, and what is
## owned already.
func _guide(side: GlassPanel) -> void:
	side.body.add_child(UiKit.caption("포인트 얻는 법"))
	side.body.add_child(UiKit.label("경기 완료 +%d P · 승리 +%d P" % [Profile.GAME_POINTS, Profile.WIN_POINTS], 18, UiTheme.INK, 600))
	side.body.add_child(UiKit.label("어려운 난이도일수록 더 받고, 오늘의 목표와 업적에서도 받습니다", 15, UiTheme.DIM, 500))
	side.body.add_child(UiKit.rule())
	side.body.add_child(UiKit.caption("오늘의 목표"))
	for g: Array in Profile.goals_today():
		var met := Profile.met.has(str(g[0]))
		var have := mini(int(Profile.today.get(str(g[2]), 0)), int(g[3]))
		var row := UiKit.hbox(8)
		side.body.add_child(row)
		var words := UiKit.label(str(g[1]), 18, UiTheme.GREEN if met else UiTheme.INK, 600)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(words)
		row.add_child(UiKit.label("완료" if met else "%d/%d" % [have, int(g[3])], 16, UiTheme.GREEN if met else UiTheme.DIM, 600))
		row.add_child(UiKit.number("+%d" % int(g[4]), 18, UiTheme.ACCENT))
	side.body.add_child(UiKit.rule())
	# His gear (this save's player), apart from the profile's purchases over every save (they
	# were one list, so gear bought for another save's player showed as his: the design review,
	# 2026-12-01).
	var c := CareerSession.career
	if side_shown() == &"player" and c != null:
		side.body.add_child(UiKit.caption("%s 선수의 장비" % receiver(&"player")))
		if c.gear.is_empty():
			side.body.add_child(UiKit.label("아직 없습니다. 왼쪽에서 골라 보세요", 16, UiTheme.DIM, 500))
		for name: String in c.gear:
			side.body.add_child(UiKit.label(name, 17, UiTheme.INK, 600))
		side.body.add_child(UiKit.rule())
	side.body.add_child(UiKit.caption("구매 이력 (모든 저장)"))
	var any := false
	for item: Dictionary in items():
		var n := int(Profile.owned.get(str(item["id"]), 0))
		if n > 0:
			any = true
			side.body.add_child(UiKit.label("%s  ×%d" % [str(item["name"]), n], 17, UiTheme.DIM, 500))
	if not any:
		side.body.add_child(UiKit.label("아직 없습니다", 16, UiTheme.DIM, 500))
