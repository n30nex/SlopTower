extends VBoxContainer
signal traveler_chosen(person_id: int)
const UI = preload("res://panel.gd")

var assessment := Label.new()
var roster_row := HBoxContainer.new()
var roster := OptionButton.new()
var follow := Button.new()
var personal := Label.new()
var current_house
var current_unit := -1
var current_day := -1

func _init():
	name = "TenantQuery"
	add_theme_constant_override("separation",5)
	assessment.name = "RoomEvaluation"
	assessment.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	assessment.add_theme_font_size_override("font_size",16)
	add_child(assessment)
	add_child(roster_row)
	roster_row.add_theme_constant_override("separation",6)
	roster.name = "Occupants"
	roster.fit_to_longest_item = false
	roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster.custom_minimum_size.y = 34
	roster.add_theme_font_size_override("font_size",15)
	roster.tooltip_text = "People assigned to this room during the open day"
	roster_row.add_child(roster)
	roster.item_selected.connect(func(_index: int): update_person())
	follow.name = "FollowOccupant"
	follow.text = "Follow"
	follow.tooltip_text = "Locate this person and follow each leg of the trip"
	follow.custom_minimum_size = Vector2(76,34)
	follow.add_theme_font_size_override("font_size",15)
	roster_row.add_child(follow)
	follow.pressed.connect(func(): if roster.selected>=0: traveler_chosen.emit(roster.get_selected_id()))
	personal.name = "ShiftRecord"
	personal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	personal.add_theme_font_size_override("font_size",14)
	personal.mouse_filter = Control.MOUSE_FILTER_PASS
	personal.tooltip_text = "Shift stress rises one point per second waiting for a lift. A missed trip adds 60 points. Half the tenants at 60 or more costs one lease renewal."
	add_child(personal)

func refresh(h, unit: int):
	var report: Dictionary = h.tenant_query.evaluation(h,unit)
	var people: Array = h.tenant_query.occupants(h,unit)
	visible = not report.is_empty() or not people.is_empty()
	if not visible: return
	assessment.visible = not report.is_empty()
	if not report.is_empty():
		if report.observed:
			var period := "Service now" if report.current else "Last service"
			assessment.text = "%s %d/100 · %s" % [period,report.score,report.reason]
			if report.current and report.attempts>0:
				assessment.text += "\n%d s p95 wait" % report.p95_s
				if report.people>0:
					assessment.text += " · %d/%d high stress" % [report.high,report.people]
					if h.rooms[unit] in ["Office","Apartment"] and report.high*2>=report.people:
						assessment.text += " · 1 renewal at risk"
		else:
			assessment.text = "Service evaluation follows the first trips."
		if h.phase<0 and h.rooms[unit] in ["Office","Apartment"]:
			var rent_band: int = h.rent[unit]
			var possible := roundi(h.occupancy[unit]*h.ROOMS[h.rooms[unit]][2]*h.RATE[rent_band])
			var terms: String = ["Value rent adds 14 service points","Standard rent","Premium rent costs 14 service points"][rent_band]
			var forecast := "%s · $%d/day at current occupancy before service losses" % [terms,possible]
			assessment.text = assessment.text+"\n"+forecast if report.observed else forecast
		assessment.add_theme_color_override("font_color",UI.MINT if report.observed else UI.MUTED)
	var changed: bool = current_house!=h or current_unit!=unit or current_day!=h.day
	current_house = h
	current_unit = unit
	current_day = h.day
	if changed or roster.item_count!=people.size():
		var keep := roster.get_selected_id() if not changed else -1
		roster.clear()
		for person_id: int in people:
			roster.add_item("%s %03d" % [h.person_role(person_id),person_id+1],person_id)
		if keep>=0 and roster.get_item_index(keep)>=0: roster.select(roster.get_item_index(keep))
	roster_row.visible = not people.is_empty()
	personal.visible = roster_row.visible
	if personal.visible: update_person()

func update_person():
	if current_house==null or roster.selected<0: return
	var record: Dictionary = current_house.tenant_query.person(current_house,roster.get_selected_id())
	if record.is_empty(): return
	var level: String = current_house.tenant_query.stress_name(record.stress)
	personal.text = "%s stress %d/100 · %d s queued · %d missed" % [level,record.stress,record.wait_s,record.missed]
	personal.add_theme_color_override("font_color",UI.AMBER if record.stress>=60 else UI.MUTED)
