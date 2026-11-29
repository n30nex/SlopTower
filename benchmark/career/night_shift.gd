extends RefCounted
## A furnished career where daytime housekeeping and evening check-in share an upper lift.
const HOTEL_FLOOR := 5
const HOTEL_COLUMN := -2
const TRANSFER_FLOOR := 2
const BANK_COLUMN := 2
const OPENING_GUESTS := 8
const DESCRIPTION := "Guests change lifts on floor 3 to reach the hotel on floor 6. The upper lift closes at 17:00. A group is due for check-in at 17:20."
const BRIEFING := "The night shift   ·   Evening check-in starts at 17:20. In Transit, review the hours for the lift bank in lot 27."

static func setup(h) -> void:
	# The operating district retains its commuter, visitor and hotel demand.
	h.cash = 36000
	h.rating = 2
	if h.site_id == "waterfront":
		h.demolish(h.layout.anchor(3,-4))
		h.layout.apply(h,"Remove link",Vector2i(0,3),Vector2i(0,3))
		h.build_unit(h.layout.anchor(TRANSFER_FLOOR,0),"Office")
	for f in range(h.floors_built,HOTEL_FLOOR+1): h.add_floor()
	h.build_unit(h.layout.anchor(1,0),"Apartment")
	h.add_stair(1)
	h.add_stair(TRANSFER_FLOOR)
	h.add_car()
	h.layout.apply(h,"Shop",Vector2i(-4,3),Vector2i(-4,3))
	h.layout.apply(h,"Café",Vector2i(0,4),Vector2i(0,4))
	var hotel_cell := Vector2i(HOTEL_COLUMN,HOTEL_FLOOR)
	h.layout.apply(h,"Hotel",hotel_cell,hotel_cell)
	var hotel: int = h.layout.anchor(HOTEL_FLOOR,HOTEL_COLUMN)
	h.occupancy[hotel] = OPENING_GUESTS
	h.findings[hotel] = "Eight guests are due to check out this morning. Evening arrivals use the lift in lot 27."
	h.set_housekeeping(2)
	h.layout.apply(h,"Lift bank",Vector2i(BANK_COLUMN,TRANSFER_FLOOR),Vector2i(BANK_COLUMN,HOTEL_FLOOR))
	var bank: int = h.transport.extra_at(BANK_COLUMN)
	h.transport.set_bank_schedule(h,bank,1)
	h.summary = BRIEFING
