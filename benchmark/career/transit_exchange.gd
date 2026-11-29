extends RefCounted

const FOCUS_FLOOR := -1
const FOCUS_COLUMN := -2
const GARAGE_COLUMN := -7
const PLATFORM_COLUMN := 1
const DESCRIPTION := "The garage and railway share a basement under an office building. Their street passage is shut. Reopen it, follow a visitor through the lobby, and collect the first return fares."
const BRIEFING := "Transit exchange   ·   At B1, use Access passage on the closed stair under the lobby. Follow a rail passenger or driver to the office and back."

static func setup(h):
	# The scenario starts with commissioned infrastructure and the district's
	# normal opening reserve. Every building uses the ordinary placement rules.
	var operating_reserve: int = h.cash
	h.layout.apply(h,"Floor",Vector2i(-8,0),Vector2i(7,0))
	h.layout.apply(h,"Excavate",Vector2i(-8,-1),Vector2i(7,-1))
	var access := Vector2i(FOCUS_COLUMN,FOCUS_FLOOR)
	h.layout.apply(h,"Access passage",access,access)
	var garage := Vector2i(GARAGE_COLUMN,-1)
	var platform := Vector2i(PLATFORM_COLUMN,-1)
	h.layout.apply(h,"Parking garage",garage,garage)
	h.layout.apply(h,"Transit platform",platform,platform)
	h.layout.apply(h,"Access passage",access,access)
	h.cash = operating_reserve
	h.summary = BRIEFING
