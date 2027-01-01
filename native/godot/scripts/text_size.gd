extends RefCounted
## Larger text (native/FOURTEEN-2027-01.md, 12), without making the panels larger: every label and button keeps the size it was made
## with and is drawn bigger by `scale`; what is already large grows less. While the text is at 100% nothing is connected.

const KINDS := ["font_size", "normal_font_size", "bold_font_size"]
const LARGE := 22.0            # from here on only half of the growth

static var scale := 1.0
static var _base := {}         # [theme type, name] -> size at 100%

static func grown(px: float) -> int:
	return roundi(px * (scale if px < LARGE else 1.0 + (scale - 1.0) * 0.5))

static func apply(w: Node, value: float) -> void:
	scale = clampf(value, 1.0, 1.2)
	var tree := w.get_tree()
	if scale != 1.0 and not tree.node_added.is_connected(_added): tree.node_added.connect(_added)
	elif scale == 1.0 and tree.node_added.is_connected(_added): tree.node_added.disconnect(_added)
	var themes := {}
	_walk(tree.root, themes)
	for theme: Theme in themes:
		for type in theme.get_font_size_type_list():
			for name in theme.get_font_size_list(type):
				var key := [theme.get_instance_id(), type, name]
				if not _base.has(key): _base[key] = theme.get_font_size(name, type)
				theme.set_font_size(name, type, grown(float(_base[key])))

static func _walk(node: Node, themes: Dictionary) -> void:
	if node is Control:
		if node.theme != null: themes[node.theme] = true
		_fit(node)
	for c in node.get_children(): _walk(c, themes)

static func _added(node: Node) -> void:
	if node is Label or node is BaseButton or node is RichTextLabel or node is LineEdit: _later.call_deferred(node)

static func _later(node) -> void:
	if is_instance_valid(node): _fit(node)

static func _fit(c: Control) -> void:
	if c is Button and c.clip_text: return   # a tile of a fixed width: its one word already fills it
	for kind in KINDS:
		if not c.has_theme_font_size_override(kind): continue
		var now := c.get_theme_font_size(kind)
		var was: Array = c.get_meta("text_" + kind, [0, 0])   # [as made, as drawn]
		if now != int(was[1]): was = [now, now]
		var to := grown(float(was[0]))
		c.set_meta("text_" + kind, [was[0], to])
		if to != now: c.add_theme_font_size_override(kind, to)
