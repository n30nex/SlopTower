extends RefCounted
## A furnished career with a single listing and an unserved viewing appointment.
const CONDO_FLOOR := 4
const CONDO_COLUMN := -4
const DESCRIPTION := "A buyer will tour the $7,000 condo on floor 5 at 11:45. Its street lift stop is closed. The buyer needs to get upstairs and back to sign."
const BRIEFING := "Open house   ·   Before Open day, select floor 5. In Transit, choose Open lift stop ($250) for the 11:45 viewing."

static func setup(h) -> void:
	for f in range(h.floors_built,CONDO_FLOOR+1):
		h.add_floor()
	var condo: int = h.layout.anchor(CONDO_FLOOR,CONDO_COLUMN)
	h.build_unit(condo,"Condo")
	# Leave the physical shaft in place with its top landing closed.
	h.toggle_stop(CONDO_FLOOR)
	h.toggle_stop(CONDO_FLOOR)
	h.findings[condo] = "The 11:45 buyer must reach this home and return to the lobby to sign at day-end."
	h.summary = BRIEFING
