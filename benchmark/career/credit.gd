extends RefCounted
## A revolving construction loan. Drawing or retiring principal is a balance-sheet
## transaction. Only the daily interest charge enters operating profit.
const TRANCHE := 10000
const LIMIT_PER_STAR := 20000
const MAX_LIMIT := 5 * LIMIT_PER_STAR
var principal := 0

func interest() -> int:
	return principal / 100

func can_draw(h) -> bool:
	return not h.creative and h.phase < 0 and principal+TRANCHE <= h.rating*LIMIT_PER_STAR

func draw(h) -> bool:
	if not can_draw(h): return false
	principal += TRANCHE
	h.cash += TRANCHE
	return true

func can_repay(h) -> bool:
	return not h.creative and h.phase < 0 and principal >= TRANCHE and h.cash >= TRANCHE

func repay(h) -> bool:
	if not can_repay(h): return false
	principal -= TRANCHE
	h.cash -= TRANCHE
	return true

func restore(value) -> bool:
	if not (value is int or value is float) or not is_finite(float(value)): return false
	if value < 0 or value > MAX_LIMIT or floorf(float(value)) != float(value) or int(value)%TRANCHE != 0: return false
	principal = int(value)
	return true
