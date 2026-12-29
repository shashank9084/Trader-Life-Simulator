@tool
extends PanelContainer
class_name ColorDial


signal brush_size_changed(value: float)


signal color_changed(color: Color)

# ---------- Colors ----------
@export_group("Colors")
@export var bg_color := Color("1d1d23"):
	set(v):
		bg_color = v
		_queue_rebuild()
@export var border_color := Color("34343d"):
	set(v):
		border_color = v
		_queue_rebuild()
@export var field_color := Color("2a2a32"):
	set(v):
		field_color = v
		_queue_rebuild()
@export var accent_color := Color("3a3a45"):
	set(v):
		accent_color = v
		_queue_rebuild()
@export var accent_hi_color := Color("4f4f5f"):
	set(v):
		accent_hi_color = v
		_queue_rebuild()
@export var text_color := Color("d4d4dc"):
	set(v):
		text_color = v
		_queue_rebuild()
@export var muted_color := Color("8b8b96"):
	set(v):
		muted_color = v
		_queue_rebuild()
@export var checker_a := Color("56565e"):
	set(v):
		checker_a = v
		_queue_rebuild()
@export var checker_b := Color("85858e"):
	set(v):
		checker_b = v
		_queue_rebuild()
@export var swatch_colors := PackedColorArray([
	Color("ffffff"), Color("c8c8c8"), Color("808080"), Color("000000"),
	Color("ff4d4d"), Color("ff9f1c"), Color("ffd166"), Color("06d6a0"),
	Color("118ab2"), Color("4cc9f0"), Color("7b2cbf"), Color("f72585"),
	Color("663399"), Color("ff6b6b"), Color("2ec4b6"), Color("ffbe0b"),
]):
	set(v):
		swatch_colors = v
		_queue_rebuild()

# ---------- Layout ----------
@export_group("Layout")
@export var min_width := 300.0:
	set(v):
		min_width = v
		_queue_rebuild()
@export_range(0, 40) var panel_padding := 14:
	set(v):
		panel_padding = v
		_queue_rebuild()
@export_range(0, 32) var corner_radius := 12:
	set(v):
		corner_radius = v
		_queue_rebuild()
@export_range(0, 16) var control_radius := 6:
	set(v):
		control_radius = v
		_queue_rebuild()
@export_range(8, 32) var font_size := 13:
	set(v):
		font_size = v
		_queue_rebuild()
@export_range(40.0, 300.0) var wheel_radius := 110.0:
	set(v):
		wheel_radius = v
		_queue_rebuild()
@export_range(8.0, 40.0) var value_bar_width := 22.0:
	set(v):
		value_bar_width = v
		_queue_rebuild()
@export_range(0, 24) var section_gap := 10:
	set(v):
		section_gap = v
		_queue_rebuild()
@export_range(2, 16) var swatch_columns := 8:
	set(v):
		swatch_columns = v
		_queue_rebuild()
@export_range(1, 32) var recent_max := 8:
	set(v):
		recent_max = v
		_queue_rebuild()

# ---------- Behavior ----------
@export_group("Behavior")
@export var start_color := Color("663399")
@export_enum("RGB", "HSV", "Linear") var start_mode := 0
@export var show_intensity := true:
	set(v):
		show_intensity = v
		_queue_rebuild()
@export var show_alpha := true:
	set(v):
		show_alpha = v
		_queue_rebuild()
@export var show_hex := true:
	set(v):
		show_hex = v
		_queue_rebuild()
@export var show_pick_button := true:
	set(v):
		show_pick_button = v
		_queue_rebuild()
@export var show_swatches := true:
	set(v):
		show_swatches = v
		_queue_rebuild()
@export var show_recent := true:
	set(v):
		show_recent = v
		_queue_rebuild()
@export var sections_start_open := true:
	set(v):
		sections_start_open = v
		_queue_rebuild()
@export var brush_min_size: float = 0.04:
	set(v):
		brush_min_size = v
		_queue_rebuild()
@export var brush_max_size: float = 0.2:
	set(v):
		brush_max_size = v
		_queue_rebuild()
@export var brush_default_size: float = 0.09:
	set(v):
		brush_default_size = v
		_queue_rebuild()

@export var brush_slider_length: float = 220.0:
	set(v):
		brush_slider_length = v
		_queue_rebuild()
@export var brush_slider_min_thickness: float = 5.0:
	set(v):
		brush_slider_min_thickness = v
		_queue_rebuild()
@export var brush_slider_max_thickness: float = 24.0:
	set(v):
		brush_slider_max_thickness = v
		_queue_rebuild()


# ---------- Static caches (built once, shared by all instances) ----------
static var _checker_cache := {}
static var _wheel_cache := {}


static func checker_texture(ca: Color, cb: Color, cs: int) -> Texture2D:
	var key := "%s|%s|%d" % [ca.to_html(), cb.to_html(), cs]
	if _checker_cache.has(key):
		return _checker_cache[key]
	var img := Image.create(cs * 2, cs * 2, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(0, 0, cs, cs), ca)
	img.fill_rect(Rect2i(cs, 0, cs, cs), cb)
	img.fill_rect(Rect2i(0, cs, cs, cs), cb)
	img.fill_rect(Rect2i(cs, cs, cs, cs), ca)
	var tex := ImageTexture.create_from_image(img)
	_checker_cache[key] = tex
	return tex


static func wheel_texture(radius: int) -> Texture2D:
	if _wheel_cache.has(radius):
		return _wheel_cache[radius]
	var d := radius * 2
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var c := Vector2(radius, radius)
	var fr := float(radius)
	for y in d:
		for x in d:
			var off := Vector2(x + 0.5, y + 0.5) - c
			var r := off.length() / fr
			if r <= 1.0 + 1.0 / fr:
				var h := fposmod(atan2(off.y, off.x) / TAU, 1.0)
				var a := clampf((1.0 - r) * fr + 1.0, 0.0, 1.0)  # 1px antialiased edge
				var col := Color.from_hsv(h, minf(r, 1.0), 1.0)
				col.a = a
				img.set_pixel(x, y, col)
	var tex := ImageTexture.create_from_image(img)
	_wheel_cache[radius] = tex
	return tex


# ---------- State ----------
var _h := 0.0
var _s := 1.0
var _v := 1.0
var _a := 1.0
var _i := 0.0        # HDR intensity in stops, multiplier = 2^i
var _mode := 0       # 0 = RGB, 1 = HSV, 2 = Linear
var _picking := false
var _recent: Array[Color] = []
var _started := false
var _rebuild_pending := false
var _dirty := false

var brush_size: float = 12.0
var slider: Control
var dragging := false

var _root: HBoxContainer
var wheel_root: VBoxContainer
var _wheel: Wheel
var _vbar: Bar
var _preview: Preview
var _pick_btn: Button
var _mode_btns: Array[Button] = []
var _rows: Array[Dictionary] = []
var _hex: LineEdit
var _hex_shown := ""
var _swatch_grid: GridContainer
var _swatch_container: PanelContainer
var _recent_grid: GridContainer
var _recent_container: PanelContainer
var _menu: PopupMenu
var _slider: Control


func _ready() -> void:
	if not _started:
		_started = true
		_mode = clampi(start_mode, 0, 2)
		set_color(start_color)
	_rebuild()
	color_changed.emit(get_color())
	


func _process(_delta: float) -> void:
	set_process(false)
	if not _dirty:
		return
	_dirty = false
	_apply_visuals()


# ---------- Public API ----------

func get_color() -> Color:
	var c := _base()
	var k := pow(2.0, _i)
	return Color(c.r * k, c.g * k, c.b * k, c.a)


func set_color(c: Color, notify := false) -> void:
	var col := c
	var m := maxf(col.r, maxf(col.g, col.b))
	_i = 0.0
	if m > 1.0:
		_i = log(m) / log(2.0)
		col = Color(col.r / m, col.g / m, col.b / m, col.a)
	_set_from_rgb(col)
	_a = col.a
	_refresh(notify)


func get_recent() -> Array[Color]:
	return _recent.duplicate()


func set_recent(colors: Array[Color]) -> void:
	_recent = colors.duplicate()
	_recent.resize(mini(_recent.size(), recent_max))
	_rebuild_recent()


# ---------- Build / rebuild ----------

func _queue_rebuild() -> void:
	if is_node_ready() and not _rebuild_pending:
		_rebuild_pending = true
		_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_pending = false
	for c in get_children():
		remove_child(c)
		c.queue_free()
	# Clear references to nodes that were just freed
	_rows.clear()
	_mode_btns.clear()
	_swatch_grid = null
	_recent_grid = null
	_swatch_container = null
	_recent_container = null

	custom_minimum_size = Vector2(min_width, 0)
	add_theme_stylebox_override("panel",
		_box(bg_color, corner_radius, 1, border_color, panel_padding, panel_padding))
	_build()
	_dirty = true
	set_process(true)
	_rebuild_recent()


func _build() -> void:
  #Main root
	_root = HBoxContainer.new()
	add_child(_root)
	
	  #Wheel root
	wheel_root = VBoxContainer.new()
	wheel_root.add_theme_constant_override("separation", section_gap)
	_root.add_child(wheel_root)
	


	# Wheel + value bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	wheel_root.add_child(top)

	_wheel = Wheel.new(wheel_radius)
	_wheel.dragged.connect(_on_wheel)
	_wheel.released.connect(_on_released)
	top.add_child(_wheel)

	_vbar = Bar.new(true, checker_a, checker_b)
	_vbar.custom_minimum_size = Vector2(value_bar_width, wheel_radius * 2.0)
	_vbar.value_changed.connect(_on_value_bar)
	_vbar.released.connect(_on_released)
	top.add_child(_vbar)

	# Eyedropper + preview
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	wheel_root.add_child(prow)

	_pick_btn = _make_button("Pick")
	_pick_btn.toggle_mode = true
	_pick_btn.toggled.connect(func(on: bool) -> void: _picking = on)
	_pick_btn.visible = show_pick_button
	prow.add_child(_pick_btn)

	_preview = Preview.new(checker_a, checker_b)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prow.add_child(_preview)

	# Mode tabs + menu
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	wheel_root.add_child(tabs)

	var group := ButtonGroup.new()
	for n in ["RGB", "HSV", "Linear"]:
		var b := _make_button(n)
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_set_mode.bind(_mode_btns.size()))
		tabs.add_child(b)
		_mode_btns.append(b)
	_mode_btns[_mode].button_pressed = true

	var more := _make_button("...")
	more.custom_minimum_size = Vector2(34, 0)
	more.pressed.connect(_on_more_pressed.bind(more))
	tabs.add_child(more)

	_menu = PopupMenu.new()
	_menu.add_item("Copy color", 0)
	_menu.add_item("Paste color", 1)
	_menu.add_separator()
	_menu.add_item("Reset to white", 2)
	_menu.id_pressed.connect(_on_menu_id)
	add_child(_menu)

	# Channel rows: R/G/B (or H/S/V), I, A
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	wheel_root.add_child(rows)

	for i in 5:
		var box := HBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		rows.add_child(box)

		var lbl := _label("")
		lbl.custom_minimum_size = Vector2(12, 0)

		var bar := Bar.new(false, checker_a, checker_b)
		bar.custom_minimum_size = Vector2(0, 18)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.checker = i == 4
		bar.value_changed.connect(_on_row_bar.bind(i))
		bar.released.connect(_on_released)

		var edit := _field()
		edit.custom_minimum_size = Vector2(64, 26)
		edit.text_submitted.connect(_on_row_text.bind(i))
		edit.focus_exited.connect(_on_row_focus.bind(i))

		box.add_child(lbl)
		box.add_child(bar)
		box.add_child(edit)
		_rows.append({"box": box, "label": lbl, "bar": bar, "edit": edit, "shown": ""})

	# Hex row
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	hrow.visible = show_hex
	wheel_root.add_child(hrow)

	var hl := _label("Hex")
	hl.custom_minimum_size = Vector2(28, 0)
	hrow.add_child(hl)

	_hex = _field()
	_hex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hex.max_length = 8
	_hex.text_submitted.connect(_on_hex_text)
	_hex.focus_exited.connect(_on_hex_focus)
	hrow.add_child(_hex)

	var copy := _make_button("Copy")
	copy.pressed.connect(_on_menu_id.bind(0))
	hrow.add_child(copy)



	# Collapsible sections
	if show_swatches:
		var _swatch_array = _make_grid()
		_swatch_grid = _swatch_array[1]
		_swatch_container = _swatch_array[0]
		for c in swatch_colors:
			_swatch_grid.add_child(_swatch(c))
		_section("Swatches", _swatch_container,_root)
  
	if show_recent:
		var _recent_array = _make_grid()
		_recent_grid = _recent_array[1]
		_recent_container = _recent_array[0]
		_section("Recent Colors", _recent_container,_root)
		
	
	_slider = make_brush_side_slider()
	wheel_root.add_child(_slider)
	
	





func _section(title: String, content: Control,parent_root : Control = wheel_root) -> void:
	var btn := _make_button("")
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.toggle_mode = true
	btn.button_pressed = sections_start_open
	btn.text = _arrow(sections_start_open) + title
	content.visible = sections_start_open
	btn.toggled.connect(func(on: bool) -> void:
		content.visible = on
		btn.text = _arrow(on) + title)
	wheel_root.add_child(btn)
	parent_root.add_child(content,false,Node.INTERNAL_MODE_FRONT)


func _arrow(open: bool) -> String:
	return "«  " if open else "»  "


func _make_grid() -> Array:
	var g := GridContainer.new()
	g.columns = swatch_columns
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	var p := PanelContainer.new()
	p.add_child(g)
	return [p,g]


func _swatch(c: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(22, 22)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box(c, control_radius, 1, Color(1, 1, 1, 0.08)))
	b.add_theme_stylebox_override("hover", _box(c.lightened(0.2), control_radius, 1, Color(1, 1, 1, 0.5)))
	b.add_theme_stylebox_override("pressed", _box(c.darkened(0.1), control_radius, 1, Color(1, 1, 1, 0.5)))
	b.pressed.connect(_on_swatch.bind(c))
	return b


func _on_swatch(c: Color) -> void:
	set_color(c, true)
	_push_recent(c)


func _rebuild_recent() -> void:
	if _recent_grid == null or not is_instance_valid(_recent_grid):
		return
	for ch in _recent_grid.get_children():
		_recent_grid.remove_child(ch)
		ch.queue_free()
	for c in _recent:
		_recent_grid.add_child(_swatch(c))


func _make_button(t: String) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _box(field_color, control_radius))
	b.add_theme_stylebox_override("hover", _box(accent_color, control_radius))
	b.add_theme_stylebox_override("pressed", _box(accent_hi_color, control_radius))
	b.add_theme_stylebox_override("hover_pressed", _box(accent_hi_color, control_radius))
	b.add_theme_color_override("font_color", text_color)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_font_size_override("font_size", font_size)
	return b


func _field() -> LineEdit:
	var le := LineEdit.new()
	le.add_theme_stylebox_override("normal", _box(field_color, control_radius))
	le.add_theme_stylebox_override("focus", _box(field_color, control_radius, 1, accent_hi_color))
	le.add_theme_color_override("font_color", text_color)
	le.add_theme_font_size_override("font_size", font_size)
	le.alignment = HORIZONTAL_ALIGNMENT_CENTER
	le.select_all_on_focus = true
	return le


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", muted_color)
	l.add_theme_font_size_override("font_size", font_size)
	return l


func _box(bg: Color, radius: int, border_w := 0, border := Color.TRANSPARENT,
	mx := 8, my := 4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border_w)
	sb.border_color = border
	sb.content_margin_left = mx
	sb.content_margin_right = mx
	sb.content_margin_top = my
	sb.content_margin_bottom = my
	return sb


# ---------- Color state ----------

func _base() -> Color:
	return Color.from_hsv(_h, _s, _v, _a)


func _set_from_rgb(c: Color) -> void:
	if c.s > 0.0001:
		_h = c.h
	_s = c.s
	_v = c.v


func _refresh(notify: bool) -> void:
	# Cheap: only marks the UI dirty. Real work happens once per frame in _process.
	_dirty = true
	set_process(true)
	if notify:
		color_changed.emit(get_color())


func _apply_visuals() -> void:
	if wheel_root == null:
		return

	_wheel.set_hsv(_h, _s, _v)
	_vbar.set_value(_v)

	var vstops := PackedColorArray()
	vstops.resize(5)
	for k in 5:
		vstops[k] = Color.from_hsv(_h, _s, k / 4.0)  # index 0 = bottom (v=0)
	_vbar.set_stops(vstops)

	_preview.show_color(get_color())

	for i in 5:
		_refresh_row(i)

	var hex := _base().to_html(false).to_upper()
	_hex_shown = hex
	if not _hex.has_focus() and _hex.text != hex:
		_hex.text = hex


func _refresh_row(i: int) -> void:
	var row: Dictionary = _rows[i]
	var box: Control = row["box"]
	var _hidden := (i == 3 and (not show_intensity or _mode == 1)) \
		or (i == 4 and not show_alpha)
	if box.visible == _hidden:
		box.visible = not _hidden
	if _hidden:
		return

	var n := _row_norm(i)
	var bar: Bar = row["bar"]
	bar.set_value(n)
	bar.set_stops(_row_stops(i))

	var txt := _row_format(i, n * _row_scale(i) + _row_offset(i))
	row["shown"] = txt

	var lbl: Label = row["label"]
	var lname := _row_name(i)
	if lbl.text != lname:
		lbl.text = lname

	var edit: LineEdit = row["edit"]
	if not edit.has_focus() and edit.text != txt:
		edit.text = txt


# ---------- Channel mapping per mode ----------

func _row_name(i: int) -> String:
	if i == 3:
		return "I"
	if i == 4:
		return "A"
	if _mode == 1:
		return ["H", "S", "V"][i]
	return ["R", "G", "B"][i]


func _row_norm(i: int) -> float:
	if i == 4:
		return _a
	if i == 3:
		return (_i + 8.0) / 16.0
	if _mode == 0:
		return _channel(_base(), i)
	if _mode == 2:
		return _channel(_base().srgb_to_linear(), i)
	match i:
		0:
			return _h
		1:
			return _s
	return _v


func _row_scale(i: int) -> float:
	if i == 3:
		return 16.0
	if i == 4:
		return 255.0
	if _mode == 0:
		return 255.0
	if _mode == 1:
		return 360.0 if i == 0 else 100.0
	return 1.0


func _row_offset(i: int) -> float:
	return -8.0 if i == 3 else 0.0


func _row_format(i: int, d: float) -> String:
	if i == 3:
		return "%+.1f" % d
	if _mode == 2 and i < 3:
		return "%.3f" % d
	return str(roundi(d))


func _apply_norm(i: int, n_raw: float) -> void:
	var n := clampf(n_raw, 0.0, 1.0)
	if i == 4:
		_a = n
	elif i == 3:
		_i = n * 16.0 - 8.0
	elif _mode == 0:
		_set_from_rgb(_with_channel(_base(), i, n))
	elif _mode == 2:
		var lin := _with_channel(_base().srgb_to_linear(), i, n)
		_set_from_rgb(lin.linear_to_srgb())
	else:
		match i:
			0:
				_h = n
			1:
				_s = n
			_:
				_v = n


func _channel(c: Color, i: int) -> float:
	match i:
		0:
			return c.r
		1:
			return c.g
	return c.b


func _with_channel(c: Color, i: int, v: float) -> Color:
	match i:
		0:
			return Color(v, c.g, c.b, c.a)
		1:
			return Color(c.r, v, c.b, c.a)
	return Color(c.r, c.g, v, c.a)


func _row_stops(i: int) -> PackedColorArray:
	var b := _base()
	if i == 4:
		return PackedColorArray([Color(b.r, b.g, b.b, 0.0), Color(b.r, b.g, b.b, 1.0)])
	if i == 3:
		return PackedColorArray([Color.BLACK, Color.WHITE])
	if _mode == 0:
		return _channel_stops(b, i, false)
	if _mode == 2:
		return _channel_stops(b.srgb_to_linear(), i, true)
	return _hsv_stops(i)


func _channel_stops(c: Color, i: int, linear: bool) -> PackedColorArray:
	var c1 := Color(c.r, c.g, c.b, 1.0)
	var lo := _with_channel(c1, i, 0.0)
	var hi := _with_channel(c1, i, 1.0)
	if linear:
		lo = lo.linear_to_srgb()
		hi = hi.linear_to_srgb()
	return PackedColorArray([lo, hi])


func _hsv_stops(i: int) -> PackedColorArray:
	if i == 0:
		var arr := PackedColorArray()
		arr.resize(7)
		for k in 7:
			arr[k] = Color.from_hsv(k / 6.0, 1.0, 1.0)
		return arr
	if i == 1:
		return PackedColorArray([Color.from_hsv(_h, 0.0, _v), Color.from_hsv(_h, 1.0, _v)])
	return PackedColorArray([Color.BLACK, Color.from_hsv(_h, _s, 1.0)])


# ---------- Input handlers ----------

func _on_wheel(h: float, s: float) -> void:
	_h = h
	_s = s
	_refresh(true)


func _on_value_bar(v: float) -> void:
	_v = v
	_refresh(true)


func _on_row_bar(n: float, i: int) -> void:
	_apply_norm(i, n)
	_refresh(true)


func _on_row_text(t: String, i: int) -> void:
	var row: Dictionary = _rows[i]
	if t == row["shown"]:
		return
	var clean := t.replace("+", "").replace(" ", "")
	if not clean.is_valid_float():
		_refresh(false)
		return
	var d := clean.to_float()
	_apply_norm(i, (d - _row_offset(i)) / _row_scale(i))
	_refresh(true)


func _on_row_focus(i: int) -> void:
	var row: Dictionary = _rows[i]
	var edit: LineEdit = row["edit"]
	_on_row_text(edit.text, i)


func _on_hex_text(t: String) -> void:
	var clean := t.strip_edges().trim_prefix("#")
	if clean.to_upper() == _hex_shown or (clean.length() != 6 and clean.length() != 8) \
		or not clean.is_valid_hex_number(false):
		_refresh(false)
		return
	var c := Color.html("#" + clean)
	if clean.length() == 6:
		c.a = _a
	set_color(c, true)
	_push_recent(_base())


func _on_hex_focus() -> void:
	_on_hex_text(_hex.text)


func _on_released() -> void:
	_push_recent(_base())


func _set_mode(m: int) -> void:
	_mode = m
	_refresh(false)


func _on_more_pressed(btn: Button) -> void:
	var pos := Vector2i(btn.get_screen_position()) + Vector2i(-120, int(btn.size.y))
	_menu.popup(Rect2i(pos, Vector2i(150, 0)))


func _on_menu_id(id: int) -> void:
	match id:
		0:
			DisplayServer.clipboard_set(_base().to_html(false))
		1:
			_on_hex_text(DisplayServer.clipboard_get())
		2:
			set_color(Color.WHITE, true)


func _input(e: InputEvent) -> void:
	if Engine.is_editor_hint() or not _picking:
		return
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if _pick_btn.get_global_rect().has_point(e.global_position):
			return
		var img := get_viewport().get_texture().get_image()  # GPU readback: click only
		var p := Vector2i(e.position)
		if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height():
			var c := img.get_pixelv(p)
			set_color(Color(c.r, c.g, c.b, _a), true)
			_push_recent(_base())
		_pick_btn.button_pressed = false
		get_viewport().set_input_as_handled()


func _push_recent(c: Color) -> void:
	if not _recent.is_empty() and _recent[0].is_equal_approx(c):
		return
	_recent.erase(c)
	_recent.push_front(c)
	if _recent.size() > recent_max:
		_recent.resize(recent_max)
	_rebuild_recent()


# ---------- Inner widgets ----------

class Wheel extends Control:
	signal dragged(h: float, s: float)
	signal released

	var hue := 0.0
	var sat := 1.0
	var val := 1.0
	var _r: float
	var _tex: Texture2D
	var _drag := false

	func _init(radius: float) -> void:
		_r = radius
		var d := int(radius) * 2
		custom_minimum_size = Vector2(d, d)
		mouse_filter = MOUSE_FILTER_STOP
		_tex = ColorDial.wheel_texture(int(radius))

	func set_hsv(h: float, s: float, v: float) -> void:
		if is_equal_approx(h, hue) and is_equal_approx(s, sat) and is_equal_approx(v, val):
			return
		hue = h
		sat = s
		val = v
		queue_redraw()

	func _draw() -> void:
		var c := Vector2(_r, _r)
		# Brightness via modulate: no full-size overlay circle needed
		draw_texture(_tex, Vector2.ZERO, Color(val, val, val, 1.0))
		draw_arc(c, _r, 0.0, TAU, 96, Color(1, 1, 1, 0.12), 1.0, true)
		var p := c + Vector2.from_angle(hue * TAU) * sat * _r
		draw_arc(p, 6.0, 0.0, TAU, 24, Color.BLACK, 3.0, true)
		draw_arc(p, 6.0, 0.0, TAU, 24, Color.WHITE, 1.5, true)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			if e.pressed:
				_emit_at(e.position)
			else:
				released.emit()
		elif e is InputEventMouseMotion and _drag:
			_emit_at(e.position)

	func _emit_at(p: Vector2) -> void:
		var o := p - Vector2(_r, _r)
		var s := clampf(o.length() / _r, 0.0, 1.0)
		var h := fposmod(atan2(o.y, o.x) / TAU, 1.0)
		dragged.emit(h, s)


class Bar extends Control:
	signal value_changed(v: float)
	signal released

	var checker := false
	var _vertical := false
	var _value := 0.0
	var _checker_tex: Texture2D
	var _gradient := Gradient.new()
	var _tex := GradientTexture2D.new()
	var _last_colors := PackedColorArray()
	var _drag := false

	func _init(vertical: bool, ca: Color, cb: Color) -> void:
		_vertical = vertical
		mouse_filter = MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		_checker_tex = ColorDial.checker_texture(ca, cb, 6)

		_tex.gradient = _gradient
		if vertical:
			_tex.width = 1
			_tex.height = 256
			_tex.fill_from = Vector2(0, 1)  # bottom = start (stop 0)
			_tex.fill_to = Vector2(0, 0)    # top = end
		else:
			_tex.width = 256
			_tex.height = 1
			_tex.fill_from = Vector2(0, 0)
			_tex.fill_to = Vector2(1, 0)

	func set_stops(colors: PackedColorArray) -> void:
		if colors == _last_colors:
			return  # avoids regenerating the gradient texture
		_last_colors = colors
		var n := colors.size()
		var offs := PackedFloat32Array()
		offs.resize(n)
		for i in n:
			offs[i] = float(i) / float(maxi(n - 1, 1))
		_gradient.offsets = offs
		_gradient.colors = colors
		queue_redraw()

	func set_value(v: float) -> void:
		if is_equal_approx(v, _value):
			return
		_value = v
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if checker:
			draw_texture_rect(_checker_tex, r, true)
		draw_texture_rect(_tex, r, false)

		if _vertical:
			var y := size.y * (1.0 - _value)
			draw_line(Vector2(0, y), Vector2(size.x, y), Color.BLACK, 3.0)
			draw_line(Vector2(0, y), Vector2(size.x, y), Color.WHITE, 1.5)
		else:
			var x := size.x * _value
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color.BLACK, 3.0)
			draw_line(Vector2(x, 0), Vector2(x, size.y), Color.WHITE, 1.5)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_drag = e.pressed
			if e.pressed:
				_emit_at(e.position)
			else:
				released.emit()
		elif e is InputEventMouseMotion and _drag:
			_emit_at(e.position)

	func _emit_at(p: Vector2) -> void:
		var n: float
		if _vertical:
			n = 1.0 - clampf(p.y / maxf(size.y, 1.0), 0.0, 1.0)
		else:
			n = clampf(p.x / maxf(size.x, 1.0), 0.0, 1.0)
		set_value(n)
		value_changed.emit(n)


class Preview extends Control:
	var _color := Color.WHITE
	var _checker_tex: Texture2D

	func _init(ca: Color, cb: Color) -> void:
		mouse_filter = MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		custom_minimum_size = Vector2(0, 28)
		_checker_tex = ColorDial.checker_texture(ca, cb, 6)

	func show_color(c: Color) -> void:
		if c == _color:
			return
		_color = c
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_texture_rect(_checker_tex, r, true)  # tiled, one call
		draw_rect(r, _color)                      # alpha shows the checker through



func make_brush_side_slider() -> Control:
	if is_instance_valid(slider):
		slider.queue_free()

	slider = Control.new()
	slider.name = "BrushSizeSlider"
	slider.custom_minimum_size = Vector2(brush_slider_length, brush_slider_max_thickness + 12.0)
	slider.size = slider.custom_minimum_size
	slider.mouse_filter = Control.MOUSE_FILTER_STOP

	brush_size = clampf(brush_default_size, brush_min_size, brush_max_size)

	slider.draw.connect(_draw_brush_slider)
	slider.gui_input.connect(_on_brush_slider_input)

	slider.queue_redraw()
	return slider
		
func _draw_brush_slider():
	if not is_instance_valid(slider):
		return

	var ratio := clampf(inverse_lerp(brush_min_size, brush_max_size, brush_size), 0.0, 1.0)
	var length := slider.size.x
	var center_y := slider.size.y * 0.5
	
	var points := PackedVector2Array()
	var segments := 40
	
	for i in range(segments + 1):
		var t := float(i) / segments
		var thickness := lerpf(brush_slider_min_thickness, brush_slider_max_thickness, t)
		points.append(Vector2(length * t, center_y - thickness * 0.5))

	for i in range(segments, -1, -1):
		var t := float(i) / segments
		var thickness := lerpf(brush_slider_min_thickness, brush_slider_max_thickness, t)
		points.append(Vector2(length * t, center_y + thickness * 0.5))

	slider.draw_colored_polygon(points, Color(0.35, 0.35, 0.35, 0.8))

	var knob_x := length * ratio
	var knob_size := lerpf(brush_slider_min_thickness, brush_slider_max_thickness, ratio)

	slider.draw_circle(
		Vector2(knob_x, center_y),
		knob_size * 0.65,
		Color.WHITE
	)

func _on_brush_slider_input(event: InputEvent):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
			if dragging:
				_update_brush_size(event.position.x)

	elif event is InputEventMouseMotion and dragging:
		_update_brush_size(event.position.x)

	elif event is InputEventScreenTouch:
		dragging = event.pressed
		if dragging:
			_update_brush_size(event.position.x)

	elif event is InputEventScreenDrag and dragging:
		_update_brush_size(event.position.x)

func _update_brush_size(x: float):
	if not is_instance_valid(slider):
		return

	var ratio := clampf(x / maxf(slider.size.x, 1.0), 0.0, 1.0)
	var new_size := lerpf(brush_min_size, brush_max_size, ratio)

	if not is_equal_approx(new_size, brush_size):
		brush_size = new_size
		slider.queue_redraw()
		brush_size_changed.emit(brush_size)

func set_brush_size(value: float):
	brush_size = clampf(value, brush_min_size, brush_max_size)

	if is_instance_valid(slider):
		slider.queue_redraw()

	brush_size_changed.emit(brush_size)

func get_brush_size() -> float:
	return brush_size
