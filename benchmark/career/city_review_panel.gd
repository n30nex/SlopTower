extends VBoxContainer
## Book reviews from the selected Bay and track the visit from Tower management.
const UI = preload("res://panel.gd")
const Journey = preload("res://career/journey_details.gd")

signal booking_requested(unit: int)
signal cancellation_requested
signal room_requested(unit: int)
signal traveler_requested(person: int)

const TITLES := {"idle":"City inspection","booked":"Inspection booked","outbound":"Traveling to the review",
	"onsite":"Inspection on site","returning":"Returning to the lobby","passed":"Inspection passed","denied":"Inspection denied"}

var heading: Label
var details: Label
var book_button: Button
var room_button: Button
var follow_button: Button
var management := false
var target := -1
var person := -1
var selected := -1
var cancel_booking := false

func setup(ui: UI, for_management := false):
	management = for_management
	name = "CityReview" if not management else "CityReviewManagement"
	add_theme_constant_override("separation",5)
	heading = ui.label(self,"City inspection",17,UI.MINT)
	details = ui.label(self,"",16,UI.MUTED)
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := ui.row(self,6)
	book_button = ui.button(actions,"Book city inspection",book_or_cancel)
	room_button = ui.button(actions,"Show room",func(): room_requested.emit(target))
	follow_button = ui.button(actions,"Follow inspector",func(): traveler_requested.emit(person))
	for button in [book_button,room_button,follow_button]:
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_button.tooltip_text = "Open the room named on the inspection."
	follow_button.tooltip_text = "Track the assigned inspector through the building."
	hide()

func book_or_cancel():
	if not book_button.is_visible_in_tree() or book_button.disabled: return
	if cancel_booking: cancellation_requested.emit()
	else: booking_requested.emit(selected)

func refresh(h, unit: int):
	selected = unit
	var visit: Dictionary = h.civic.status(h,unit)
	target = int(visit.target)
	person = int(visit.person)
	var state: String = visit.state
	var original_room: bool = target>=0 and target<h.rooms.size() and h.rooms[target]==visit.target_kind
	var this_room := unit>=0 and target==unit and original_room
	var can_book: bool = not management and unit>=0 and visit.can_book
	cancel_booking = not management and this_room and visit.can_cancel
	visible = (h.layout.street_ready(h) if management else this_room or can_book)
	if not visible: return
	var show_visit := target>=0 and (management or this_room) and state!="idle"
	heading.text = TITLES.get(state,"City inspection") if show_visit else "City inspection"
	heading.add_theme_color_override("font_color",UI.AMBER if show_visit and state=="denied" else UI.MINT)
	var moving := can_book and state=="booked" and target>=0 and not this_room
	book_button.visible = can_book or cancel_booking
	book_button.text = "Cancel booking" if cancel_booking else ("Move booking here" if moving else "Book city inspection")
	book_button.tooltip_text = "Withdraw this visit before the tower opens." if cancel_booking else "Book today's review of this occupied room."
	room_button.visible = management and show_visit and original_room
	follow_button.visible = show_visit and h.phase>=0 and person>=0 and person<h.current_unit.size()
	book_button.get_parent().visible = book_button.visible or room_button.visible or follow_button.visible
	if show_visit:
		details.text = Journey.city_review(h,visit)
		if state=="passed" or state=="denied":
			if h.phase<0 and int(visit.last_day)>0:
				details.text += "\nDay %d grant posted  %s" % [int(visit.last_day),h.money(int(visit.last_grant))]
			elif state=="passed":
				details.text += "\n%s grant due at the daily close." % h.money(int(visit.grant))
	elif management:
		details.text = "Select an occupied upstairs office or apartment at dawn to book a city visit."
	else:
		details.text = "Reach the room by %s and return by %s. A service score of %d/100 earns the tower a one-time %s grant." % [
			Journey.time_of_day(int(visit.visit_by)),Journey.time_of_day(int(visit.return_by)),int(visit.minimum_score),h.money(int(visit.grant))]
		if moving: details.text = ("Currently booked for %s.\n" % Journey.unit_name(h,target))+details.text
