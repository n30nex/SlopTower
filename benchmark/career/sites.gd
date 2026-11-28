extends RefCounted
## Demand profiles for original locations. Day one is Monday.
const IDS := ["interchange", "waterfront"]
const WEEKDAYS := ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const SEASON_DAYS := 28
const SEASONS := ["Spring","Summer","Autumn","Winter"]
const FAIR := {"interchange":"Interchange Design Fair","waterfront":"Harbour Book Fair"}
const FAIR_DAY := {"interchange":11,"waterfront":20}
const FAIR_VISITORS := {"interchange":14,"waterfront":16}

static func title(site: String) -> String:
	return "Harbour Market" if site == "waterfront" else "Station House"

static func description(site: String) -> String:
	if site == "waterfront":
		return "A four-floor waterfront building with an existing hotel. Summer brings more visitors. The Harbour Book Fair fills cafés on the third Saturday of each season."
	return "A three-floor tower above a commuter station. Office traffic eases in summer and winter. The Design Fair draws delegates on the second Thursday of each season."

static func weekday(day: int) -> String:
	return WEEKDAYS[posmod(day-1,7)]

static func is_weekend(day: int) -> bool:
	return posmod(day-1,7) >= 5

static func season_index(day: int) -> int:
	return posmod(day-1,SEASON_DAYS*SEASONS.size())/SEASON_DAYS

static func season(day: int) -> String:
	return SEASONS[season_index(day)]

static func event_name(site: String, day: int) -> String:
	return FAIR[site] if posmod(day-1,SEASON_DAYS)+1 == FAIR_DAY[site] else ""

static func calendar_note(site: String, day: int) -> String:
	var until := posmod(FAIR_DAY[site]-day,SEASON_DAYS)
	if until == 0: return "Today · %s · %d extra café visitors" % [FAIR[site],FAIR_VISITORS[site]]
	return "Next · %s · day %d, %s" % [FAIR[site],day+until,weekday(day+until)]

static func configure(h, site: String):
	if site != "waterfront": return
	h.floors_built = 4
	h.cash = 14300
	h.stops[3] = true
	h.rooms[5] = "Empty"
	h.occupancy[5] = 0
	h.rooms[6] = "Hotel"
	h.occupancy[6] = 8
	h.occupancy[4] = 10

static func attends(site: String, day: int, kind: String, person_index: int) -> bool:
	if kind != "Office": return true
	var period := season_index(day)
	var attendance: int
	if site == "waterfront":
		attendance = [2,2,2,1][period] if is_weekend(day) else [10,10,10,9][period]
	else:
		attendance = [3,2,4,2][period] if is_weekend(day) else [10,8,10,7][period]
	return posmod(person_index+day,10) < attendance

static func visitors(site: String, day: int) -> int:
	var period := season_index(day)
	var visits: int
	if site == "waterfront":
		visits = [24,36,26,12][period] if is_weekend(day) else [8,16,11,4][period]
	else:
		visits = [9,7,10,5][period] if is_weekend(day) else [0,0,2,0][period]
	if not event_name(site,day).is_empty(): visits += int(FAIR_VISITORS[site])
	return visits

static func venue_adjustment(site: String, day: int, kind: String) -> int:
	var period := season_index(day)
	if kind == "Shop":
		var change: int = [0,8,3,-5][period] if site == "waterfront" else [0,-2,2,-2][period]
		if not event_name(site,day).is_empty(): change += 12 if site == "waterfront" else 7
		return change
	if kind == "Music Hall":
		return [0,5,2,-3][period] if site == "waterfront" else [0,-1,2,-2][period]
	return 0

static func hotel_adjustment(site: String, day: int) -> int:
	var period := season_index(day)
	var change: int = [0,4,2,-4][period] if site == "waterfront" else [0,-2,2,-2][period]
	if not event_name(site,day).is_empty(): change += 8 if site == "waterfront" else 6
	return change
