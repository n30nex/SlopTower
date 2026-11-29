extends RefCounted

const OFFICE_FLOOR := 4
const OFFICE_COLUMN := -4
const CHANGE_FLOOR := 2
const WING_COLUMN := 3
const DESCRIPTION := "Office 05A commuters change lifts on F03. Follow one worker through the rush. A second local car adds seats, while a direct F05 stop removes the transfer."
const BRIEFING := "Rush hour   ·   Follow an Office 05A commuter. At dawn, add a $2,700 local car to ease the crowd or open the $250 F05 stop to offer a direct ride."

static func setup(h):
	h.floors_built = OFFICE_FLOOR + 1
	h.layout.lift_top = OFFICE_FLOOR
	h.stops[CHANGE_FLOOR] = true
	h.stops[OFFICE_FLOOR] = false
	h.transport.extend_bank(WING_COLUMN,CHANGE_FLOOR,OFFICE_FLOOR)
	for column: int in [OFFICE_COLUMN,0]:
		var office: int = h.layout.anchor(OFFICE_FLOOR,column)
		h.install_unit(office,"Office",4)
		h.occupancy[office] = 15
	h.transport.refresh_planning_service(h)
	h.summary = BRIEFING
