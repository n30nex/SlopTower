extends VBoxContainer
## One below-street bay, with counts from its actual entrance and a live visitor roster.
signal traveler_chosen(person_id: int)
signal passage_requested
var description: Label
var activity: Label
var finances: Label
var visitors := HBoxContainer.new()
var occupants := OptionButton.new()
var follow := Button.new()
var passage: Button
var selected_unit := -1

func setup(ui):
	name = "BasementQuery"
	add_theme_constant_override("separation",9)
	description = ui.label(self,"",17,ui.MINT)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	activity = ui.label(self,"",16)
	activity.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	finances = ui.label(self,"",16,ui.MUTED)
	finances.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	passage = ui.button(self,"Open passage",func(): passage_requested.emit())
	add_child(visitors)
	visitors.add_theme_constant_override("separation",6)
	occupants.name = "ConcourseOccupants"
	occupants.fit_to_longest_item = false
	occupants.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	occupants.tooltip_text = "Visitors on the way to or from this facility"
	visitors.add_child(occupants)
	follow.name = "FollowConcourseVisitor"
	follow.text = "Follow"
	visitors.add_child(follow)
	follow.pressed.connect(func(): if occupants.selected >= 0: traveler_chosen.emit(occupants.get_selected_id()))
	hide()

func refresh(h, cell: Vector2i):
	var depth := -cell.y
	if depth < 1: return
	var site = h.substructure
	var facility: Dictionary = site.facility_at(depth,cell.x)
	var dug: bool = site.left[depth] <= cell.x and cell.x < site.right[depth]
	activity.visible = not facility.is_empty()
	finances.visible = not facility.is_empty()
	visitors.hide()
	passage.visible = facility.get("kind","") == "Access passage"
	if facility.is_empty():
		selected_unit = -1
		occupants.clear()
		description.text = "Excavated floor. Choose an underground facility to occupy these tiles." if dug else "Undisturbed ground. Drag Excavate beneath supported floor to open a basement."
		return
	var stats: Dictionary = h.concourse.facility_status(h,facility.id)
	var connected: bool = stats.get("connected",site.connected(depth))
	if facility.kind == "Access passage":
		description.text = "Passage %s · %s" % ["open" if facility.open else "closed","connected to the street" if connected else "no route to the street"]
		passage.text = "Close passage" if facility.open else "Reopen passage"
		passage.disabled = h.phase >= 0
		activity.text = "Access changes during planning." if h.phase >= 0 else "This passage provides the public route between levels."
		finances.text = "Underground upkeep  %s/day" % h.money(site.daily_upkeep())
	else:
		description.text = "Street connection available" if connected else "No route to the street"
		activity.text = "Entries  %d     Upstairs visits  %d\nRound trips  %d     Missed  %d" % [stats.get("arrivals",0),stats.get("visits",0),stats.get("returns",0),stats.get("missed",0)]
		if facility.kind == "Parking garage":
			activity.text += "\nParking spaces  %d / %d in use" % [stats.get("parked",0),stats.get("capacity",0)]
		finances.text = "%s  %s\nUnderground upkeep  %s/day" % ["Parking fees" if facility.kind == "Parking garage" else "Rail receipts",h.money(stats.get("fees",0)),h.money(site.daily_upkeep())]
	var people: Array = h.concourse.people_at(cell.y,facility.column)
	var same: bool = selected_unit == facility.id and occupants.item_count == people.size()
	if same:
		for index in people.size():
			if occupants.get_item_id(index) != people[index]:
				same = false
				break
	if not same:
		var previous := occupants.get_selected_id()
		occupants.clear()
		for person: int in people: occupants.add_item("%s %03d" % [h.person_role(person),person+1],person)
		var kept := occupants.get_item_index(previous) if previous >= 0 else -1
		if kept >= 0: occupants.select(kept)
	selected_unit = facility.id
	visitors.visible = not people.is_empty()
