extends ConfirmationDialog
const Sites = preload("res://career/sites.gd")
const NightShift = preload("res://career/night_shift.gd")
const OpenHouse = preload("res://career/open_house.gd")
const ServiceCall = preload("res://career/service_call.gd")
const RushHour = preload("res://career/rush_hour.gd")
const TransitExchange = preload("res://career/transit_exchange.gd")
const FourthNight = preload("res://career/fourth_night.gd")
const InspectionDay = preload("res://career/inspection_day.gd")
const MODE_IDS := ["career","creative","example","plot","creative_plot","night_shift","open_house","service_call","rush_hour","transit_exchange","fourth_night","inspection_day"]
signal chosen(site_id: String)
var options := OptionButton.new()
var modes := OptionButton.new()
var detail := Label.new()

func _ready():
	title = "Start a new tower"
	ok_button_text = "Start new tower"
	cancel_button_text = "Keep playing"
	min_size = Vector2i(550,315)
	exclusive = true
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",13)
	add_child(body)
	var prompt := Label.new()
	prompt.text = "Choose a site"
	prompt.add_theme_font_size_override("font_size",22)
	body.add_child(prompt)
	options.add_theme_font_size_override("font_size",19)
	for id in Sites.IDS:
		options.add_item(Sites.title(id))
	body.add_child(options)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(480,65)
	body.add_child(detail)
	for label_text in ["Career  ·  Take over the existing tower","Creative  ·  Remodel the existing tower","Creative  ·  Explore a populated 220-floor tower","Career  ·  Build on a vacant lot","Creative  ·  Build on a vacant lot","Career  ·  The night shift","Career  ·  Open house","Career  ·  Service call","Career  ·  Rush hour","Career  ·  Transit exchange","Career  ·  Fourth night","Career  ·  Inspection day"]:
		modes.add_item(label_text)
	modes.select(3)
	modes.add_theme_font_size_override("font_size",18)
	body.add_child(modes)
	var note := Label.new()
	note.text = "Save the current tower first if you want to return to it."
	body.add_child(note)
	options.item_selected.connect(update_description)
	modes.item_selected.connect(func(_index): update_description(options.selected))
	confirmed.connect(func(): chosen.emit(Sites.IDS[options.selected]))
	update_description(0)

func update_description(index: int):
	detail.text = Sites.description(Sites.IDS[index])
	if mode_id() in ["plot","creative_plot"]:
		var district := "commuter station" if index==0 else "waterfront market"
		detail.text = "An empty site beside the %s. Set the street entrance, lay floors and connect tenants to transport." % district
	elif mode_id() == "night_shift":
		detail.text = NightShift.DESCRIPTION
	elif mode_id() == "open_house":
		detail.text = OpenHouse.DESCRIPTION
	elif mode_id() == "service_call":
		detail.text = ServiceCall.DESCRIPTION
	elif mode_id() == "rush_hour":
		detail.text = RushHour.DESCRIPTION
	elif mode_id() == "transit_exchange":
		detail.text = TransitExchange.DESCRIPTION
	elif mode_id() == "fourth_night":
		detail.text = FourthNight.DESCRIPTION
	elif mode_id() == "inspection_day":
		detail.text = InspectionDay.DESCRIPTION

func mode_id() -> String:
	return MODE_IDS[maxi(0,modes.selected)]

func present_scenario(site_id: String, mode: String):
	var site_index := Sites.IDS.find(site_id)
	var mode_index := MODE_IDS.find(mode)
	if site_index >= 0: options.select(site_index)
	if mode_index >= 0: modes.select(mode_index)
	update_description(options.selected)
	present()

func present(_host = null):
	popup_centered(Vector2i(560,325))
