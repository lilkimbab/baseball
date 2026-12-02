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
## A grade was just picked: the showcase goes in close on it for a moment (a bat's barrel).
static var glance := false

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
			return "업적 '%s' 달성 시 획득 · %s" % [source.name, source.about] if source != null else "업적 보상"
		if id.begins_with("club") and int(Profile.owned.get(id, 0)) > 0:
			return "수령 완료"
	if id.begins_with("club"):
		if LeagueSession.season == null or LeagueSession.season.club == null:
			return "리그 진행 중에만 구매 가능"
		return _short_of(int(item["price"]))
	var c := CareerSession.career
	if CareerSession.career_season == null or c == null:
		return "커리어 진행 중에만 구매 가능"
	var pitching := str(item.get("field", "")) == "pitching"
	if pitching != c.is_pitcher():
		return "투수 전용" if pitching else "타자 전용"
	if id.begins_with("gear:") and owned_grade(str(item["base_name"])) >= int(item["grade"]):
		return "보유 중" if owned_grade(str(item["base_name"])) == int(item["grade"]) else "상위 등급 보유 중"
	if with_money:
		if not id.begins_with("gear:"):
			return "선수 자금 구매: 장비만"
		if CareerSession.career_season.season.school:
			return "프로 입단 후 선수 자금 구매 가능"
		var short := money_price(item) - c.money
		return "선수 자금 %s 원 부족" % FreeAgency.money(short) if short > 0 else ""
	return _short_of(int(item["price"]))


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
			return _short_of(int(item["price"]))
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
		return ("%s 수령 완료" if int(item["grade"]) == SIGNATURE else "%s 구매 완료") % item["name"]
	return "상품 정보 없음"


## "" when the points cover a price; else how many are missing (text.md, 2026-12-02: "포인트
## 부족" did not say by how much).
static func _short_of(price: int) -> String:
	return "%s P 부족" % points_text(price - Profile.points) if Profile.points < price else ""


## Points as written: 1,000.
static func points_text(n: int) -> String:
	var digits := str(absi(n))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if n < 0 else "") + digits + out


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

## Which side of the shop is open: what is bought for the career's player (&"player": gear and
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
	if str(item["kind"]) == "훈련":
		return "training_" + str(item.get("field", "batting"))
	return str(MODELS.get(str(item.get("base_name", item["name"])), "coins" if str(item["kind"]) == "구단" else "light_bat"))


## The store (the design review's proposal, chosen 2026-12-02, after looking at how sports games
## lay theirs out: The Show's equipment, 2K's shop, Gran Turismo's tuning shop): a catalogue on a
## matte showroom. The products down the left with a picture, what each would do for him now and
## its price, so two can be weighed without opening either; the one picked large in the middle,
## no turntable, lit from behind in its grade's colour, the grades as finish samples under it; his
## rating before and after as a bar, the price and the buttons; the day's goals and how points
## come at the foot of the list.
func build() -> void:
	_build_catalogue()


# --- The catalogue ---


func _build_catalogue() -> void:
	ArtLook.ground(self, &"matte")
	var side_now := side_shown()
	var families: Dictionary = {}
	for item: Dictionary in items():
		if side_of(item) != side_now:
			continue
		var c := CareerSession.career
		if side_now == &"player" and c != null and (str(item.get("field", "")) == "pitching") != c.is_pitcher():
			continue
		if not families.has(item["base"]):
			families[item["base"]] = []
		(families[item["base"]] as Array).append(item)
	if not families.has(picked) and not families.is_empty():
		picked = str(families.keys()[0])
		picked_grade = opening_grade(families[picked])
	var row := UiKit.hbox(28)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(row)
	# The list.
	var left := UiKit.vbox(6)
	left.custom_minimum_size.x = 560.0
	row.add_child(left)
	var mine := receiver(&"player")
	var ours := receiver(&"club")
	# The two sides by the mode each goes to, and whom (the user, 2026-12-02: "my player" and "my
	# club" read oddly).
	left.add_child(UiKit.segmented(["player", "club"], ["커리어" + (" · " + mine if mine != "" else ""), "리그" + (" · " + ours if ours != "" else "")], String(side_now), func(id: String) -> void:
		destination = StringName(id)
		picked = ""
		picked_grade = 0
		message = ""
		refresh()))
	var who := mine if side_now == &"player" else ours
	if who == "":
		left.add_child(UiKit.label("진행 중인 커리어 없음" if side_now == &"player" else "진행 중인 리그 없음", 16, UiTheme.DIM, 600))
	left.add_child(UiKit.spacer(0.0, 6.0))
	var scroll := UiKit.scroll()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(scroll)
	var rows := UiKit.vbox(0)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	# Each product once, at the grade it opens at — the one picked at the grade chosen on the
	# right, so its row, the price and what it is bought for name the same grade (the row had
	# kept the opening grade's price: ui.md, 2026-12-02). The club's funds too: one product, its
	# grades chosen in one place, under the product, as the gear's are.
	for base: String in families:
		var family: Array = families[base]
		var shown: Dictionary = family[clampi(picked_grade, 0, family.size() - 1)] if base == picked else family[opening_grade(family)]
		rows.add_child(_catalogue_row(shown, family, base == picked, str(shown["base_name"])))
	# The product.
	var right := UiKit.vbox(10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right)
	if not families.has(picked):
		return
	var family: Array = families[picked]
	var chosen: Dictionary = family[clampi(picked_grade, 0, family.size() - 1)]
	# (At the stage's own proportions: wider, a bat ran off the top.)
	var holder := AspectRatioContainer.new()
	holder.ratio = 1.45
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(holder)
	var stage := ProductStage.make(0.0, 0.0)
	stage.make_showcase()
	stage.pull_back(1.12)
	stage.show_item(model_of(chosen), int(chosen.get("grade", 0)))
	holder.add_child(stage)
	if glance and model_of(chosen).ends_with("bat"):
		stage.glance_close()
	glance = false
	# The finishes.
	var samples := UiKit.hbox(10)
	samples.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(samples)
	for item: Dictionary in family:
		var grade := int(item["grade"])
		samples.add_child(_finish_sample(grade, grade == int(chosen["grade"]), owned_grade(str(item.get("base_name", ""))) == grade and str(item["kind"]) == "장비"))
	right.add_child(UiKit.spacer(0.0, 8.0))
	# What it is, what it changes, the price and the way to buy it.
	var foot := UiKit.hbox(24)
	right.add_child(foot)
	var words := UiKit.vbox(2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(words)
	var tag := UiKit.hbox(10)
	words.add_child(tag)
	tag.add_child(UiKit.latin(GRADE_LATIN[int(chosen["grade"])], 18, ProductStage.GRADE_RINGS[int(chosen["grade"])], true))
	tag.add_child(UiKit.latin(str({"장비": "GEAR", "훈련": "TRAINING", "구단": "CLUB"}[chosen["kind"]]), 16, UiTheme.DIM, true))
	words.add_child(UiKit.heading(str(chosen["name"]), 38))
	var gain := gear_gain(chosen)
	if str(chosen["kind"]) == "구단":
		# What is given and what comes for it, on one line (ui.md: "points used → the club's points").
		var trade := UiKit.hbox(14)
		words.add_child(trade)
		if int(chosen["grade"]) != SIGNATURE:
			trade.add_child(UiKit.number("%d P" % int(chosen["price"]), 30, UiTheme.INK))
			trade.add_child(UiKit.label("사용", 20, UiTheme.DIM, 600))
			trade.add_child(UiKit.label("→", 24, UiTheme.DIM, 600))
		trade.add_child(UiKit.label("구단 포인트", 24, UiTheme.INK, 700))
		trade.add_child(UiKit.number("+%d" % int(chosen["funds"]), 34, UiTheme.GREEN))
		var s := LeagueSession.season
		if s != null and s.club != null:
			words.add_child(UiKit.label("%d → %d" % [s.club.points, s.club.points + int(chosen["funds"])], 18, UiTheme.DIM, 600))
	elif not gain.is_empty() and owned_grade(str(chosen["base_name"])) < int(chosen["grade"]):
		words.add_child(_gain_bar(str(chosen["effect"]).get_slice(" +", 0), float(gain[0]), float(gain[1])))
	else:
		words.add_child(UiKit.label(_change_line(chosen), 22, UiTheme.GREEN, 700))
	var why := problem(chosen)
	if why != "" or message != "":
		words.add_child(UiKit.label(message if message != "" else why, 17, UiTheme.ACCENT if message != "" else (UiTheme.RED if why.ends_with("부족") else UiTheme.DIM), 600))
	var buy_box := UiKit.vbox(6)
	buy_box.size_flags_vertical = Control.SIZE_SHRINK_END
	foot.add_child(buy_box)
	var price := UiKit.hbox(8)
	price.alignment = BoxContainer.ALIGNMENT_END
	buy_box.add_child(price)
	if int(chosen["grade"]) != SIGNATURE:
		price.add_child(GradeCoin.make("P", 34.0))
		price.add_child(UiKit.number("%d" % int(chosen["price"]), 46, UiTheme.ACCENT))
		price.add_child(UiKit.label("보유 %s P" % points_text(Profile.points), 16, UiTheme.DIM, 600))
	else:
		price.add_child(UiKit.label("업적 보상", 22, UiTheme.ACCENT, 700))
	# The way to buy it: a light, matte price tag (the gold is the price's own), and beside it who
	# gets it (ui.md, 2026-12-02).
	var b := TicketButton.make("구매" if int(chosen["grade"]) != SIGNATURE else "보상 받기", func() -> void:
		message = buy(str(chosen["id"]))
		refresh(), 320.0, "shopping-cart")
	b.disabled = why != ""
	buy_box.add_child(b)
	var to := receiver(side_now)
	if to != "":
		var who_line := UiKit.label(("적용 선수 · %s" if side_now == &"player" else "적립 구단 · %s") % to, 16, UiTheme.DIM, 500)
		who_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		buy_box.add_child(who_line)
	# Gear for the career's player may be paid from his own money instead (CareerMoney).
	if str(chosen["id"]).begins_with("gear:") and int(chosen["grade"]) != SIGNATURE and CareerSession.career_season != null and CareerSession.career != null:
		var with_money := problem(chosen, true)
		var m := UiKit.button("선수 자금으로 구매 · %s 원" % FreeAgency.money(money_price(chosen)), func() -> void:
			message = buy(str(chosen["id"]), true)
			refresh(), "coins", "button", 320.0)
		m.disabled = with_money != ""
		m.tooltip_text = with_money
		buy_box.add_child(m)
	_goals_strip(left)


## His rating now and after the purchase, as a bar (0-99) with the gain in green.
func _gain_bar(rating_name: String, before: float, after: float) -> Control:
	var box := UiKit.vbox(4)
	var top := UiKit.hbox(10)
	box.add_child(top)
	top.add_child(UiKit.label(rating_name, 20, UiTheme.INK, 700))
	var numbers := UiKit.label("%d → %d" % [roundi(before), roundi(after)] if roundi(after) > roundi(before) else _no_change(before), 20, UiTheme.GREEN, 700)
	top.add_child(numbers)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(420.0, 10.0)
	box.add_child(bar)
	bar.draw.connect(func() -> void:
		var w := bar.size.x
		bar.draw_rect(Rect2(0.0, 0.0, w, 10.0), Color(1, 1, 1, 0.1))
		bar.draw_rect(Rect2(0.0, 0.0, w * clampf(after / 99.0, 0.0, 1.0), 10.0), UiTheme.GREEN)
		bar.draw_rect(Rect2(0.0, 0.0, w * clampf(before / 99.0, 0.0, 1.0), 10.0), UiTheme.rating_color(before)))
	return box


## The day's goals and how points come, at the foot of the list.
func _goals_strip(parent: Control) -> void:
	parent.add_child(UiKit.rule())
	var head := UiKit.hbox(10)
	parent.add_child(head)
	head.add_child(UiKit.label("오늘의 목표", 16, UiTheme.DIM, 700))
	var earn := UiKit.label("경기 기본 %d P · 승리 시 %d P 추가" % [Profile.GAME_POINTS, Profile.WIN_POINTS], 15, UiTheme.DIM, 600)
	earn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	earn.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(earn)
	for g: Array in Profile.goals_today():
		var met := Profile.met.has(str(g[0]))
		var have := mini(int(Profile.today.get(str(g[2]), 0)), int(g[3]))
		var line := UiKit.hbox(8)
		parent.add_child(line)
		var words := UiKit.label(str(g[1]), 16, UiTheme.GREEN if met else UiTheme.INK, 600)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(words)
		# (Paid when the game ends: "받음", not a reward still to be taken — text.md.)
		line.add_child(UiKit.label("받음" if met else "%d/%d" % [have, int(g[3])], 15, UiTheme.GREEN if met else UiTheme.DIM, 600))
		line.add_child(UiKit.number("%d P" % int(g[4]), 16, UiTheme.ACCENT))


## A rating shown the same after the purchase: at its ceiling, or a rise too small to show (the
## shown rating rounds it away) — "최대치" had been said of both (text.md, 2026-12-02).
static func _no_change(before: float) -> String:
	return "%d (최대치)" % roundi(before) if roundi(before) >= 99 else "%d · 소폭 상승" % roundi(before)


## What buying it does, in one line: his rating before and after for gear (held at 99), the
## growth points for training, the club's points for the funds.
func _change_line(item: Dictionary) -> String:
	var gain := gear_gain(item)
	if not gain.is_empty():
		var rating_name := str(item["effect"]).get_slice(" +", 0)
		if owned_grade(str(item["base_name"])) >= int(item["grade"]):
			return "%s · 보유 중" % str(item["effect"])
		if roundi(gain[1]) <= roundi(gain[0]):
			return "%s %s" % [rating_name, _no_change(gain[0])]
		return "%s %d → %d" % [rating_name, roundi(gain[0]), roundi(gain[1])]
	if str(item["kind"]) == "구단":
		var s := LeagueSession.season
		if s != null and s.club != null:
			return "구단 포인트 %d → %d" % [s.club.points, s.club.points + int(item["funds"])]
	return str(item["effect"])


## A product on the list: its name and grade, what it would do for him now, its price; the one
## picked lit with the shop's colour along its edge. No plate: rows parted by a hairline.
func _catalogue_row(item: Dictionary, family: Array, on: bool, title: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0.0, 80.0)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		# (The one picked in a neutral light, its edge white: the shop's colour, the grades' and
		# the price's gold had all been on the list at once — ui.md, 2026-12-02.)
		box.bg_color = Color(1, 1, 1, 0.09) if on else Color(1, 1, 1, 0.05 if state.begins_with("hover") else 0.0)
		box.border_width_bottom = 1
		box.border_color = Color(1, 1, 1, 0.08)
		if on:
			box.border_width_left = 4
			box.border_color = Color(1, 1, 1, 0.9)
		if state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
			box.border_width_left = 0
			box.border_width_bottom = 0
		b.add_theme_stylebox_override(state, box)
	var grade := int(item["grade"])
	b.pressed.connect(func() -> void:
		# (Picked again, it keeps the grade chosen.)
		if picked != str(item["base"]):
			picked_grade = opening_grade(family)
		picked = str(item["base"])
		message = ""
		refresh())
	var line := UiKit.hbox(12)
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12.0
	line.offset_right = -14.0
	b.add_child(line)
	# Its picture (one still frame).
	var thumb := ProductStage.make(92.0, 64.0, true)
	thumb.make_showcase()
	thumb.show_item(model_of(item), grade)
	thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(thumb)
	var words := UiKit.vbox(0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(words)
	var top := UiKit.hbox(8)
	words.add_child(top)
	top.add_child(UiKit.heading(title, 21))
	var had := owned_grade(str(item.get("base_name", ""))) if str(item["kind"]) == "장비" else -1
	if had >= 0:
		top.add_child(UiKit.label("%s 보유" % GRADES[had], 13, UiTheme.DIM, 600))
	words.add_child(UiKit.label(_change_line(item), 16, UiTheme.GREEN, 600))
	# The grade this row's price is for, over the price.
	var price_col := UiKit.vbox(-2)
	price_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(price_col)
	var grade_tag := UiKit.latin(GRADE_LATIN[grade], 12, UiTheme.DIM, true)
	grade_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	price_col.add_child(grade_tag)
	var price := UiKit.hbox(6)
	price.alignment = BoxContainer.ALIGNMENT_END
	price_col.add_child(price)
	if grade != SIGNATURE:
		price.add_child(GradeCoin.make("P", 20.0))
		price.add_child(UiKit.number("%d" % int(item["price"]), 24, UiTheme.ACCENT if Profile.points >= int(item["price"]) else UiTheme.DIM))
	else:
		price.add_child(UiKit.label("업적 보상", 15, UiTheme.DIM, 600))
	for n: Node in line.find_children("*", "Control", true, false):
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## A grade as a finish sample under the product: a swatch of its ring colour and its name;
## the one shown ringed, the one he has marked.
func _finish_sample(grade: int, on: bool, held: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(150.0, 58.0)
	var colour: Color = ProductStage.GRADE_RINGS[grade]
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(colour, 0.22 if on else (0.12 if state.begins_with("hover") else 0.06))
		box.set_corner_radius_all(4)
		box.set_border_width_all(2 if on else 1)
		box.border_color = Color(colour, 1.0 if on else 0.35)
		if state == "focus":
			box.bg_color = Color(0, 0, 0, 0)
			box.set_border_width_all(0)
		b.add_theme_stylebox_override(state, box)
	b.pressed.connect(func() -> void:
		glance = picked_grade != grade
		picked_grade = grade
		message = ""
		refresh())
	var words := UiKit.vbox(-2)
	words.set_anchors_preset(Control.PRESET_FULL_RECT)
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(words)
	var latin := UiKit.latin(GRADE_LATIN[grade], 17, colour if on else Color(colour, 0.8), true)
	latin.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_child(latin)
	var name := UiKit.label(GRADES[grade] + ("  · 보유" if held else ""), 13, UiTheme.INK if on else UiTheme.DIM, 600)
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_child(name)
	for n: Node in words.find_children("*", "Control", true, false):
		(n as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b
