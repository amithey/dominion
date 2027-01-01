extends CanvasLayer
## F6 toggles a paused spectator camera. All changes are temporary.
var w: Node
var active := false
var busy := false
var previous := {}
var bookmarks := {}
var panel := Label.new()
var lens := CameraAttributesPractical.new()
var exposure := 0.0
var hint := ""
var serial := 0
var last_path := ""

func _init(world: Node) -> void:
	w = world
	layer = 119
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	panel.text = "  PHOTO   •   WASD pan    Drag orbit    Wheel zoom    Q/E height    +/- exposure    B focus blur    Ctrl+1–4 save view    1–4 recall    H hide    F7 capture    F6 exit  "
	hint = panel.text
	panel.add_theme_font_size_override("font_size",14)
	panel.add_theme_color_override("font_color",Color("faf4d8"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(.025,.065,.075,.90)
	box.content_margin_top = 9
	box.content_margin_bottom = 9
	panel.add_theme_stylebox_override("normal",box)
	panel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.position = Vector2(14,14)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	hide()

func _view() -> Array:
	return [w.cam_focus,w.cam_dist,w.cam_dist_target,w.cam_yaw,w.cam_pitch,w.cam_lift,w.cam_ground,w.view_shift]

func _restore(v: Array) -> void:
	w.cam_focus = v[0]
	w.cam_dist = v[1]
	w.cam_dist_target = v[2]
	w.cam_yaw = v[3]
	w.cam_pitch = v[4]
	w.cam_lift = v[5]
	w.cam_ground = v[6]
	w.view_shift = v[7]

func enter() -> void:
	if active or get_tree().paused or not w.hud.visible or w.hud.modal_input_active() or (w.hud._win!=null and w.hud._win.visible) or w.placing!="" or w.order_mode!="":
		return
	previous = {"view":_view(),"transform":w.camera.global_transform,"offset":w.camera.h_offset,
		"attributes":w.camera.attributes,"exposure":w.env.tonemap_exposure,"layers":[]}
	for node in w.get_children():
		if node is CanvasLayer and node!=self and node.visible:
			previous.layers.append(node)
			node.hide()
	hide_overlays()
	active = true
	get_tree().paused = true
	w.camera.attributes = lens
	w.view_shift = 0.0
	exposure = 0.0
	panel.show()
	show()

func hide_overlays() -> void:
	var terrain: ShaderMaterial = w.terrain_node.material_override
	previous["paint"] = {}
	for key in ["show_borders","show_territory"]:
		previous.paint[key] = terrain.get_shader_parameter(key)
		terrain.set_shader_parameter(key,false)
	for d in w.deposits:
		if is_instance_valid(d.get("node")):
			_hide(d.node.find_child("Icon",true,false))
	for unit in w.units:
		_hide(unit.get("ring"))
	_hide(w.selection_marker)

func _hide(node: Node) -> void:
	if is_instance_valid(node) and node.visible:
		previous.layers.append(node)
		node.hide()

func leave() -> void:
	if not active or busy:
		return
	hide()
	active = false
	_restore(previous.view)
	w.camera.attributes = previous.attributes
	w.camera.global_transform = previous.transform
	w.camera.h_offset = previous.offset
	w.env.tonemap_exposure = previous.exposure
	for key in previous.paint:
		w.terrain_node.material_override.set_shader_parameter(key,previous.paint[key])
	for node in previous.layers:
		if is_instance_valid(node):
			node.show()
	get_tree().paused = false
	w.weather.position_particles()
	w.fauna._process(.2)

func capture(path := "user://photos/") -> void:
	if busy or not active or DisplayServer.get_name()=="headless":
		return
	busy = true
	var was_visible := panel.visible
	panel.hide()
	var vp := get_viewport()
	var old_mode := vp.scaling_3d_mode
	var old_scale := vp.scaling_3d_scale
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(path)
	var filename := path+Time.get_datetime_string_from_system().replace(":","-")+"-%d.png" % Time.get_ticks_msec()
	var result := image.save_png(filename)
	last_path = ProjectSettings.globalize_path(filename) if result==OK else ""
	vp.scaling_3d_mode = old_mode
	vp.scaling_3d_scale = old_scale
	panel.visible = was_visible
	serial += 1
	var current := serial
	panel.text = "  Saved to "+last_path if result==OK else "  Could not save photo"
	busy = false
	await get_tree().create_timer(2.5,true,false,true).timeout
	if current == serial:
		panel.text = hint

func _input(event: InputEvent) -> void:
	if not active:
		return
	get_viewport().set_input_as_handled()
	if busy:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: int = event.physical_keycode if event.physical_keycode else event.keycode
		match code:
			KEY_F6, KEY_ESCAPE: leave()
			KEY_F7: capture()
			KEY_H: panel.visible = not panel.visible
			KEY_B: lens.dof_blur_far_enabled = not lens.dof_blur_far_enabled
			KEY_EQUAL,KEY_KP_ADD: exposure = minf(exposure+.2,1.5)
			KEY_MINUS,KEY_KP_SUBTRACT: exposure = maxf(exposure-.2,-1.5)
			KEY_1,KEY_2,KEY_3,KEY_4:
				if event.ctrl_pressed:
					bookmarks[code] = _view()
				elif bookmarks.has(code):
					_restore(bookmarks[code])
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		w.cam_yaw -= event.relative.x*.005
		w.cam_pitch = clampf(w.cam_pitch+event.relative.y*.004,.16,1.5)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			w.cam_dist_target = clampf(w.cam_dist_target*(.86 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.16),9,390)

func _process(_delta: float) -> void:
	if not active or busy:
		return
	panel.size.x = maxf(220,get_viewport().get_visible_rect().size.x-28)
	var dt := clampf(_delta/maxf(.0001,Engine.time_scale),0,.06)
	var d := Vector3(int(preload("res://scripts/keys.gd").down(KEY_D))-int(preload("res://scripts/keys.gd").down(KEY_A)),0,
		int(preload("res://scripts/keys.gd").down(KEY_S))-int(preload("res://scripts/keys.gd").down(KEY_W)))
	w.cam_focus += d.normalized().rotated(Vector3.UP,w.cam_yaw)*dt*w.cam_dist*.64
	var edge: float = w.map.mapSize*.5
	w.cam_focus.x = clampf(w.cam_focus.x,-edge,edge)
	w.cam_focus.z = clampf(w.cam_focus.z,-edge,edge)
	w.cam_lift = clampf(w.cam_lift+dt*16*(int(Input.is_physical_key_pressed(KEY_E))-int(Input.is_physical_key_pressed(KEY_Q))),0,90)
	w.env.tonemap_exposure = previous.exposure*pow(2.,exposure)
	lens.dof_blur_far_distance = w.cam_dist*1.14
	lens.dof_blur_far_transition = w.cam_dist*.6
	lens.dof_blur_amount = .27
	w.update_camera(dt)
	w.camera.h_offset = 0
	w.camera.position.y = maxf(w.camera.position.y,w.height_at(w.camera.position.x,w.camera.position.z)+1.3)
	w.weather.position_particles()
	w.fauna._process(dt)
