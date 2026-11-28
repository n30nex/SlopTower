extends RefCounted
const House = preload("res://career/station_house.gd")
const Saves = preload("res://career/saves.gd")
var errors: Array[String] = []

func expect(check: bool, what: String):
	if not check: errors.append(what)

func run() -> Array:
	var h := House.new()
	var cash: int = h.cash
	expect(h.credit.draw(h) and h.credit.draw(h) and not h.credit.draw(h) and h.cash == cash+20000,
		"Construction credit issues cash up to the current rating limit")
	expect(h.credit.repay(h) and h.credit.principal == 10000 and h.credit.interest() == 100,"Principal payments reduce daily interest")
	var saved = Saves.restore(JSON.parse_string(JSON.stringify(Saves.snapshot(h))))
	expect(saved != null and saved.credit.principal == h.credit.principal and saved.cash == h.cash,"Debt and borrowed cash survive a shared save")
	var before: int = h.cash
	h.start_day()
	expect(not h.credit.repay(h) and not h.credit.draw(h),"No changes to financing during an open day")
	while h.phase >= 0: h.tick()
	var baseline := House.new()
	baseline.start_day()
	while baseline.phase >= 0: baseline.tick()
	expect(h.receipt.interest == 100 and h.receipt.upkeep == baseline.receipt.upkeep+100 and h.receipt.net == baseline.receipt.net-100 and h.cash == before+h.receipt.net,
		"Only interest appears in daily expenses and cash settles exactly once")
	h.cash = 9999
	expect(not h.credit.repay(h) and h.credit.principal == 10000,"Unfunded repayment leaves the balance intact")
	h.cash = 10000
	expect(h.credit.repay(h) and h.cash == 0 and h.credit.interest() == 0,"Fully retiring principal removes the next charge")
	var invalid: Dictionary = Saves.snapshot(h)
	invalid.debt = -10000
	expect(Saves.restore(invalid) == null,"Malformed debt is rejected")
	h.set_mode("creative")
	expect(not h.credit.can_draw(h),"Creative building does not require borrowing")
	return errors
