extends RefCounted

const OFFICE_FLOOR := 2
const OFFICE_COLUMN := -4
const DESCRIPTION := "A city inspector needs a public route to Office 03A. Book the visit, connect the third floor and bring the inspector back before the afternoon deadline to earn the district’s access grant."
const BRIEFING := "Inspection day   ·   Book Office 03A at dawn. Its local lift stop is closed. Reopen F03 for $250, then follow the inspector’s 07:00 visit and 13:15 return."

static func setup(h):
	h.cars=2
	h.stairs[0]=true
	if h.stops[OFFICE_FLOOR]: h.toggle_stop(OFFICE_FLOOR)
	h.transport.refresh_planning_service(h)
	h.summary=BRIEFING
