package receiver

import (
	"math"
	"time"
)

// The Vietnamese lunar calendar, after the astronomical method of Hồ Ngọc Đức.
// It is the same method as lunarDate in web/calendar.js.

const (
	lunarZone  = 7.0 / 24 // months follow the new moon at UTC+7
	lunarEpoch = 2415021.076998695
	lunarMonth = 29.530588853
)

func julianDay(year, month, day int) int {
	return int(time.Date(year, time.Month(month), day, 0, 0, 0, 0, time.UTC).Unix()/86400) + 2440588
}

func newMoon(k int) int {
	t := float64(k) / 1236.85
	t2, t3 := t*t, t*t*t
	sin := func(degrees float64) float64 { return math.Sin(degrees * math.Pi / 180) }
	mean := 2415020.75933 + 29.53058868*float64(k) + 0.0001178*t2 - 0.000000155*t3 + 0.00033*sin(166.56+132.87*t-0.009173*t2)
	sun := 359.2242 + 29.10535608*float64(k) - 0.0000333*t2 - 0.00000347*t3
	moon := 306.0253 + 385.81691806*float64(k) + 0.0107306*t2 + 0.00001236*t3
	node := 21.2964 + 390.67050646*float64(k) - 0.0016528*t2 - 0.00000239*t3
	shift := (0.1734-0.000393*t)*sin(sun) + 0.0021*sin(2*sun) - 0.4068*sin(moon) + 0.0161*sin(2*moon) - 0.0004*sin(3*moon) +
		0.0104*sin(2*node) - 0.0051*sin(sun+moon) - 0.0074*sin(sun-moon) + 0.0004*sin(2*node+sun) - 0.0004*sin(2*node-sun) -
		0.0006*sin(2*node+moon) + 0.001*sin(2*node-moon) + 0.0005*sin(2*moon+sun)
	delta := -0.000278 + 0.000265*t + 0.000262*t2
	return int(math.Floor(mean + shift - delta + 0.5 + lunarZone))
}

// sunPart is the sun's position in twelve parts. Part 9 starts at the winter solstice.
func sunPart(day int) int {
	t := (float64(day) - 0.5 - lunarZone - 2451545) / 36525
	m := (357.5291 + 35999.0503*t - 0.0001559*t*t) * math.Pi / 180
	angle := 280.46645 + 36000.76983*t + 0.0003032*t*t + (1.9146-0.004817*t)*math.Sin(m) +
		(0.019993-0.000101*t)*math.Sin(2*m) + 0.00029*math.Sin(3*m)
	return int(math.Floor(math.Mod(math.Mod(angle, 360)+360, 360) / 30))
}

// winterMonth is the first day of lunar month 11, which holds the winter solstice.
func winterMonth(year int) int {
	k := int(math.Floor(float64(julianDay(year, 12, 31)-2415021) / lunarMonth))
	start := newMoon(k)
	if sunPart(start) >= 9 {
		return newMoon(k - 1)
	}
	return start
}

// leapOffset finds the leap month: the first one after month 11 in which the
// sun stays in one part.
func leapOffset(winter int) int {
	k := int(math.Floor(0.5 + (float64(winter)-lunarEpoch)/lunarMonth))
	i, last, part := 1, 0, sunPart(newMoon(k+1))
	for {
		last = part
		i++
		part = sunPart(newMoon(k + i))
		if part == last || i >= 14 {
			return i - 1
		}
	}
}

func lunarDate(year, month, day int) (lunarDay, lunarMonthNumber int, leap bool) {
	number := julianDay(year, month, day)
	k := int(math.Floor((float64(number) - lunarEpoch) / lunarMonth))
	start := newMoon(k + 1)
	if start > number {
		start = newMoon(k)
	}
	from, to := winterMonth(year), winterMonth(year+1)
	if from >= start {
		from, to = winterMonth(year-1), from
	}
	offset := int(math.Floor(float64(start-from) / 29))
	result := offset + 11
	if to-from > 365 {
		extra := leapOffset(from)
		if offset >= extra {
			result--
		}
		leap = offset == extra
	}
	if result > 12 {
		result -= 12
	}
	return number - start + 1, result, leap
}
