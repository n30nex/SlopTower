extends VBoxContainer
## A preview can survive a clock refresh. Only confirming it changes a hall's bill.
const UI = preload("res://panel.gd")

signal booking_requested(program: int)

var program_picker := OptionButton.new()
var book_button: Button
var demand_label: Label
var booking_terms: Label
var live_result: Label
var last_result: Label
var station
var hall := -1
var bill := -1
var preview := -1
var quote_day := -1

func setup(ui: UI):
	name = "MusicHallProgram"
	add_theme_constant_override("separation",5)
	ui.label(self,"Tonight’s program",17,UI.MINT)
	program_picker.name = "ProgramPicker"
	program_picker.accessibility_name = "Preview a Music Hall program"
	program_picker.focus_mode = Control.FOCUS_ALL
	program_picker.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	program_picker.add_theme_font_size_override("font_size",17)
	program_picker.get_popup().add_theme_font_size_override("font_size",17)
	program_picker.custom_minimum_size.y = 37
	program_picker.add_theme_stylebox_override("normal",ui.skin(Color("#23363c"),UI.LINE))
	program_picker.add_theme_stylebox_override("hover",ui.skin(Color("#39514f"),UI.MINT))
	add_child(program_picker)
	program_picker.item_selected.connect(choose_preview)
	demand_label = wrapping_label(ui,UI.WHITE)
	booking_terms = wrapping_label(ui,UI.MUTED)
	book_button = ui.button(self,"Confirm booking",confirm_booking)
	book_button.name = "ConfirmProgram"
	book_button.focus_mode = Control.FOCUS_ALL
	program_picker.focus_next = program_picker.get_path_to(book_button)
	book_button.focus_previous = book_button.get_path_to(program_picker)
	live_result = wrapping_label(ui,UI.MINT)
	last_result = wrapping_label(ui,UI.MUTED)
	ui.rule(self)
	hide()

func wrapping_label(ui: UI, color: Color) -> Label:
	var line := ui.label(self,"",16,color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return line

func choose_preview(index: int):
	if not visible or station == null or station.phase >= 0: return
	preview = program_picker.get_item_id(index)
	refresh(station,hall)

func confirm_booking():
	if visible and not book_button.disabled:
		booking_requested.emit(preview)

func refresh(h, unit: int) -> Dictionary:
	visible = unit >= 0 and h.rooms[unit] == "Music Hall"
	if not visible:
		station = null
		hall = -1
		return {}
	var status: Dictionary = h.venues.program_status(h,unit)
	var planning: bool = h.phase < 0
	if h != station or hall != unit or quote_day != h.day or bill != status.id or not planning:
		preview = status.id
	station = h
	hall = unit
	bill = status.id
	quote_day = h.day
	var options: Array = h.venues.program_options(h,unit)
	var candidate: Dictionary
	for option: Dictionary in options:
		if program_picker.get_item_index(option.id) < 0:
			program_picker.add_item(option.title,option.id)
		if option.id == preview: candidate = option
	if candidate.is_empty(): return status
	program_picker.select(program_picker.get_item_index(preview))
	program_picker.disabled = not planning
	program_picker.tooltip_text = "Preview the forecast and the booking charge." if planning else "Programs can change before the day opens."
	var interest: int = candidate.interest_percent if planning else status.interest_percent
	var interested: int = candidate.interested if planning else status.interested
	var previous: int = candidate.prior_shows if planning else status.prior_shows
	demand_label.text = "%s %d people · %d%% interest" % ["Forecast" if planning else "Demand",interested,interest]
	if previous > 0:
		demand_label.text += "\nReturning after %d performance%s" % [previous,"" if previous == 1 else "s"]
	book_button.visible = planning
	book_button.disabled = not candidate.can_book
	booking_terms.visible = planning or status.prepaid > 0
	if planning:
		update_quote(h,status,candidate)
	else:
		booking_terms.text = "%s prepaid at booking" % h.money(status.prepaid)
	live_result.visible = not planning
	if not planning:
		var state := "On stage" if status.on_stage else ("Final" if h.clock_minute >= h.Venues.ENCORE_END else "So far")
		live_result.text = "%s · %d admitted · %s in tickets" % [state,status.admitted,h.money(status.income)]
	last_result.visible = status.last_day > 0
	if last_result.visible:
		last_result.text = "Last show · Day %d · %s\n%d admitted · %s in tickets" % [status.last_day,status.last_title,status.last_admitted,h.money(status.last_income)]
	var record: Dictionary = h.venues.records.get(unit,{})
	if not record.is_empty():
		if planning and not last_result.visible:
			# Older dawn saves retain ticket sales without a named production.
			last_result.visible = true
			last_result.text = "Previous show · %d admitted · %s in tickets" % [record.admitted,h.money(h.venues.income(unit))]
		var losses := PackedStringArray()
		var full: int = h.venues.full_away(unit)
		if full > 0: losses.append("%d over capacity" % full)
		if record.missed > 0: losses.append("%d unreachable" % record.missed)
		if record.late > 0: losses.append("%d late" % record.late)
		if not losses.is_empty():
			var result := last_result if planning else live_result
			result.text += "\n"+" · ".join(losses)
	return status

func update_quote(h, status: Dictionary, candidate: Dictionary):
	var held: int = status.prepaid
	var cost: int = candidate.cost
	if candidate.selected:
		booking_terms.text = "%s prepaid at booking" % h.money(held) if held > 0 else "Standing program · no advance due"
		book_button.text = "Scheduled"
	else:
		var price := "Standing program · no new fee"
		if h.creative:
			price = "Creative mode · no booking charge"
		elif cost + held > 0:
			price = "%s program fee" % h.money(candidate.fee)
		if held > 0: price += " · %s held" % h.money(held)
		booking_terms.text = "Scheduled · %s\n%s" % [status.title,price]
		if not candidate.can_book and cost > h.cash:
			book_button.text = "Needs %s more" % h.money(cost-h.cash)
		elif cost < 0:
			book_button.text = "Switch · refund %s" % h.money(-cost)
		elif cost > 0:
			book_button.text = "Book for %s" % h.money(cost)
		else:
			book_button.text = "Switch program"
	book_button.accessibility_name = "%s · %s" % [candidate.title,book_button.text]
