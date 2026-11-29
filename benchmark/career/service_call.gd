extends RefCounted
## A working office with a morning repair request and an empty technician roster.
const OFFICE_FLOOR := 2
const OFFICE_COLUMN := -4
const DESCRIPTION := "The air handler in Office 03A has stopped. The tenants receive a rent credit while it is down. Schedule a technician to reach the third floor and get the fan running."
const BRIEFING := "Service call   ·   In Bay, choose Manage repair crew. Add one technician before Open day, then follow the repair at Office 03A."

static func setup(h) -> void:
	var office: int = h.layout.anchor(OFFICE_FLOOR,OFFICE_COLUMN)
	h.set_technicians(0)
	h.maintenance.report(h,office)
	h.summary = BRIEFING
