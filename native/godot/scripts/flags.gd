extends RefCounted
## The flags of the 31 nations, drawn in code (SVG) at a size a flagpole and a map label need: the bands and the main
## sign of each, without small print. `cloth` adds the match colour of the nation along the foot, since two nations may
## fly the same colours, and the player knows sides by it. Yemen's two governments fly one flag; the Houthis' has the eagle.

const W := 96
const H := 64
const STAR5 := "M0,-1 L.225,-.309 L.951,-.309 L.363,.118 L.588,.809 L0,.382 L-.588,.809 L-.363,.118 L-.951,-.309 L-.225,-.309Z"

static var _made := {}

static func _rect(x: float, y: float, w: float, h: float, c: String) -> String:
	return '<rect x="%s" y="%s" width="%s" height="%s" fill="%s"/>' % [x, y, w, h, c]

## Bands of equal or given shares, down (`across` false) or side by side.
static func _bands(colours: Array, across := false, shares: Array = []) -> String:
	var out := ""
	var sum := 0.0
	for i in range(colours.size()): sum += float(shares[i]) if not shares.is_empty() else 1.0
	var at := 0.0
	for i in range(colours.size()):
		var part: float = (float(shares[i]) if not shares.is_empty() else 1.0) / sum
		out += _rect(at * W, 0, part * W + 0.5, H, colours[i]) if across else _rect(0, at * H, W, part * H + 0.5, colours[i])
		at += part
	return out

static func _star(x: float, y: float, r: float, c: String, turn := 0.0) -> String:
	return '<path d="%s" fill="%s" transform="translate(%s %s) rotate(%s) scale(%s)"/>' % [STAR5, c, x, y, turn, r]

static func _disc(x: float, y: float, r: float, c: String) -> String:
	return '<circle cx="%s" cy="%s" r="%s" fill="%s"/>' % [x, y, r, c]

static func _path(d: String, c: String) -> String:
	return '<path d="%s" fill="%s"/>' % [d, c]

static func _line(d: String, c: String, width: float) -> String:
	return '<path d="%s" fill="none" stroke="%s" stroke-width="%s"/>' % [d, c, width]

## The Union Jack in a box of `w` by `h`.
static func _jack(w: float, h: float) -> String:
	var saltire := "M0,0 L%s,%s M%s,0 L0,%s" % [w, h, w, h]
	var cross := "M%s,0 V%s M0,%s H%s" % [w / 2, h, h / 2, w]
	return _rect(0, 0, w, h, "#012169") + _line(saltire, "#fff", h * 0.2) + _line(saltire, "#c8102e", h * 0.075) + _line(cross, "#fff", h * 0.33) + _line(cross, "#c8102e", h * 0.2)

static func _drawing(id: String) -> String:
	match id:
		"usa":
			var out := ""
			for i in range(13): out += _rect(0, i * H / 13.0, W, H / 13.0 + 0.3, "#b22234" if i % 2 == 0 else "#fff")
			out += _rect(0, 0, 40, H * 7 / 13.0, "#3c3b6e")
			for y in range(5):
				for x in range(6): out += _disc(4 + x * 6.4, 4 + y * 6.6, 1.2, "#fff")
			return out
		"china":
			var out := _rect(0, 0, W, H, "#ee1c25") + _star(16, 16, 10, "#ffff00")
			for p in [[32, 6, 23], [38, 13, 46], [38, 22, 70], [32, 29, 20]]: out += _star(p[0], p[1], 3.4, "#ffff00", p[2])
			return out
		"russia": return _bands(["#fff", "#0039a6", "#d52b1e"])
		"iran": return _bands(["#239f40", "#fff", "#da0000"]) + _line("M48,24 V41 M43,27 Q38,34 44,39 M53,27 Q58,34 52,39", "#da0000", 2.2)
		"uk": return _jack(W, H)
		"france": return _bands(["#0055a4", "#fff", "#ef4135"], true)
		"germany": return _bands(["#000", "#dd0000", "#ffce00"])
		"italy": return _bands(["#009246", "#fff", "#ce2b37"], true)
		"japan": return _rect(0, 0, W, H, "#fff") + _disc(48, 32, 19, "#bc002d")
		"south_korea":
			var out := _rect(0, 0, W, H, "#fff") + '<g transform="rotate(-33 48 32)">' + _path("M32,32 A16,16 0 0 1 64,32 A8,8 0 0 1 48,32 A8,8 0 0 0 32,32Z", "#cd2e3a") + _path("M64,32 A16,16 0 0 1 32,32 A8,8 0 0 1 48,32 A8,8 0 0 0 64,32Z", "#0047a0") + "</g>"
			for p in [[20, 13, -56], [76, 13, 56], [20, 51, 56], [76, 51, -56]]:
				out += '<g transform="translate(%s %s) rotate(%s)">' % p + _rect(-6, -5, 12, 2.4, "#111") + _rect(-6, -1.2, 12, 2.4, "#111") + _rect(-6, 2.6, 12, 2.4, "#111") + "</g>"
			return out
		"north_korea": return _bands(["#024fa2", "#fff", "#ed1c27", "#fff", "#024fa2"], false, [6, 1, 22, 1, 6]) + _disc(34, 32, 13, "#fff") + _star(34, 32, 12.5, "#ed1c27")
		"israel": return _rect(0, 0, W, H, "#fff") + _rect(0, 7, W, 9, "#0038b8") + _rect(0, 48, W, 9, "#0038b8") + _line("M48,21.5 L57,37.2 H39Z M48,42.5 L39,26.8 H57Z", "#0038b8", 2)
		"turkiye": return _rect(0, 0, W, H, "#e30a17") + _disc(34, 32, 16, "#fff") + _disc(38, 32, 12.8, "#e30a17") + _star(55, 32, 8, "#fff", -90)
		"ukraine": return _bands(["#0057b7", "#ffd700"])
		"saudi": return _rect(0, 0, W, H, "#006c35") + _line("M26,24 Q31,16 36,24 T46,24 T56,24 T66,24 T72,20 M30,29 H68", "#fff", 3) + _line("M28,44 H68 M63,41 V47", "#fff", 2.6)
		"india":
			var out := _bands(["#ff9933", "#fff", "#138808"]) + '<circle cx="48" cy="32" r="8.4" fill="none" stroke="#000080" stroke-width="1.6"/>' + _disc(48, 32, 1.8, "#000080")
			for i in range(12): out += _line("M48,32 L%s,%s" % [48 + 8 * cos(i * PI / 6), 32 + 8 * sin(i * PI / 6)], "#000080", 0.7)
			return out
		"pakistan": return _rect(0, 0, W, H, "#01411c") + _rect(0, 0, 24, H, "#fff") + _disc(59, 33, 16, "#fff") + _disc(63, 29, 14.5, "#01411c") + _star(69, 23, 6, "#fff", 40)
		"indonesia": return _bands(["#ce1126", "#fff"])
		"brazil": return _rect(0, 0, W, H, "#009c3b") + _path("M48,6 L88,32 L48,58 L8,32Z", "#ffdf00") + _disc(48, 32, 14, "#002776") + _line("M35,28.5 Q50,26 61.4,36", "#fff", 2.6)
		"australia":
			var out := _rect(0, 0, W, H, "#012169") + _jack(48, 32) + _star(24, 48, 7, "#fff")
			for p in [[72, 53, 4], [60, 29, 4], [72, 11, 4], [83, 25, 4], [77, 34, 2.4]]: out += _star(p[0], p[1], p[2], "#fff")
			return out
		"netherlands": return _bands(["#ae1c28", "#fff", "#21468b"])
		"egypt": return _bands(["#ce1126", "#fff", "#000"]) + _eagle("#c09300")
		"iraq": return _bands(["#ce1126", "#fff", "#000"]) + _line("M28,36 Q33,26 38,36 M44,27 V36 H51 M57,27 V36 M62,36 Q66,26 70,36", "#007a3d", 2.8)
		"syria": return _bands(["#007a3d", "#fff", "#000"]) + _star(26, 32, 7, "#ce1126") + _star(48, 32, 7, "#ce1126") + _star(70, 32, 7, "#ce1126")
		"afghanistan": return _rect(0, 0, W, H, "#fff") + _line("M24,34 Q29,20 34,34 M40,20 V36 H48 M54,20 V36 M58,36 Q64,20 72,34 M30,44 H66", "#111", 3)
		"ethiopia": return _bands(["#078930", "#fcdd09", "#da121a"]) + _disc(48, 32, 16, "#0f47af") + '<path d="%s" fill="none" stroke="#fcdd09" stroke-width=".13" transform="translate(48 32) scale(12)"/>' % STAR5
		"nigeria": return _bands(["#008751", "#fff", "#008751"], true)
		"sudan": return _bands(["#d21034", "#fff", "#000"]) + _path("M0,0 L32,32 L0,64Z", "#007229")
		"south_sudan": return _bands(["#000", "#fff", "#da121a", "#fff", "#078930"], false, [6, 1, 6, 1, 6]) + _path("M0,0 L52,32 L0,64Z", "#0f47af") + _star(19, 32, 11, "#fcdd09", -18)
		"yemen": return _bands(["#ce1126", "#fff", "#000"])
		"houthis": return _bands(["#ce1126", "#fff", "#000"]) + _eagle("#c8a12a")
	return ""

static func _eagle(c: String) -> String:
	return _path("M48,22.5 L50.5,26 L57,23.5 L55,37 L51,35.5 L50,41 H46 L45,35.5 L41,37 L39,23.5 L45.5,26Z", c)

static func has(id: String) -> bool:
	return _drawing(id) != ""

static func _picture(body: String, height: int, scale: float) -> ImageTexture:
	var image := Image.new()
	if image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [W, height, W, height, body], scale) != OK: return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

## The flag alone, for the map and the panels; null for a nation without one.
static func texture(id: String) -> Texture2D:
	if not _made.has(id): _made[id] = _picture(_drawing(id), H, 1.0) if has(id) else null
	return _made[id]

## The flag over a stripe of the nation's match colour, for the flagpoles.
static func cloth(id: String, colour: Color) -> Texture2D:
	var key := id + colour.to_html(false)
	if not _made.has(key): _made[key] = _picture(_drawing(id) + _rect(0, H, W, 14, "#" + colour.to_html(false)), H + 14, 1.0) if has(id) else null
	return _made[key]
