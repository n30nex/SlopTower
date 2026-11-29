extends RefCounted

const HALL := 3
const DESCRIPTION := "A music hall on the second floor has played the same bill for three nights. Compare tonight's audience and booking fee, then see who actually buys a ticket."
const BRIEFING := "Fourth night   ·   The music hall has finished three performances of Switchyard Swing. Open the hall's program, compare the bookings and decide what to stage tonight."

static func setup(h):
	h.rating = 3
	h.build_unit(HALL, "Music Hall")
	# Play the opening nights so the receipts, tenants and repeat audience share the same history.
	for night in 3:
		h.start_day()
		while h.phase >= 0:
			h.tick()
	h.summary = BRIEFING
