extends RefCounted
## The sun, the moon and the turn of the year. Everything here is worked out from campaign seconds alone, so a save, a pause or a
## change of speed always shows the same light. A year holds four long days, one to a season, so every season is seen in the morning,
## at noon, in the evening and by moonlight. weather.gd drives the light from it.
##
## This is the calendar of the whole game: SEASON_LENGTH is the one number that says how long a day and a season last, in campaign
## seconds. The land, the weather and the snow are written on a dial of 720 marks to a year, 180 to a day (`dial`), whatever its length.
## What a government does by the calendar (budget day, the General Assembly, a truce, a year of debt) goes by the season, not the year:
## a match seldom sees two years.
const SEASON_LENGTH := 720.0
const YEAR_LENGTH := SEASON_LENGTH*4.0
const SEASONS := ["Spring","Summer","Autumn","Winter"]
const YEAR := 720.0            # marks on the dial
const DAY := 180.0
const MIDNIGHT := 142.0        # the middle of the first night; the match opens on a clear morning
const LOWEST := 9.0            # the light never lies flatter than this (degrees): shadows would run across the whole map
const FIXED := Vector2(34, -48) # height and bearing of the light when the player has switched the night off

const DAY_ZENITH := Color(.07,.25,.62)
const DAY_HORIZON := Color(.70,.82,.94)
const GOLD_ZENITH := Color(.10,.20,.43)
const GOLD_HORIZON := Color(.93,.72,.54)
const DUSK_ZENITH := Color(.075,.115,.29)
const DUSK_HORIZON := Color(.50,.36,.44)
const NIGHT_ZENITH := Color(.010,.022,.070)
const NIGHT_HORIZON := Color(.075,.115,.215)

## Campaign seconds as marks on the dial: 720 to a year, counted on from the first spring.
static func dial(seconds: float) -> float:
	return seconds*YEAR/YEAR_LENGTH

## The campaign second of a mark on the dial (for tools and checks: 100 is spring, 270 midsummer, 328 a summer night, 630 midwinter).
static func seconds(mark: float) -> float:
	return mark*YEAR_LENGTH/YEAR

## 0 spring, 1 summer, 2 autumn, 3 winter.
static func season_index(seconds: float) -> int:
	return int(seconds/SEASON_LENGTH)%4

static func season_name(seconds: float) -> String:
	return SEASONS[season_index(seconds)]

## The first year is 1.
static func year(seconds: float) -> int:
	return 1+int(seconds/YEAR_LENGTH)

static func season_left(seconds: float) -> float:
	return SEASON_LENGTH-fposmod(seconds,SEASON_LENGTH)

# Below, `t` is a mark on the dial.

## -1 in the depth of winter, 1 at midsummer.
static func warmth(t: float) -> float:
	return cos((fposmod(t,YEAR)-270.0)*TAU/YEAR)

## Marks from sunrise to sunset: summer days are long, except near the equator.
static func day_length(t: float, climate: Vector3) -> float:
	return 141.0+13.0*warmth(t)*(1.0-climate.z*.8)

## The sun's height above the horizon in degrees (below it at night) and its bearing (0 = due south, positive = east).
static func sun(t: float, climate: Vector3) -> Vector2:
	var length := day_length(t,climate)
	var from_noon := fposmod(t-MIDNIGHT,DAY)-DAY*.5
	var noon := 44.0+10.0*warmth(t)*(1.0-climate.z*.7)+12.0*climate.z
	var x := from_noon/(length*.5)
	if absf(x) <= 1.0:
		return Vector2(noon*pow(cos(x*PI*.5),.7),-78.0*x)
	var night := DAY-length
	var y := (absf(from_noon)-length*.5)/(night*.5)   # 0 at the horizon, 1 at midnight
	return Vector2(-32.0*sin(y*PI*.5),-signf(x)*(78.0+102.0*y))

## The light at time `t`. `from`: height and bearing of whatever lights the land; `power` 0..1 of its full strength.
static func light(t: float, climate: Vector3, night_on := true) -> Dictionary:
	if not night_on:
		return {"from":FIXED,"sun":FIXED,"power":1.0,"night":0.0,"gold":0.0,"dusk":0.0,"moon":false}
	var s := sun(t,climate)
	var night := 1.0-smoothstep(-9.0,3.0,s.x)
	var gold := (1.0-smoothstep(10.0,30.0,s.x))*smoothstep(-5.0,4.0,s.x)
	var dusk := smoothstep(-13.0,-3.0,s.x)*(1.0-smoothstep(-1.0,8.0,s.x))
	var moon := s.x < -3.0
	var from := Vector2(maxf(s.x,LOWEST),s.y)
	var power := smoothstep(-3.0,9.0,s.x)
	if moon:
		var past := fposmod(t-MIDNIGHT+DAY*.5,DAY)-DAY*.5
		from = Vector2(43.0,-38.0-past*.7)
		power = smoothstep(-3.0,-12.0,s.x)
	return {"from":from,"sun":s,"power":power,"night":night,"gold":gold,"dusk":dusk,"moon":moon}

## Points from the light's place in the sky toward the ground, as a rotation for the DirectionalLight3D.
static func rotation(from: Vector2) -> Vector3:
	return Vector3(-from.x,from.y,0)

static func direction(from: Vector2) -> Vector3:
	var b := Basis.from_euler(Vector3(deg_to_rad(-from.x),deg_to_rad(from.y),0))
	return b.z

## The turn of the year for the shaders (global season_look, read by season.gdshaderinc):
##   x how far winter has come (snow settles from the peaks down and melts from the valleys up),
##   y the fresh green of spring, z the drought of late summer, w autumn.
static func season(t: float) -> Vector4:
	var d := fposmod(t,YEAR)
	var cold := smoothstep(425.0,600.0,d)
	if d < 95.0:
		cold = .24*(1.0-smoothstep(5.0,95.0,d)) if t < YEAR else 1.0-smoothstep(-35.0,95.0,d)
	elif d > 685.0:
		cold = 1.0-smoothstep(-35.0,95.0,d-YEAR)
	var spring := 1.0-smoothstep(115.0,235.0,d)
	if d > 685.0:
		spring = smoothstep(-30.0,25.0,d-YEAR)
	elif t >= YEAR:
		spring *= smoothstep(-30.0,25.0,d)
	var drought := smoothstep(175.0,275.0,d)*(1.0-smoothstep(385.0,475.0,d))
	var autumn := smoothstep(345.0,455.0,d)*(1.0-smoothstep(560.0,640.0,d))
	return Vector4(cold,spring,drought,autumn)

## Mist gathers in the hollows before sunrise and burns off through the morning; damp seasons are mistier, deserts hardly at all.
static func valley_mist(t: float, climate: Vector3) -> float:
	var length := day_length(t,climate)
	var from_sunrise := fposmod(t-MIDNIGHT-(DAY-length)*.5+DAY*.5,DAY)-DAY*.5
	var s := season(t)
	return smoothstep(-14.0,0.0,from_sunrise)*(1.0-smoothstep(6.0,34.0,from_sunrise))*(.55+.45*maxf(s.w,s.y))*(1.0-smoothstep(.5,.9,climate.x))
