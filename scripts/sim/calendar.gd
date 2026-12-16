## Kalendarz gry: daty dzień po dniu, nazwy miesięcy po polsku.
extends RefCounted

const MONTHS := ["stycznia", "lutego", "marca", "kwietnia", "maja", "czerwca", "lipca",
	"sierpnia", "września", "października", "listopada", "grudnia"]
const MONTHS_NOM := ["styczeń", "luty", "marzec", "kwiecień", "maj", "czerwiec", "lipiec",
	"sierpień", "wrzesień", "październik", "listopad", "grudzień"]
const MONTHS_LOC := ["styczniu", "lutym", "marcu", "kwietniu", "maju", "czerwcu", "lipcu",
	"sierpniu", "wrześniu", "październiku", "listopadzie", "grudniu"]
const WEEKDAYS := ["poniedziałek", "wtorek", "środa", "czwartek", "piątek", "sobota", "niedziela"]


static func is_leap(y: int) -> bool:
	return (y % 4 == 0 and y % 100 != 0) or y % 400 == 0


static func days_in_month(y: int, m: int) -> int:
	if m == 2:
		return 29 if is_leap(y) else 28
	if m in [4, 6, 9, 11]:
		return 30
	return 31


## Dzień tygodnia: 0 = poniedziałek (algorytm Sakamoto).
static func weekday(y: int, m: int, d: int) -> int:
	var t := [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4]
	var yy := y
	if m < 3:
		yy -= 1
	var w: int = (yy + yy / 4 - yy / 100 + yy / 400 + t[m - 1] + d) % 7  # 0 = niedziela
	return (w + 6) % 7


static func format(date: Dictionary) -> String:
	return "%d %s %d" % [date.d, MONTHS[date.m - 1], date.y]


static func month_label(y: int, m: int) -> String:
	return "%s %d" % [MONTHS_NOM[m - 1], y]
