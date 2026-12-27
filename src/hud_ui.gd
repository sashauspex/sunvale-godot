extends CanvasLayer

signal tool_selected(tool_id: String)
signal overlay_selected(overlay_id: String)
signal speed_selected(speed: int)
signal step_month_requested
signal tax_rate_changed(rate: int)
signal save_requested
signal load_requested
signal new_starter_requested
signal new_story_requested
signal new_random_requested
signal intro_dismissed
signal focus_city_requested
signal fit_map_requested
signal zoom_requested(factor: float)
signal event_choice_selected(choice_index: int)
signal quality_changed(level: int)
signal day_cycle_toggled(enabled: bool)
signal sound_toggled(enabled: bool)
signal inspector_close_requested

const Constants = preload("res://src/constants.gd")
const CityState = preload("res://src/city_state.gd")
const Sim = preload("res://src/sim.gd")
const Story = preload("res://src/story.gd")
const Transit = preload("res://src/transit.gd")
const HistoryChart = preload("res://src/history_chart.gd")

const PANEL_BG := Color(0.11, 0.10, 0.11, 0.82)
const PANEL_BORDER := Color(0.85, 0.78, 0.68, 0.36)
const TEXT_MAIN := Color("#f2ede4")
const TEXT_MUTED := Color("#c4baa8")
const TEXT_POS := Color("#88bf8e")
const TEXT_WARN := Color("#e0b368")
const TEXT_NEG := Color("#d97268")
const TEXT_ACCENT := Color("#e6c989")

const OVERLAY_DEFS := [
	{"id": "none", "label": "Карта", "key": ""},
	{"id": "traffic", "label": "Трафик", "key": "T"},
	{"id": "happiness", "label": "Счастье", "key": "H"},
	{"id": "pollution", "label": "Смог", "key": "P"},
	{"id": "services", "label": "Службы", "key": "V"},
	{"id": "transit", "label": "Транспорт", "key": "B"},
]

var _root: Control

# Top metrics
var _cal_label: Label
var _pop_val: Label
var _pop_sub: Label
var _funds_val: Label
var _funds_sub: Label
var _happy_val: Label
var _happy_sub: Label
var _traffic_val: Label
var _traffic_sub: Label
var _services_val: Label
var _services_sub: Label
var _demand_bars: Dictionary = {}
var _speed_buttons: Dictionary = {}

# Left floating widgets
var _overlay_buttons: Dictionary = {}
var _overlay_legend: Label
var _goal_title: Label
var _goal_next: Label
var _goal_bar: ProgressBar
var _goal_note: Label
var _modifiers_label: Label
var _event_log_label: Label

# Right inspector
var _insp_title: Label
var _insp_coords: Label
var _insp_body: Label
var _insp_close_btn: Button

# Bottom dock
var _status_label: Label
var _tool_buttons: Dictionary = {}
var _tool_hint: Label

# Modals
var _modal_budget: Control
var _tax_slider: HSlider
var _tax_val_label: Label
var _bud_labels: Dictionary = {}
var _bud_mods_label: Label
var _history_chart: HistoryChart
var _hist_caption_label: Label

var _modal_save: Control
var _save_status_label: Label
var _btn_sound: Button
var _dc_btn: Button
var _q_btns: Array = []

var _modal_help: Control

var _modal_event: Control
var _event_heading: Label
var _event_text: Label
var _event_choices_box: VBoxContainer
var _event_shown_id: String = ""
var _vignette_rect: ColorRect
var _modal_intro: Control
var _insp_panel: PanelContainer
var _goal_panel: PanelContainer
var _top_panel: PanelContainer
var _left_stack: VBoxContainer
var _ov_panel: PanelContainer
var _top_scroll: ScrollContainer
var _ov_scroll: ScrollContainer
var _dock_scroll: ScrollContainer
var _modal_cards: Array = []
var _compact_btns: Array = []
var _is_compact_layout: bool = false
var _is_landscape_phone: bool = false
var _last_city: Dictionary = {}


func _ready() -> void:
	name = "HudLayer"
	_build_ui()
	var vp := get_viewport()
	if vp != null:
		vp.size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()


func _panel_style(bg: Color = PANEL_BG, border: Color = PANEL_BORDER, radius: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _label(text_str: String, size: int = 12, col: Color = TEXT_MAIN) -> Label:
	var l := Label.new()
	l.text = text_str
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _btn(text_str: String, size: int = 12, toggle: bool = false, tip: String = "") -> Button:
	var b := Button.new()
	b.text = text_str
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = toggle
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", TEXT_MAIN)
	b.add_theme_stylebox_override("normal", _panel_style(Color(0.18, 0.16, 0.17, 0.85), Color(0.85, 0.78, 0.68, 0.28), 6))
	b.add_theme_stylebox_override("hover", _panel_style(Color(0.28, 0.25, 0.24, 0.92), Color(0.90, 0.80, 0.60, 0.55), 6))
	b.add_theme_stylebox_override("pressed", _panel_style(Color(0.36, 0.29, 0.22, 0.95), Color(0.92, 0.79, 0.52, 0.85), 6))
	return b


func _make_metric_card(parent: Node, title: String) -> Dictionary:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _panel_style(Color(0.14, 0.13, 0.14, 0.75), Color(0.85, 0.78, 0.68, 0.22), 6))
	parent.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	box.add_child(v)
	var lbl := _label(title, 10, TEXT_MUTED)
	var val := _label("0", 14, TEXT_MAIN)
	var sub := _label("", 10, TEXT_MUTED)
	v.add_child(lbl)
	v.add_child(val)
	v.add_child(sub)
	return {"val": val, "sub": sub}


func _make_demand_col(parent: Node, key: String, bar_col: Color, tip: String) -> void:
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.tooltip_text = tip
	parent.add_child(v)

	var track := Control.new()
	track.custom_minimum_size = Vector2(12, 34)
	v.add_child(track)

	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.23, 0.24, 0.85)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	track.add_child(bg)

	var mid := ColorRect.new()
	mid.color = Color(0.85, 0.78, 0.68, 0.45)
	mid.anchor_left = 0.0
	mid.anchor_right = 1.0
	mid.anchor_top = 0.5
	mid.anchor_bottom = 0.5
	mid.offset_top = -0.5
	mid.offset_bottom = 0.5
	track.add_child(mid)

	var fill := ColorRect.new()
	fill.color = bar_col
	fill.anchor_left = 0.0
	fill.anchor_right = 1.0
	fill.anchor_top = 0.5
	fill.anchor_bottom = 0.5
	track.add_child(fill)

	var lbl := _label(key, 10, TEXT_MUTED)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(lbl)
	_demand_bars[key] = fill


func _make_modal_backdrop(title_str: String, width_px: float = 460.0, show_close: bool = true) -> Dictionary:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.05, 0.04, 0.06, 0.60)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.visible = false
	_root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	backdrop.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(width_px, 0.0)
	card.add_theme_stylebox_override("panel", _panel_style(Color(0.12, 0.11, 0.12, 0.96), Color(0.88, 0.79, 0.64, 0.50), 10))
	center.add_child(card)
	var outer_v := VBoxContainer.new()
	outer_v.add_theme_constant_override("separation", 8)
	card.add_child(outer_v)

	var head := HBoxContainer.new()
	outer_v.add_child(head)
	var heading := _label(title_str, 16, TEXT_ACCENT)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(heading)

	if show_close:
		var close_btn := _btn("×", 14, false, "Закрыть")
		close_btn.pressed.connect(func() -> void:
			backdrop.visible = false
			if backdrop == _modal_intro:
				intro_dismissed.emit()
		)
		head.add_child(close_btn)
		backdrop.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton:
				var mb := ev as InputEventMouseButton
				if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
					if not card.get_global_rect().has_point(mb.global_position):
						backdrop.visible = false
						if backdrop == _modal_intro:
							intro_dismissed.emit()
		)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	outer_v.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	_modal_cards.append({"backdrop": backdrop, "card": card, "scroll": scroll, "body": vbox, "default_w": width_px})

	return {"backdrop": backdrop, "heading": heading, "body": vbox}


func _build_ui() -> void:
	_vignette_rect = ColorRect.new()
	_vignette_rect.name = "SunsetVignette"
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v_shader := Shader.new()
	v_shader.code = """
shader_type canvas_item;

void fragment() {
	vec2 d = (UV - vec2(0.5)) * vec2(1.15, 1.05);
	float dist = clamp(length(d) * 1.45, 0.0, 1.0);
	float vig = smoothstep(0.45, 1.0, dist);
	COLOR = vec4(0.11, 0.08, 0.08, vig * 0.30);
}
"""
	var v_mat := ShaderMaterial.new()
	v_mat.shader = v_shader
	_vignette_rect.material = v_mat
	add_child(_vignette_rect)

	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_top_bar()
	_build_left_stack()
	_build_inspector()
	_build_bottom_dock()
	_build_modals()


func set_vignette_visible(is_on: bool) -> void:
	if _vignette_rect != null:
		_vignette_rect.visible = is_on


static func get_inspector_layout(compact: bool, landscape_phone: bool = false) -> Dictionary:
	if compact:
		var bottom_off: float = -104.0 if landscape_phone else -174.0
		return {
			"anchor_left": 0.0,
			"anchor_right": 1.0,
			"anchor_top": 1.0,
			"anchor_bottom": 1.0,
			"offset_left": 10.0,
			"offset_right": -10.0,
			"offset_top": bottom_off,
			"offset_bottom": bottom_off,
			"grow_vertical": Control.GROW_DIRECTION_BEGIN,
			"min_width": 0.0,
		}
	return {
		"anchor_left": 1.0,
		"anchor_right": 1.0,
		"anchor_top": 0.0,
		"anchor_bottom": 0.0,
		"offset_left": -266.0,
		"offset_right": -10.0,
		"offset_top": 94.0,
		"offset_bottom": 94.0,
		"grow_vertical": Control.GROW_DIRECTION_END,
		"min_width": 256.0,
	}


func _fit_modal_scrolls() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var sz: Vector2 = vp.get_visible_rect().size
	var max_h: float = maxf(120.0, sz.y - 110.0)
	for mc in _modal_cards:
		var card: PanelContainer = mc.card
		var scroll: ScrollContainer = mc.scroll
		var body: VBoxContainer = mc.body
		if is_instance_valid(card):
			card.custom_minimum_size.x = minf(float(mc.default_w), maxf(240.0, sz.x - 24.0))
		if is_instance_valid(scroll) and is_instance_valid(body):
			var content_h: float = body.get_combined_minimum_size().y + 6.0
			scroll.custom_minimum_size.y = minf(maxf(80.0, content_h), max_h)


func _apply_responsive_layout() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var sz: Vector2 = vp.get_visible_rect().size
	_is_landscape_phone = (sz.x >= 500.0 and sz.y < 460.0)
	_is_compact_layout = (sz.x < 860.0) or (sz.y > sz.x * 1.15) or _is_landscape_phone
	var btn_h: float = 34.0 if _is_landscape_phone else (38.0 if _is_compact_layout else 0.0)

	for b in _tool_buttons.values():
		(b as Button).custom_minimum_size.y = btn_h
	for ob in _overlay_buttons.values():
		(ob as Button).custom_minimum_size.y = btn_h
	for sb in _speed_buttons.values():
		(sb as Button).custom_minimum_size.y = btn_h
	for cb in _compact_btns:
		if is_instance_valid(cb):
			(cb as Button).custom_minimum_size.y = btn_h

	if _top_panel != null:
		_top_panel.offset_bottom = 86.0 if _is_landscape_phone else (96.0 if _is_compact_layout else 88.0)
	if _left_stack != null:
		_left_stack.position = Vector2(10.0, 92.0 if _is_landscape_phone else (102.0 if _is_compact_layout else 94.0))
	if _dock_scroll != null:
		var dock_w: float = minf(sz.x - 42.0, 1236.0)
		var dock_h: float = 76.0 if _is_landscape_phone else (104.0 if _is_compact_layout else 82.0)
		_dock_scroll.custom_minimum_size = Vector2(dock_w, dock_h)
	if _ov_scroll != null:
		var ov_w: float = minf(sz.x - 42.0, 340.0 if _is_compact_layout else 520.0)
		var ov_h: float = 46.0 if _is_landscape_phone else (54.0 if _is_compact_layout else 36.0)
		_ov_scroll.custom_minimum_size = Vector2(ov_w, ov_h)
	if _goal_panel != null:
		_goal_panel.custom_minimum_size = Vector2(minf(sz.x - 20.0, 236.0) if _is_compact_layout else 256.0, 0.0)
		_goal_panel.visible = not _is_landscape_phone
	if _event_log_label != null:
		_event_log_label.visible = not _is_compact_layout
	if _tool_hint != null:
		_tool_hint.visible = not _is_compact_layout
	if _insp_panel != null:
		var lay := get_inspector_layout(_is_compact_layout, _is_landscape_phone)
		_insp_panel.anchor_left = float(lay.anchor_left)
		_insp_panel.anchor_right = float(lay.anchor_right)
		_insp_panel.anchor_top = float(lay.anchor_top)
		_insp_panel.anchor_bottom = float(lay.anchor_bottom)
		_insp_panel.offset_left = float(lay.offset_left)
		_insp_panel.offset_right = float(lay.offset_right)
		_insp_panel.offset_top = float(lay.offset_top)
		_insp_panel.offset_bottom = float(lay.offset_bottom)
		_insp_panel.grow_vertical = int(lay.grow_vertical)
		_insp_panel.custom_minimum_size = Vector2(float(lay.min_width), 0.0)

	_fit_modal_scrolls()


func _build_top_bar() -> void:
	_top_panel = PanelContainer.new()
	_top_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_panel.offset_left = 10.0
	_top_panel.offset_top = 8.0
	_top_panel.offset_right = -10.0
	_top_panel.offset_bottom = 88.0
	_top_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_top_panel.add_theme_stylebox_override("panel", _panel_style())
	_root.add_child(_top_panel)

	_top_scroll = ScrollContainer.new()
	_top_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_top_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_top_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_panel.add_child(_top_scroll)

	var hbox := HBoxContainer.new()
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override("separation", 8)
	_top_scroll.add_child(hbox)

	# Brand + calendar
	var brand_v := VBoxContainer.new()
	brand_v.alignment = BoxContainer.ALIGNMENT_CENTER
	brand_v.add_theme_constant_override("separation", 0)
	brand_v.add_child(_label("Sunvale 3D", 15, TEXT_ACCENT))
	_cal_label = _label("Янв 2026", 11, TEXT_MUTED)
	brand_v.add_child(_cal_label)
	hbox.add_child(brand_v)

	# Metrics
	var m_pop := _make_metric_card(hbox, "Население")
	_pop_val = m_pop.val
	_pop_sub = m_pop.sub
	var m_funds := _make_metric_card(hbox, "Казна")
	_funds_val = m_funds.val
	_funds_sub = m_funds.sub
	var m_hap := _make_metric_card(hbox, "Счастье")
	_happy_val = m_hap.val
	_happy_sub = m_hap.sub
	var m_tr := _make_metric_card(hbox, "Трафик")
	_traffic_val = m_tr.val
	_traffic_sub = m_tr.sub
	var m_srv := _make_metric_card(hbox, "Службы ⚡/✚")
	_services_val = m_srv.val
	_services_sub = m_srv.sub

	# RCI demand bars
	var dem_box := HBoxContainer.new()
	dem_box.add_theme_constant_override("separation", 5)
	_make_demand_col(dem_box, "R", Color("#6a9e62"), "Спрос на жильё")
	_make_demand_col(dem_box, "C", Color("#6d91ad"), "Спрос на коммерцию")
	_make_demand_col(dem_box, "I", Color("#c28a5e"), "Спрос на заводы")
	hbox.add_child(dem_box)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(spacer)

	# Speed controls
	var spd_box := HBoxContainer.new()
	spd_box.add_theme_constant_override("separation", 3)
	hbox.add_child(spd_box)
	for sp_def in [{"s": 0, "t": "Пауза"}, {"s": 1, "t": "1x"}, {"s": 2, "t": "2x"}, {"s": 4, "t": "4x"}]:
		var s_val: int = int(sp_def.s)
		var b := _btn(str(sp_def.t), 11, true)
		b.pressed.connect(func() -> void: speed_selected.emit(s_val))
		spd_box.add_child(b)
		_speed_buttons[s_val] = b

	var btn_step := _btn("+1 мес", 11, false, "Шаг на 1 месяц [M]")
	btn_step.pressed.connect(func() -> void: step_month_requested.emit())
	spd_box.add_child(btn_step)
	_compact_btns.append(btn_step)

	var btn_budget := _btn("Бюджет", 11, false, "Налоги и бюджет")
	btn_budget.pressed.connect(func() -> void: open_modal(_modal_budget))
	hbox.add_child(btn_budget)
	_compact_btns.append(btn_budget)

	var btn_city := _btn("Город", 11, false, "Сохранить, загрузить, новая карта")
	btn_city.pressed.connect(func() -> void: open_modal(_modal_save))
	hbox.add_child(btn_city)
	_compact_btns.append(btn_city)

	_btn_sound = _btn("Звук", 11, true, "Включить или выключить звук и эмбиент")
	_btn_sound.button_pressed = true
	_btn_sound.toggled.connect(func(on: bool) -> void:
		_btn_sound.text = "Звук" if on else "Тихо"
		sound_toggled.emit(on)
	)
	hbox.add_child(_btn_sound)
	_compact_btns.append(_btn_sound)

	var btn_help := _btn("?", 12, false, "Руководство мэра")
	btn_help.pressed.connect(func() -> void: open_modal(_modal_help))
	hbox.add_child(btn_help)
	_compact_btns.append(btn_help)


func _build_left_stack() -> void:
	_left_stack = VBoxContainer.new()
	_left_stack.position = Vector2(10.0, 94.0)
	_left_stack.add_theme_constant_override("separation", 6)
	_left_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_left_stack)

	# 3D overlays panel
	_ov_panel = PanelContainer.new()
	_ov_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_ov_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_ov_panel.add_theme_stylebox_override("panel", _panel_style())
	_left_stack.add_child(_ov_panel)
	var ov_v := VBoxContainer.new()
	ov_v.add_theme_constant_override("separation", 4)
	_ov_panel.add_child(ov_v)
	_ov_scroll = ScrollContainer.new()
	_ov_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_ov_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ov_v.add_child(_ov_scroll)
	var ov_row := HBoxContainer.new()
	ov_row.add_theme_constant_override("separation", 3)
	_ov_scroll.add_child(ov_row)
	for odef in OVERLAY_DEFS:
		var oid: String = str(odef.id)
		var okey: String = str(odef.key)
		var tip_str := "Клавиша %s" % okey if not okey.is_empty() else "Обычный 3D-вид"
		var b := _btn(str(odef.label), 11, true, tip_str)
		b.pressed.connect(func() -> void: overlay_selected.emit(oid))
		ov_row.add_child(b)
		_overlay_buttons[oid] = b
	_overlay_legend = _label("", 10, TEXT_MUTED)
	_overlay_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_overlay_legend.visible = false
	ov_v.add_child(_overlay_legend)

	# Camera controls
	var cam_panel := PanelContainer.new()
	cam_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cam_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	cam_panel.add_theme_stylebox_override("panel", _panel_style())
	_left_stack.add_child(cam_panel)
	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 4)
	cam_panel.add_child(cam_row)
	var b_focus := _btn("К городу [F]", 11)
	b_focus.pressed.connect(func() -> void: focus_city_requested.emit())
	cam_row.add_child(b_focus)
	_compact_btns.append(b_focus)
	var b_fit := _btn("Вся карта [G]", 11)
	b_fit.pressed.connect(func() -> void: fit_map_requested.emit())
	cam_row.add_child(b_fit)
	_compact_btns.append(b_fit)
	var b_zin := _btn("+", 11, false, "Приблизить")
	b_zin.pressed.connect(func() -> void: zoom_requested.emit(0.84))
	cam_row.add_child(b_zin)
	_compact_btns.append(b_zin)
	var b_zout := _btn("−", 11, false, "Отдалить")
	b_zout.pressed.connect(func() -> void: zoom_requested.emit(1.18))
	cam_row.add_child(b_zout)
	_compact_btns.append(b_zout)

	# Goal / Mayor's mandate card
	_goal_panel = PanelContainer.new()
	_goal_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_goal_panel.custom_minimum_size = Vector2(256.0, 0.0)
	_goal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_goal_panel.add_theme_stylebox_override("panel", _panel_style())
	_left_stack.add_child(_goal_panel)
	var gv := VBoxContainer.new()
	gv.add_theme_constant_override("separation", 4)
	_goal_panel.add_child(gv)

	var gh := HBoxContainer.new()
	gv.add_child(gh)
	_goal_title = _label("Хутор", 13, TEXT_ACCENT)
	_goal_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gh.add_child(_goal_title)
	_goal_next = _label("→ Посёлок", 11, TEXT_MUTED)
	gh.add_child(_goal_next)

	_goal_bar = ProgressBar.new()
	_goal_bar.min_value = 0.0
	_goal_bar.max_value = 100.0
	_goal_bar.show_percentage = false
	_goal_bar.custom_minimum_size = Vector2(0.0, 8.0)
	gv.add_child(_goal_bar)

	_goal_note = _label("Цель: население 60 — грант $250", 11, TEXT_MAIN)
	_goal_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gv.add_child(_goal_note)

	_modifiers_label = _label("", 10, TEXT_ACCENT)
	_modifiers_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_modifiers_label.visible = false
	gv.add_child(_modifiers_label)

	_event_log_label = _label("", 10, TEXT_MUTED)
	_event_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gv.add_child(_event_log_label)


func _build_inspector() -> void:
	_insp_panel = PanelContainer.new()
	_insp_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_insp_panel.offset_left = -266.0
	_insp_panel.offset_right = -10.0
	_insp_panel.offset_top = 94.0
	_insp_panel.custom_minimum_size = Vector2(256.0, 0.0)
	_insp_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_insp_panel.add_theme_stylebox_override("panel", _panel_style())
	_root.add_child(_insp_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_insp_panel.add_child(v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	_insp_title = _label("Выберите клетку", 13, TEXT_ACCENT)
	_insp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_insp_title)
	_insp_coords = _label("—", 11, TEXT_MUTED)
	head.add_child(_insp_coords)
	_insp_close_btn = _btn("×", 11, false, "Закрыть инспектор")
	_insp_close_btn.pressed.connect(func() -> void: inspector_close_requested.emit())
	head.add_child(_insp_close_btn)

	_insp_body = _label("Наведите или кликните клетку инструментом «Осмотр».", 11, TEXT_MAIN)
	_insp_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_insp_body)


func _build_bottom_dock() -> void:
	var bottom_v := VBoxContainer.new()
	bottom_v.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_v.offset_left = 10.0
	bottom_v.offset_right = -10.0
	bottom_v.offset_top = -172.0
	bottom_v.offset_bottom = -8.0
	bottom_v.alignment = BoxContainer.ALIGNMENT_END
	bottom_v.add_theme_constant_override("separation", 5)
	bottom_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bottom_v)

	_status_label = _label("", 13, TEXT_ACCENT)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.visible = false
	bottom_v.add_child(_status_label)

	var dock_center := CenterContainer.new()
	dock_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_v.add_child(dock_center)

	var dock_panel := PanelContainer.new()
	dock_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	dock_panel.add_theme_stylebox_override("panel", _panel_style())
	dock_center.add_child(dock_panel)

	_dock_scroll = ScrollContainer.new()
	_dock_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_dock_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dock_panel.add_child(_dock_scroll)

	var dock_v := VBoxContainer.new()
	dock_v.add_theme_constant_override("separation", 4)
	_dock_scroll.add_child(dock_v)
	var dock_h := HBoxContainer.new()
	dock_h.alignment = BoxContainer.ALIGNMENT_CENTER
	dock_h.add_theme_constant_override("separation", 4)
	dock_v.add_child(dock_h)

	for tool_id in Constants.TOOL_ORDER:
		var tid: String = str(tool_id)
		var meta: Dictionary = Constants.TOOL_META.get(tid, {})
		var cost_val: int = int(meta.get("cost", 0))
		var txt := "[%s] %s%s" % [
			str(meta.get("shortcut", "")),
			str(meta.get("label", tid)),
			(" $%d" % cost_val) if cost_val > 0 else "",
		]
		var b := _btn(txt, 11, true, str(meta.get("description", "")))
		b.pressed.connect(func() -> void: tool_selected.emit(tid))
		dock_h.add_child(b)
		_tool_buttons[tid] = b

	var tr_h := HBoxContainer.new()
	tr_h.alignment = BoxContainer.ALIGNMENT_CENTER
	tr_h.add_theme_constant_override("separation", 5)
	dock_v.add_child(tr_h)
	tr_h.add_child(_label("Дороги и транспорт:", 10, TEXT_MUTED))
	for tr_def in [
		{"id": "avenue", "txt": "Авеню $30", "tip": "Широкая дорога (пропуск. 80, $2/мес). Можно улучшать улицу."},
		{"id": "highway", "txt": "Шоссе $50", "tip": "Магистраль с разделителем (пропуск. 130, $4/мес)."},
		{"id": "bus_stop", "txt": "Автобус $60 [Городок]", "tip": "Остановка автобуса (откр. на «Городке», 360 жит.)."},
		{"id": "tram_stop", "txt": "Трамвай $120 [Город]", "tip": "Остановка трамвая (откр. на «Городе», 700 жит.)."},
	]:
		var xid: String = str(tr_def.id)
		var xb := _btn(str(tr_def.txt), 10, true, str(tr_def.tip))
		xb.pressed.connect(func() -> void: tool_selected.emit(xid))
		tr_h.add_child(xb)
		_tool_buttons[xid] = xb

	_tool_hint = _label("Осмотр клетки · ПКМ: орбита · СКМ/Shift+ПКМ/WASD: панорама · Колесо: зум · Q/E: поворот", 11, TEXT_MUTED)
	_tool_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom_v.add_child(_tool_hint)


func _build_modals() -> void:
	# Budget modal
	var bm := _make_modal_backdrop("Бюджет и налоги", 440.0, true)
	_modal_budget = bm.backdrop
	var bb: VBoxContainer = bm.body

	var tax_row := HBoxContainer.new()
	bb.add_child(tax_row)
	var tax_lbl := _label("Ставка налога", 12, TEXT_MAIN)
	tax_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tax_row.add_child(tax_lbl)
	_tax_val_label = _label("9%", 14, TEXT_ACCENT)
	tax_row.add_child(_tax_val_label)

	_tax_slider = HSlider.new()
	_tax_slider.min_value = 3.0
	_tax_slider.max_value = 18.0
	_tax_slider.step = 1.0
	_tax_slider.value = 9.0
	_tax_slider.value_changed.connect(func(v: float) -> void: tax_rate_changed.emit(int(roundf(v))))
	bb.add_child(_tax_slider)

	var note := _label("Низкие налоги повышают счастье и спрос; высокие пополняют казну, но снижают довольство.", 11, TEXT_MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bb.add_child(note)

	for row_def in [
		{"k": "res", "t": "Налог с жилья"},
		{"k": "com", "t": "Налог с коммерции"},
		{"k": "ind", "t": "Налог с заводов"},
		{"k": "tr_rev", "t": "Билеты транспорта"},
		{"k": "rev", "t": "Всего доходов"},
		{"k": "road", "t": "Дороги и мосты"},
		{"k": "park", "t": "Парки"},
		{"k": "srv", "t": "Ветряки и клиники"},
		{"k": "tr_upk", "t": "Содержание транспорта"},
		{"k": "tr_net", "t": "Итог транспорта"},
		{"k": "debt", "t": "Проценты по долгу"},
		{"k": "upkeep", "t": "Всего расходов"},
		{"k": "net", "t": "Чистый поток / мес"},
	]:
		var lr := HBoxContainer.new()
		bb.add_child(lr)
		var kl := _label(str(row_def.t), 12, TEXT_MAIN if row_def.k in ["rev", "upkeep", "net"] else TEXT_MUTED)
		kl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lr.add_child(kl)
		var vl := _label("$0", 12, TEXT_MAIN)
		lr.add_child(vl)
		_bud_labels[str(row_def.k)] = vl

	_bud_mods_label = _label("", 10, TEXT_ACCENT)
	_bud_mods_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bud_mods_label.visible = false
	bb.add_child(_bud_mods_label)

	bb.add_child(HSeparator.new())
	var hist_head := HBoxContainer.new()
	bb.add_child(hist_head)
	var hist_title := _label("Динамика за 36 мес", 11, TEXT_ACCENT)
	hist_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hist_head.add_child(hist_title)
	_hist_caption_label = _label("Население · Казна", 10, TEXT_MUTED)
	hist_head.add_child(_hist_caption_label)
	_history_chart = HistoryChart.new()
	_history_chart.custom_minimum_size = Vector2(0.0, 68.0)
	bb.add_child(_history_chart)

	# Save / City modal
	var sm := _make_modal_backdrop("Город и сохранения", 400.0, true)
	_modal_save = sm.backdrop
	var sb: VBoxContainer = sm.body
	var snote := _label("Автосохранение каждые 15 секунд в user://sunvale_save.json.", 11, TEXT_MUTED)
	snote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sb.add_child(snote)
	var sg := GridContainer.new()
	sg.columns = 2
	sg.add_theme_constant_override("h_separation", 8)
	sg.add_theme_constant_override("v_separation", 8)
	sb.add_child(sg)
	var b_save := _btn("Сохранить", 12)
	b_save.pressed.connect(func() -> void: save_requested.emit())
	sg.add_child(b_save)
	var b_load := _btn("Загрузить", 12)
	b_load.pressed.connect(func() -> void: load_requested.emit())
	sg.add_child(b_load)
	var b_story := _btn("Сюжетный старт", 12)
	b_story.pressed.connect(func() -> void:
		_modal_save.visible = false
		new_story_requested.emit()
	)
	sg.add_child(b_story)
	var b_starter := _btn("Готовый посёлок", 12)
	b_starter.pressed.connect(func() -> void:
		_modal_save.visible = false
		new_starter_requested.emit()
	)
	sg.add_child(b_starter)
	var b_rand := _btn("Новая карта", 12)
	b_rand.pressed.connect(func() -> void:
		_modal_save.visible = false
		new_random_requested.emit()
	)
	sg.add_child(b_rand)

	var q_sep := HSeparator.new()
	sb.add_child(q_sep)
	sb.add_child(_label("Качество графики", 12, TEXT_ACCENT))
	var q_row := HBoxContainer.new()
	q_row.add_theme_constant_override("separation", 6)
	sb.add_child(q_row)
	var q_defs := [{"lvl": 0, "t": "Низкое"}, {"lvl": 1, "t": "Среднее"}, {"lvl": 2, "t": "Высокое"}]
	_q_btns.clear()
	for qd in q_defs:
		var qlvl: int = int(qd.lvl)
		var qb := _btn(str(qd.t), 11, true)
		qb.button_pressed = (qlvl == 2)
		qb.pressed.connect(func() -> void:
			set_quality_selection(qlvl)
			quality_changed.emit(qlvl)
		)
		q_row.add_child(qb)
		_q_btns.append(qb)

	_dc_btn = _btn("Цикл дня и заката: вкл", 11, true, "Плавный цикл суток или постоянный мягкий закат")
	_dc_btn.button_pressed = true
	_dc_btn.toggled.connect(func(on: bool) -> void:
		_dc_btn.text = "Цикл дня и заката: вкл" if on else "Цикл дня и заката: выкл (закат)"
		day_cycle_toggled.emit(on)
	)
	sb.add_child(_dc_btn)

	_save_status_label = _label("", 11, TEXT_POS)
	sb.add_child(_save_status_label)

	# Help modal
	var hm := _make_modal_backdrop("Sunvale — руководство мэра", 560.0, true)
	_modal_help = hm.backdrop
	var hb: VBoxContainer = hm.body
	var help_text := (
		"1. Дороги и внешняя связь: дорога обязана быть подключена к региональной дороге у края карты («← Внешний мир»). Через реку строится мост ($60).\n"
		+ "2. Зоны R / C / I: растут только при доступе к подключённой дорожной сети. Следите за спросом и безработицей.\n"
		+ "3. Службы: ветряк (радиус 5, мощность 240) нужен для роста выше ур. 1; клиника (радиус 4, лимит 300) повышает счастье жилья.\n"
		+ "4. Дороги и транспорт: Авеню ($30, проп. 80) и Шоссе ($50, проп. 130) можно тянуть линией поверх улиц (списывается разница). Автобус открывается на «Городке» (360 жит.), трамвай — на «Городе» (700 жит.).\n"
		+ "5. Цели и события: рост населения открывает статусы (60–1200) и гранты. Каждые ~6 месяцев город ставит вас перед выбором.\n"
		+ "6. Счастье, смог, трафик: держите заводы подальше от жилья или прикрывайте парками. Слои: T / H / P / V / B.\n"
		+ "7. Казна и долг: при уходе в минус начисляются проценты (2%/мес), падает счастье и останавливается рост зон.\n"
		+ "8. Настройки: «Город» — сохранения, цикл дня/заката и качество графики; кнопка «Звук / Тихо» — звук и эмбиент.\n\n"
		+ "Клавиши (работают в RU/EN раскладке): 1–9/X инструменты · Esc закрыть/осмотр · Пробел пауза · M +1 мес · T/H/P/V/B слои · F к городу · G вся карта · +/− зум · ПКМ орбита · WASD/СКМ/Shift+ЛКМ панорама · Q/E поворот · Ctrl+Shift+N новая карта."
	)
	var hl := _label(help_text, 12, TEXT_MAIN)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hb.add_child(hl)
	var h_ok := _btn("Строить город", 12)
	h_ok.pressed.connect(func() -> void: _modal_help.visible = false)
	hb.add_child(h_ok)

	# City Event modal (no close button — requires a decision)
	var em := _make_modal_backdrop("Событие в городе", 460.0, false)
	_modal_event = em.backdrop
	_event_heading = em.heading
	var eb: VBoxContainer = em.body
	_event_text = _label("", 12, TEXT_MAIN)
	_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	eb.add_child(_event_text)
	_event_choices_box = VBoxContainer.new()
	_event_choices_box.add_theme_constant_override("separation", 6)
	eb.add_child(_event_choices_box)
	eb.add_child(_label("Время в городе остановлено, пока вы не примете решение.", 11, TEXT_MUTED))

	# Skippable Story Intro modal (Issue #5)
	var im := _make_modal_backdrop(Story.INTRO_TITLE, 520.0, true)
	_modal_intro = im.backdrop
	var ib: VBoxContainer = im.body
	var intro_lbl := _label(Story.INTRO_TEXT, 12, TEXT_MAIN)
	intro_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ib.add_child(intro_lbl)
	var i_btns := HBoxContainer.new()
	i_btns.add_theme_constant_override("separation", 8)
	ib.add_child(i_btns)
	var b_start := _btn("Начать основание", 12)
	b_start.pressed.connect(func() -> void:
		_modal_intro.visible = false
		intro_dismissed.emit()
	)
	i_btns.add_child(b_start)
	var b_skip := _btn("Пропустить", 12)
	b_skip.pressed.connect(func() -> void:
		_modal_intro.visible = false
		intro_dismissed.emit()
	)
	i_btns.add_child(b_skip)


func open_modal(target: Control) -> void:
	if target == null:
		return
	if _modal_event != null and _modal_event.visible:
		return
	for m in [_modal_budget, _modal_save, _modal_help, _modal_intro]:
		if m != null and m != target and m.visible:
			m.visible = false
	target.visible = true
	if target == _modal_budget and not _last_city.is_empty():
		_refresh_budget_modal(_last_city)
	_fit_modal_scrolls()


func show_story_intro() -> void:
	if _modal_intro != null:
		open_modal(_modal_intro)


func is_intro_open() -> bool:
	return _modal_intro != null and _modal_intro.visible


func has_open_modal() -> bool:
	for m in [_modal_budget, _modal_save, _modal_help, _modal_intro, _modal_event]:
		if m != null and m.visible:
			return true
	return false


func close_all_modals(emit_intro: bool = true) -> bool:
	var closed := false
	for m in [_modal_budget, _modal_save, _modal_help, _modal_intro]:
		if m != null and m.visible:
			m.visible = false
			if m == _modal_intro and emit_intro:
				intro_dismissed.emit()
			closed = true
	return closed


func set_save_status(msg: String) -> void:
	if _save_status_label != null:
		_save_status_label.text = msg


func set_quality_selection(level: int) -> void:
	var clamped: int = clampi(level, 0, 2)
	for i in range(_q_btns.size()):
		var b: Button = _q_btns[i]
		b.set_pressed_no_signal(i == clamped)


func set_day_cycle_selection(enabled: bool) -> void:
	if _dc_btn != null:
		_dc_btn.set_pressed_no_signal(enabled)
		_dc_btn.text = "Цикл дня и заката: вкл" if enabled else "Цикл дня и заката: выкл (закат)"


func set_sound_selection(enabled: bool) -> void:
	if _btn_sound != null:
		_btn_sound.set_pressed_no_signal(enabled)
		_btn_sound.text = "Звук" if enabled else "Тихо"


static func format_modifiers_text(city: Dictionary) -> String:
	var mods: Array = city.get("modifiers", [])
	if mods.is_empty():
		return ""
	var parts: Array = []
	for m in mods:
		if not (m is Dictionary):
			continue
		var md: Dictionary = m
		var hap: int = int(md.get("happiness", 0))
		var left: int = int(md.get("months_left", md.get("monthsLeft", 0)))
		var sign_s: String = "+" if hap >= 0 else ""
		parts.append("%s (%s%d, %d мес)" % [str(md.get("label", "Событие")), sign_s, hap, left])
	if parts.is_empty():
		return ""
	return "Эффекты: " + " · ".join(parts)


func _set_demand_bar(key: String, val: int) -> void:
	if not _demand_bars.has(key):
		return
	var fill: ColorRect = _demand_bars[key]
	var pct: float = clampf(absf(float(val)) / 100.0, 0.0, 1.0) * 0.5
	if val >= 0:
		fill.anchor_top = 0.5 - pct
		fill.anchor_bottom = 0.5
	else:
		fill.anchor_top = 0.5
		fill.anchor_bottom = 0.5 + pct


func _overlay_legend_text(overlay_id: String) -> String:
	match overlay_id:
		Constants.OVERLAYS.TRAFFIC:
			return "Зелёный: свободно · Жёлтый: плотно · Красный: пробка · Серый: нет связи"
		Constants.OVERLAYS.HAPPINESS:
			return "Зелёный ≥70% · Жёлтый 45–69% · Красный <45%"
		Constants.OVERLAYS.POLLUTION:
			return "Высота и плотность дымки — уровень промышленного смога"
		Constants.OVERLAYS.SERVICES:
			return "Золото: свет · Голубой: клиника · Бирюза: оба · Красный: перегрузка"
		Constants.OVERLAYS.TRANSIT:
			return "Бирюза: покрытие транспорта · Зелёные/синие круги: автобус / трамвай"
	return ""


func _format_tile_name(tile: Dictionary) -> String:
	if tile.type == Constants.TILE_TYPE.EMPTY:
		if tile.terrain == Constants.TERRAIN.WATER:
			return "Река"
		if tile.terrain == Constants.TERRAIN.FOREST:
			return "Лес"
		return "Луг"
	match tile.type:
		Constants.TILE_TYPE.ROAD:
			if bool(tile.get("outside_connection", false)):
				return "Внешняя дорога"
			var t_idx: int = Transit.get_road_tier(tile)
			return str((Transit.ROAD_TIERS[t_idx] as Dictionary).label)
		Constants.TILE_TYPE.BRIDGE:
			var bt_idx: int = Transit.get_road_tier(tile)
			if bt_idx > 0:
				return "Мост (%s)" % str((Transit.ROAD_TIERS[bt_idx] as Dictionary).label).to_lower()
			return "Мост"
		Constants.TILE_TYPE.RESIDENTIAL:
			return "Жильё (ур. %d)" % int(tile.level)
		Constants.TILE_TYPE.COMMERCIAL:
			return "Коммерция (ур. %d)" % int(tile.level)
		Constants.TILE_TYPE.INDUSTRIAL:
			return "Завод (ур. %d)" % int(tile.level)
		Constants.TILE_TYPE.PARK:
			return "Парк"
		Constants.TILE_TYPE.POWER:
			return "Ветряк ⚡"
		Constants.TILE_TYPE.CLINIC:
			return "Клиника ✚"
	return str(tile.type)


func _growth_blocker_text(city: Dictionary, t: Dictionary) -> String:
	if int(t.level) >= 3:
		return ""
	if not bool(t.connected):
		return "нет связи с миром"
	if int(city.funds) < 0:
		return "казна в долге"
	if int(t.level) >= 1 and not bool(t.powered):
		return "перегрузка сети" if bool(t.power_overload) else "нужен свет"
	if int(t.happiness) < 38:
		return "низкое счастье"
	var local_dem: int = int(city.demand.industrial)
	if t.type == Constants.TILE_TYPE.RESIDENTIAL:
		local_dem = int(city.demand.residential)
	elif t.type == Constants.TILE_TYPE.COMMERCIAL:
		local_dem = int(city.demand.commercial)
	if local_dem <= -10:
		return "низкий спрос"
	var max_cong: float = 0.0
	for d in CityState.DIRS:
		var nb: Variant = CityState.get_tile(city, int(t.x) + d.x, int(t.y) + d.y)
		if CityState.is_road_like(nb):
			max_cong = maxf(max_cong, float(nb.traffic) / float(Transit.get_road_capacity(nb)))
	if max_cong >= 1.85:
		return "сильная пробка"
	return ""


static func format_road_upgrade_hint(tile: Dictionary) -> String:
	if not CityState.is_road_like(tile):
		return ""
	var cur_t: int = Transit.get_road_tier(tile)
	if cur_t >= 2:
		return "Макс. класс дороги"
	var parts: Array = []
	if cur_t < 1:
		parts.append("Авеню +$%d" % Transit.get_road_build_cost(tile, 1))
	parts.append("Шоссе +$%d" % Transit.get_road_build_cost(tile, 2))
	return "Улучшить: " + " / ".join(parts)


func _update_inspector(city: Dictionary, state: Dictionary) -> void:
	var target_var: Variant = state.selected_tile if state.selected_tile != null else state.hover_tile
	if _insp_panel != null:
		_insp_panel.visible = (not _is_compact_layout) or (state.selected_tile != null)
	if target_var == null or not (target_var is Vector2i):
		_insp_title.text = "Выберите клетку"
		_insp_coords.text = "—"
		_insp_body.text = "Кликните клетку инструментом «Осмотр» или тяните мышью, чтобы строить."
		return
	var pos: Vector2i = target_var
	var tile_var: Variant = CityState.get_tile(city, pos.x, pos.y)
	if tile_var == null:
		return
	var t: Dictionary = tile_var
	_insp_title.text = _format_tile_name(t)
	_insp_coords.text = "(%d, %d)" % [int(t.x), int(t.y)]

	var lines: Array = []
	if CityState.is_road_like(t):
		var cap_r: int = Transit.get_road_capacity(t)
		var pct: int = int(roundf(float(t.traffic) / float(cap_r) * 100.0))
		if bool(t.get("outside_connection", false)):
			lines.append("Внешнее соединение (нельзя снести)")
		lines.append("Связь с миром: %s" % ("Да" if bool(t.connected) else "НЕТ (тупик)"))
		lines.append("Загрузка: %d / %d (%d%%)%s" % [int(t.traffic), cap_r, pct, " (ПРОБКА)" if pct >= 85 else ""])
		lines.append("Содержание: $%d/мес" % Transit.get_road_upkeep(t))
		var upg_hint := format_road_upgrade_hint(t)
		if not upg_hint.is_empty():
			lines.append(upg_hint)
		var sk: String = str(t.get("transit_stop", ""))
		if not sk.is_empty():
			lines.append("Остановка: %s" % ("Автобус" if sk == "bus" else "Трамвай"))
	elif t.type != Constants.TILE_TYPE.EMPTY:
		lines.append("Дорога: %s" % ("Подключена" if bool(t.connected) else "Нет связи с миром!"))
		if t.type == Constants.TILE_TYPE.RESIDENTIAL:
			lines.append("Жителей: %d" % int(t.population))
			lines.append("Счастье: %d%%" % int(t.happiness))
			var gb_r := _growth_blocker_text(city, t)
			lines.append("Рост: %s" % ("Макс. уровень" if int(t.level) >= 3 else ("%d%%" % int(t.growth) + ("" if gb_r.is_empty() else " (%s)" % gb_r))))
		elif t.type == Constants.TILE_TYPE.COMMERCIAL or t.type == Constants.TILE_TYPE.INDUSTRIAL:
			lines.append("Рабочих мест: %d" % int(t.jobs))
			lines.append("Счастье: %d%%" % int(t.happiness))
			var gb_ci := _growth_blocker_text(city, t)
			lines.append("Рост: %s" % ("Макс. уровень" if int(t.level) >= 3 else ("%d%%" % int(t.growth) + ("" if gb_ci.is_empty() else " (%s)" % gb_ci))))
		elif t.type == Constants.TILE_TYPE.PARK:
			lines.append("Содержание: $3/мес")
			lines.append("Эффект: +счастье, −смог")
		if t.type == Constants.TILE_TYPE.POWER:
			var cap: int = int(t.service_capacity) if int(t.service_capacity) > 0 else 240
			lines.append("Нагрузка: %d / %d%s" % [int(t.service_load), cap, " (ПЕРЕГРУЗ!)" if bool(t.service_overloaded) else ""])
			lines.append("Радиус: 5 · $14/мес")
		elif t.type == Constants.TILE_TYPE.CLINIC:
			var ccap: int = int(t.service_capacity) if int(t.service_capacity) > 0 else 300
			lines.append("Пациенты: %d / %d%s" % [int(t.service_load), ccap, " (ПЕРЕПОЛНЕНА!)" if bool(t.service_overloaded) else ""])
			lines.append("Радиус: 4 · $18/мес")
		else:
			var pwr_txt: String = "Есть" if bool(t.powered) else ("Перегрузка сети!" if bool(t.power_overload) else "Нет (лимит ур. 1)")
			lines.append("Свет ⚡: %s" % pwr_txt)
			if t.type == Constants.TILE_TYPE.RESIDENTIAL:
				var cl_txt: String = "В радиусе" if bool(t.clinic_covered) else ("Переполнена" if bool(t.clinic_overload) else "Далеко")
				lines.append("Клиника ✚: %s" % cl_txt)
		lines.append("Смог: %d · Парк: +%d" % [int(roundf(float(t.pollution))), int(roundf(float(t.park_bonus)))])
		if bool(t.get("transit_covered", false)):
			lines.append("Транспорт: да (земля +%d)" % int(roundf(float(t.get("land_value_bonus", 0.0)))))
	else:
		lines.append("Смог: %d · Привлекательность: +%d" % [int(roundf(float(t.pollution))), int(roundf(float(t.park_bonus)))])
	_insp_body.text = "\n".join(lines)


func refresh_inspector(city: Dictionary, state: Dictionary) -> void:
	if _insp_panel == null:
		return
	_last_city = city
	_update_inspector(city, state)


func _refresh_budget_modal(city: Dictionary) -> void:
	if _tax_slider == null:
		return
	var budget: Dictionary = city.budget
	var net: int = int(budget.net_income)
	var mods_txt := format_modifiers_text(city)
	_tax_slider.set_value_no_signal(float(int(city.tax_rate)))
	_tax_val_label.text = "%d%%" % int(city.tax_rate)
	var tr_rev_v: int = int(budget.get("transit_revenue", 0))
	var tr_upk_v: int = int(budget.get("transit_upkeep", 0))
	var tr_net_v: int = tr_rev_v - tr_upk_v
	(_bud_labels["res"] as Label).text = "$%d" % int(budget.residential_tax)
	(_bud_labels["com"] as Label).text = "$%d" % int(budget.commercial_tax)
	(_bud_labels["ind"] as Label).text = "$%d" % int(budget.industrial_tax)
	(_bud_labels["tr_rev"] as Label).text = "$%d" % tr_rev_v
	(_bud_labels["rev"] as Label).text = "$%d" % int(budget.total_revenue)
	(_bud_labels["road"] as Label).text = "$%d" % int(budget.road_upkeep)
	(_bud_labels["park"] as Label).text = "$%d" % int(budget.park_upkeep)
	(_bud_labels["srv"] as Label).text = "$%d" % int(budget.service_upkeep)
	(_bud_labels["tr_upk"] as Label).text = "$%d" % tr_upk_v
	var tnl: Label = _bud_labels["tr_net"]
	tnl.text = "%s$%d/мес" % ["+" if tr_net_v >= 0 else "", tr_net_v]
	tnl.add_theme_color_override("font_color", TEXT_POS if tr_net_v > 0 else (TEXT_NEG if tr_net_v < 0 else TEXT_MUTED))
	(_bud_labels["debt"] as Label).text = "$%d" % int(budget.debt_interest)
	(_bud_labels["upkeep"] as Label).text = "$%d" % int(budget.total_upkeep)
	var nl: Label = _bud_labels["net"]
	nl.text = "%s$%d/мес" % ["+" if net >= 0 else "", net]
	nl.add_theme_color_override("font_color", TEXT_POS if net >= 0 else TEXT_NEG)
	if _bud_mods_label != null:
		_bud_mods_label.text = mods_txt
		_bud_mods_label.visible = not mods_txt.is_empty()
	if _history_chart != null:
		var hist: Array = city.get("history", [])
		_history_chart.set_history(hist)
		if _hist_caption_label != null:
			if hist.size() >= 2:
				var last_h: Dictionary = hist[hist.size() - 1]
				_hist_caption_label.text = "Насел. %d (зел.) · $%d (зол.) · %d%% (терр.)" % [int(last_h.get("population", 0)), int(last_h.get("funds", 0)), int(last_h.get("happiness", 70))]
			else:
				_hist_caption_label.text = "Накопится со 2-го месяца"


func refresh(city: Dictionary, state: Dictionary) -> void:
	if _cal_label == null:
		return
	_last_city = city
	var metrics: Dictionary = city.metrics
	var budget: Dictionary = city.budget
	var demand: Dictionary = city.demand

	var cal_txt := Sim.format_calendar(int(city.tick))
	if Sim.get_pending_event(city) != null:
		cal_txt += " · Событие"
	elif bool(state.get("paused", false)):
		cal_txt += " · Пауза"
	_cal_label.text = cal_txt
	_pop_val.text = "%d" % int(metrics.population)
	_pop_sub.text = "%d раб. мест" % int(metrics.total_jobs)

	_funds_val.text = "$%d" % int(city.funds)
	var net: int = int(budget.net_income)
	_funds_sub.text = "%s$%d/мес" % ["+" if net >= 0 else "", net]
	_funds_sub.add_theme_color_override("font_color", TEXT_POS if net >= 0 else TEXT_NEG)

	var hap: int = int(metrics.happiness)
	_happy_val.text = "%d%%" % hap
	if hap >= 75:
		_happy_sub.text = "Процветает"
		_happy_sub.add_theme_color_override("font_color", TEXT_POS)
	elif hap >= 50:
		_happy_sub.text = "Стабильно"
		_happy_sub.add_theme_color_override("font_color", TEXT_MUTED)
	else:
		_happy_sub.text = "Несчастны"
		_happy_sub.add_theme_color_override("font_color", TEXT_NEG)

	_traffic_val.text = "%d%%" % int(metrics.traffic_load)
	if int(metrics.congested_roads) > 0:
		_traffic_sub.text = "%d в пробках" % int(metrics.congested_roads)
		_traffic_sub.add_theme_color_override("font_color", TEXT_WARN)
	else:
		_traffic_sub.text = "Свободно"
		_traffic_sub.add_theme_color_override("font_color", TEXT_POS)

	_services_val.text = "%d%% / %d%%" % [int(metrics.power_coverage), int(metrics.clinic_coverage)]
	if int(metrics.power_demand) > int(metrics.power_capacity) or int(metrics.power_overloaded_zones) > 0:
		_services_sub.text = "ПЕРЕГРУЗ ⚡ %d/%d" % [int(metrics.power_capacity), int(metrics.power_demand)]
		_services_sub.add_theme_color_override("font_color", TEXT_NEG)
	elif int(metrics.clinic_overloaded_zones) > 0:
		_services_sub.text = "Клиники полны ✚"
		_services_sub.add_theme_color_override("font_color", TEXT_WARN)
	else:
		_services_sub.text = "безраб. %d%% · %d/%d" % [int(metrics.unemployment), int(metrics.power_capacity), int(metrics.power_demand)]
		_services_sub.add_theme_color_override("font_color", TEXT_MUTED)

	_set_demand_bar("R", int(demand.residential))
	_set_demand_bar("C", int(demand.commercial))
	_set_demand_bar("I", int(demand.industrial))

	# Speed buttons
	var cur_spd: int = 0 if bool(state.paused) else int(state.sim_speed)
	for s_key in _speed_buttons.keys():
		var sb: Button = _speed_buttons[s_key]
		sb.button_pressed = (int(s_key) == cur_spd)

	# Overlay buttons & legend
	var cur_ov: String = str(state.overlay)
	for o_key in _overlay_buttons.keys():
		var ob: Button = _overlay_buttons[o_key]
		ob.button_pressed = (str(o_key) == cur_ov)
	var leg := _overlay_legend_text(cur_ov)
	_overlay_legend.text = leg
	_overlay_legend.visible = not leg.is_empty()

	# Goal progress, story chapter & recent log
	var goal := Sim.get_goal_progress(city)
	var story_step := Story.get_active_step_text(city)
	if goal.next != null:
		var nx: Dictionary = goal.next
		var ch_title := Story.get_chapter_title(str(nx.id), str(nx.title))
		_goal_title.text = ch_title
		_goal_next.text = "→ %s" % str(nx.title)
		var base_note := "Цель: %d жит. (сейчас %d), грант $%d" % [int(nx.population), int(goal.population), int(nx.grant)]
		_goal_note.text = (story_step + "\n" + base_note) if not story_step.is_empty() else base_note
	else:
		_goal_title.text = str(goal.current_title)
		_goal_next.text = "максимум"
		_goal_note.text = "Все главы истории пройдены!"
	_goal_bar.value = float(goal.progress) * 100.0

	var mods_txt := format_modifiers_text(city)
	if _modifiers_label != null:
		_modifiers_label.text = mods_txt
		_modifiers_label.visible = not mods_txt.is_empty() and not _is_compact_layout

	var elog: Array = city.get("event_log", [])
	var log_lines: Array = []
	for i in range(elog.size() - 1, maxi(-1, elog.size() - 4), -1):
		if elog[i] is Dictionary:
			log_lines.append("• " + str((elog[i] as Dictionary).get("text", "")))
	_event_log_label.text = "\n".join(log_lines)

	# Tools
	var cur_tool: String = str(state.tool)
	for t_key in _tool_buttons.keys():
		var tb: Button = _tool_buttons[t_key]
		tb.button_pressed = (str(t_key) == cur_tool)
	if _tool_buttons.has("bus_stop"):
		var bus_open := Transit.is_stop_unlocked(city, "bus")
		var bb_btn: Button = _tool_buttons["bus_stop"]
		bb_btn.text = "Автобус $60" if bus_open else "Автобус $60 [360 жит.]"
		bb_btn.modulate = Color.WHITE if bus_open else Color(1.0, 1.0, 1.0, 0.65)
	if _tool_buttons.has("tram_stop"):
		var tram_open := Transit.is_stop_unlocked(city, "tram")
		var tr_btn: Button = _tool_buttons["tram_stop"]
		tr_btn.text = "Трамвай $120" if tram_open else "Трамвай $120 [700 жит.]"
		tr_btn.modulate = Color.WHITE if tram_open else Color(1.0, 1.0, 1.0, 0.65)
	var tmeta: Dictionary = Constants.TOOL_META.get(cur_tool, {})
	if not tmeta.is_empty():
		_tool_hint.text = "%s · ПКМ: орбита · WASD/СКМ: панорама · T/H/P/V/B: слои · F/G: вид · Пробел/M: время" % str(tmeta.get("description", ""))
	elif cur_tool == "avenue":
		_tool_hint.text = "Авеню ($30, мост $90, пропуск. 80, $2/мес): можно тянуть линией и улучшать улицы."
	elif cur_tool == "highway":
		_tool_hint.text = "Шоссе ($50, мост $130, пропуск. 130, $4/мес): скоростная магистраль с разделителем."
	elif cur_tool == "bus_stop":
		_tool_hint.text = "Автобусная остановка ($60, $6/мес, откр. на «Городке» 360 жит.): снижает пробки и смог."
	elif cur_tool == "tram_stop":
		_tool_hint.text = "Трамвайная остановка ($120, $12/мес, откр. на «Городе» 700 жит.): максимум пропускной способности."

	# Status toast or live drag-build cost preview
	var smsg: String = str(state.status_msg)
	var s_err: bool = bool(state.get("status_is_error", false))
	var toast_col: Color = TEXT_NEG if s_err else TEXT_ACCENT
	var prev_arr: Array = state.get("preview_tiles", [])
	if bool(state.get("is_painting", false)) and not prev_arr.is_empty():
		var est := Sim.compute_drag_cost(city, prev_arr, cur_tool)
		var vcnt: int = int(est.valid_count)
		var ecost: int = int(est.cost)
		var acnt: int = int(est.get("affordable_count", vcnt if bool(est.affordable) else 0))
		var acost: int = int(est.get("affordable_cost", ecost if bool(est.affordable) else 0))
		if vcnt > 0:
			var t_name: String = str(tmeta.get("label", cur_tool))
			if cur_tool == "avenue":
				t_name = "Авеню"
			elif cur_tool == "highway":
				t_name = "Шоссе"
			elif cur_tool == "bus_stop":
				t_name = "Автобус"
			elif cur_tool == "tram_stop":
				t_name = "Трамвай"
			if bool(est.affordable):
				_status_label.text = "%s: %d кл. · $%d (остаток $%d)" % [t_name, vcnt, ecost, int(city.funds) - ecost]
				_status_label.add_theme_color_override("font_color", TEXT_ACCENT)
			elif acnt > 0:
				_status_label.text = "Хватает на %d из %d кл. ($%d из $%d; в казне $%d)" % [acnt, vcnt, acost, ecost, int(city.funds)]
				_status_label.add_theme_color_override("font_color", TEXT_WARN)
			else:
				_status_label.text = "Не хватает средств: $%d для %d кл. (в казне $%d)" % [ecost, vcnt, int(city.funds)]
				_status_label.add_theme_color_override("font_color", TEXT_NEG)
			_status_label.visible = true
		elif not str(est.reason).is_empty():
			_status_label.text = str(est.reason)
			_status_label.add_theme_color_override("font_color", TEXT_WARN)
			_status_label.visible = true
		else:
			_status_label.text = smsg
			_status_label.add_theme_color_override("font_color", toast_col)
			_status_label.visible = not smsg.is_empty()
	else:
		_status_label.text = smsg
		_status_label.add_theme_color_override("font_color", toast_col)
		_status_label.visible = not smsg.is_empty()

	# Only refresh budget labels and HistoryChart when the Budget modal is visible
	if _modal_budget != null and _modal_budget.visible:
		_refresh_budget_modal(city)

	_update_inspector(city, state)
	_sync_event_modal(city)


func _sync_event_modal(city: Dictionary) -> void:
	var ev_var: Variant = Sim.get_pending_event(city)
	if ev_var == null:
		_modal_event.visible = false
		_event_shown_id = ""
		return
	var ev: Dictionary = ev_var
	var eid: String = str(ev.id)
	if _modal_event.visible and _event_shown_id == eid:
		return
	_event_shown_id = eid
	_event_heading.text = str(ev.title)
	_event_text.text = str(ev.text)
	for c in _event_choices_box.get_children():
		c.queue_free()
	var choices: Array = ev.choices
	for i in range(choices.size()):
		var ch: Dictionary = choices[i]
		var idx: int = i
		var causes_debt: bool = (int(city.funds) + int(ch.funds) < 0)
		var lbl_txt: String = str(ch.label) + (" [ДОЛГ!]" if causes_debt else "")
		var cb := _btn(lbl_txt, 12)
		if causes_debt:
			cb.add_theme_color_override("font_color", TEXT_WARN)
		cb.pressed.connect(func() -> void: event_choice_selected.emit(idx))
		_event_choices_box.add_child(cb)
	close_all_modals()
	_modal_event.visible = true
	_fit_modal_scrolls()
