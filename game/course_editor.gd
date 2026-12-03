extends Control

const CityMaps = preload("res://city_maps.gd")
const CourseStorage = preload("res://course_storage.gd")

var world: Node3D
var original: Array[Vector3] = []
var selected := -1
var moving := false
var marker_layer: Control
var map_select: OptionButton
var slot_select: OptionButton
var _switching_map := false
var _switching_slot := false
var list: ItemList
var height: SpinBox
var hint: Label
var count: Label
var orbit_target := Vector3(0, 260, 0)
var orbit_yaw := 0.4
var orbit_pitch := 0.6
var orbit_distance := 9500.0
var orbit_dragging := false
var axis_buttons: Array[Button] = []
var axis_lines: Array[Line2D] = []
var drag_axis := -1
var drag_start := Vector2.ZERO
var drag_origin := Vector3.ZERO
const AXES := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
const AXIS_COLORS := [Color("f67870"), Color("9fdf81"), Color("8bbfff")]

func setup(scene: Node3D, shared_theme: Theme) -> void:
    world = scene
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    visible = false
    resized.connect(_position_markers)
    marker_layer = Control.new()
    marker_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    marker_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(marker_layer)
    var panel := PanelContainer.new()
    panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
    panel.offset_right = 350
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color("101c2af5")
    panel_style.border_color = Color("394b60")
    panel_style.border_width_right = 1
    panel_style.content_margin_left = 22
    panel_style.content_margin_right = 22
    panel_style.content_margin_top = 21
    panel_style.content_margin_bottom = 20
    panel.add_theme_stylebox_override("panel", panel_style)
    panel.theme = shared_theme
    add_child(panel)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    panel.add_child(column)
    var eyebrow := _label("BREAK LOCK   /   BUILD A COURSE", 13, Color("efc87f"))
    column.add_child(eyebrow)
    column.add_child(_label("COURSE EDITOR", 30, Color("fff9ed")))
    column.add_child(_label("MAP / ARENA", 12, Color("efc87f")))
    map_select = OptionButton.new()
    map_select.name = "EditorMapSelect"
    map_select.custom_minimum_size.y = 30
    for i in CityMaps.IDS.size():
        map_select.add_item(CityMaps.LABELS[i], i)
        map_select.set_item_metadata(i, CityMaps.IDS[i])
    map_select.item_selected.connect(_on_map_selected)
    column.add_child(map_select)
    column.add_child(_label("COURSE SLOT", 12, Color("efc87f")))
    slot_select = OptionButton.new()
    slot_select.name = "EditorSlotSelect"
    slot_select.custom_minimum_size.y = 28
    for i in CourseStorage.SLOTS.size():
        slot_select.add_item(CourseStorage.SLOT_LABELS[i], i)
        slot_select.set_item_metadata(i, CourseStorage.SLOTS[i])
    slot_select.item_selected.connect(_on_slot_selected)
    column.add_child(slot_select)
    column.add_child(_label("3D VIEW  ·  MMB orbit  ·  Shift+MMB pan\nWheel zoom  ·  F frame  ·  G move  ·  Del delete", 13, Color("c4d6da")))
    count = _label("", 16, Color("efc87f"))
    column.add_child(count)
    list = ItemList.new()
    list.name = "GateList"
    list.custom_minimum_size.y = 160
    list.size_flags_vertical = Control.SIZE_EXPAND_FILL
    list.item_selected.connect(_select)
    column.add_child(list)
    var order := HBoxContainer.new()
    column.add_child(order)
    _button(order, "UP", func(): _shift(-1))
    _button(order, "DOWN", func(): _shift(1))
    _button(order, "DELETE", _delete)
    var move_button := _button(column, "MOVE SELECTED  →  CLICK MAP", func(): moving = selected >= 0; _message("Click a new spot for gate %d." % (selected + 1) if moving else "Select a gate first."))
    move_button.tooltip_text = "Select a gate in the list, then click its new position on the map"
    column.add_child(_label("HEIGHT ABOVE GROUND  /  METERS", 14, Color("efc87f")))
    height = SpinBox.new()
    height.min_value = 60
    height.max_value = 1200
    height.step = 25
    height.value = 350
    height.value_changed.connect(_set_height)
    height.tooltip_text = "Height for the next gate; selecting a gate lets you adjust its height"
    column.add_child(height)
    hint = _label("", 15, Color("d6e4df"))
    hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    hint.custom_minimum_size.y = 38
    column.add_child(hint)
    _button(column, "NEW EMPTY COURSE", _new_course)
    _button(column, "RESTORE DEFAULT GATES", _defaults)
    _button(column, "FRAME SELECTED  /  F", _frame_selected)
    var spacer := Control.new()
    spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
    column.add_child(spacer)
    var save := _button(column, "SAVE COURSE & RETURN", _save)
    save.theme_type_variation = &"PrimaryMenuButton"
    _button(column, "CANCEL CHANGES", _cancel)

func _label(text: String, size: int, color: Color) -> Label:
    var label := Label.new()
    label.text = text
    label.add_theme_font_size_override("font_size", size)
    label.add_theme_color_override("font_color", color)
    return label

func _button(parent: Node, text: String, action: Callable) -> Button:
    var button := Button.new()
    button.text = text
    button.custom_minimum_size.y = 30
    button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    button.pressed.connect(action)
    parent.add_child(button)
    return button

func _water_level() -> float:
    if world == null:
        return 2.0
    if world.active_map_id == "big_sur":
        return 40.0
    return maxf(2.0, CityMaps.sea_level(world.active_map_id))

func _sync_map_selector() -> void:
    if not map_select or not world:
        return
    _switching_map = true
    var idx := CityMaps.IDS.find(world.active_map_id)
    if idx >= 0 and idx < map_select.item_count:
        map_select.select(idx)
    _switching_map = false
    _sync_slot_selector()

func _sync_slot_selector() -> void:
    if not slot_select or not world:
        return
    _switching_slot = true
    var sidx := CourseStorage.SLOTS.find(world.active_course_slot)
    if sidx >= 0 and sidx < slot_select.item_count:
        slot_select.select(sidx)
    _switching_slot = false

func _on_slot_selected(index: int) -> void:
    if _switching_slot or not world or index < 0 or index >= CourseStorage.SLOTS.size():
        return
    var slot_id: String = CourseStorage.SLOTS[index]
    world.active_course_slot = slot_id
    var saved_pts: Array = world._read_course(world.active_map_id, slot_id)
    if not saved_pts.is_empty():
        world._set_course(saved_pts)
        _message("Loaded %s (%d saved gates)." % [CourseStorage.SLOT_LABELS[index], saved_pts.size()])
    else:
        world._set_course(world._default_gates())
        _message("%s empty — showing default course. Save to store here." % CourseStorage.SLOT_LABELS[index])
    original = world.gates.duplicate()
    selected = -1
    moving = false
    drag_axis = -1
    world._update_race_gates_visibility()
    _refresh()

func _on_map_selected(index: int) -> void:
    if _switching_map or not world or index < 0 or index >= CityMaps.IDS.size():
        return
    var target_id: String = CityMaps.IDS[index]
    if target_id == world.active_map_id:
        return
    var saved_pts: Array = world._read_course(target_id)
    if not world._select_map(target_id, not saved_pts.is_empty()):
        _sync_map_selector()
        _message("Could not load map %s." % CityMaps.LABELS[index])
        return
    original = world.gates.duplicate()
    selected = -1
    moving = false
    drag_axis = -1
    orbit_dragging = false
    world._ensure_terrain_collision()
    world._update_race_gates_visibility()
    _reset_view()
    _message("Loaded %s (%d race rings). Click land or sea to add." % [CityMaps.LABELS[index], world.gates.size()])
    _refresh()

func open_editor() -> void:
    if world.local_id != 0:
        return # No mid-race edits: the server owns the shared course.
    original = world.gates.duplicate()
    selected = -1
    moving = false
    drag_axis = -1
    orbit_dragging = false
    world._ensure_terrain_collision()
    world._dismiss_title()
    if world.combat_hud:
        world.combat_hud.hide()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    world.status.hide()
    world.camera.projection = Camera3D.PROJECTION_PERSPECTIVE
    world.camera.fov = 65
    _sync_map_selector()
    show()
    world._update_race_gates_visibility()
    _reset_view()
    _message("Click land or sea to add; select and move gates in 3D.")
    _refresh()
    list.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
    if not visible:
        return
    if event is InputEventMouseButton:
        if event.button_index == MOUSE_BUTTON_MIDDLE:
            orbit_dragging = event.pressed
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
            _zoom(-1)
        elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
            _zoom(1)
        elif event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
            _place_at(event.position)
        else:
            return
        get_viewport().set_input_as_handled()
    elif event is InputEventMouseMotion and orbit_dragging:
        if Input.is_key_pressed(KEY_SHIFT):
            _pan(event.relative)
        else:
            _orbit(event.relative)
        get_viewport().set_input_as_handled()
    elif event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_F:
            _frame_selected()
            get_viewport().set_input_as_handled()
        elif event.keycode == KEY_G and selected >= 0:
            moving = true
            _message("Click the gate's new position on land or sea.")
            get_viewport().set_input_as_handled()
        elif (event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE) and selected >= 0 and not height.get_line_edit().has_focus():
            _delete()
            get_viewport().set_input_as_handled()
        elif event.keycode == KEY_ESCAPE:
            if moving:
                moving = false
                _message("Move cancelled.")
            elif selected >= 0:
                selected = -1
                _refresh()
                _message("Selection cleared.")
            get_viewport().set_input_as_handled()

func _reset_view() -> void:
    orbit_target = Vector3(0, 260, 0)
    orbit_yaw = 0.4
    orbit_pitch = 0.6
    orbit_distance = 9500.0 if world.active_map_id == "big_sur" else maxf(world._map_bounds().x, world._map_bounds().y) * 2.0
    _apply_camera()

func _apply_camera() -> void:
    world.camera.position = orbit_target + Vector3(sin(orbit_yaw) * cos(orbit_pitch), sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch)) * orbit_distance
    world.camera.look_at(orbit_target, Vector3.UP)
    _position_markers()

func _orbit(delta: Vector2) -> void:
    orbit_yaw -= delta.x * 0.005
    orbit_pitch = clampf(orbit_pitch + delta.y * 0.005, 0.15, 1.45)
    _apply_camera()

func _pan(delta: Vector2) -> void:
    var amount := orbit_distance / 900.0
    orbit_target -= world.camera.global_basis.x * delta.x * amount
    orbit_target += world.camera.global_basis.y * delta.y * amount
    var bounds: Vector2 = world._map_bounds()
    orbit_target = orbit_target.clamp(Vector3(-bounds.x, 0, -bounds.y), Vector3(bounds.x, 1500, bounds.y))
    _apply_camera()

func _zoom(direction: int) -> void:
    orbit_distance = clampf(orbit_distance * (0.85 if direction < 0 else 1.18), 400, 22000)
    _apply_camera()

func _frame_selected() -> void:
    if selected < 0 or selected >= world.gates.size():
        _message("Select a gate to frame it.")
        return
    orbit_target = world.gates[selected]
    orbit_distance = 1900
    _apply_camera()
    _message("Gate %d framed. MMB orbit; wheel zoom; G move." % (selected + 1))

func _axis_length() -> float:
    return clampf(orbit_distance * 0.065, 100, 550)

func _axis_input(event: InputEvent, axis: int) -> void:
    if selected < 0 or selected >= world.gates.size() or axis < 0 or axis >= axis_buttons.size():
        return
    var pointer: Vector2 = axis_buttons[axis].get_global_rect().position + event.position
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed:
            drag_axis = axis
            drag_start = pointer
            drag_origin = world.gates[selected]
        elif drag_axis == axis:
            drag_axis = -1
            _select(selected)
        accept_event()
    elif event is InputEventMouseMotion and drag_axis == axis:
        if not _axis_move(axis, pointer - drag_start, drag_origin):
            _message("Gate must stay above terrain and clear of other gates.")
        accept_event()

func _axis_move(axis: int, pixels: Vector2, base: Vector3) -> bool:
    if selected < 0 or selected >= world.gates.size() or axis < 0 or axis >= AXES.size():
        return false
    var projected: Vector2 = world.camera.unproject_position(base + AXES[axis] * _axis_length()) - world.camera.unproject_position(base)
    if projected.length() < 5:
        return false # Axis points into the camera; orbit to expose it.
    var amount: float = pixels.dot(projected.normalized()) * _axis_length() / projected.length()
    var next: Vector3 = base + AXES[axis] * amount
    var bounds: Vector2 = world._map_bounds()
    if absf(next.x) > bounds.x or absf(next.z) > bounds.y:
        return false
    var water_y := _water_level()
    var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(next, Vector3(next.x, -100, next.z)))
    if next.y < maxf(water_y, hit.position.y if not hit.is_empty() else water_y) + 60:
        return false
    var points: Array = world.gates.duplicate()
    points[selected] = next
    if not world._set_course(points, true):
        return false
    _position_markers()
    return true

func _place_at(screen: Vector2) -> bool:
    if not visible or screen.x < 350:
        return false
    var origin: Vector3 = world.camera.project_ray_origin(screen)
    var direction: Vector3 = world.camera.project_ray_normal(screen)
    var water_y := _water_level()
    var result: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + direction * 20000))
    if result.is_empty() and direction.y >= -0.01:
        _message("Aim at the terrain or water to place a gate.")
        return false
    var distance_to_water: float = (origin.y - water_y) / -direction.y if result.is_empty() else 0.0
    if result.is_empty() and (distance_to_water <= 0 or distance_to_water > 20000):
        _message("Aim inside the course area.")
        return false
    var ground: Vector3 = result.position if not result.is_empty() else origin + direction * distance_to_water
    var bounds: Vector2 = world._map_bounds()
    if absf(ground.x) > bounds.x or absf(ground.z) > bounds.y:
        _message("Choose a spot inside the selected map's course area.")
        return false
    ground.y = maxf(water_y, ground.y)
    var position: Vector3 = ground + Vector3.UP * height.value
    var points: Array = world.gates.duplicate()
    var next_selected := selected
    if moving and selected >= 0 and selected < points.size():
        points[selected] = position
    else:
        points.append(position)
        next_selected = points.size() - 1
    if not world._set_course(points, true):
        _message("Keep gates apart and inside the map (max 32).")
        return false
    selected = next_selected
    moving = false
    _message("Gate %d placed. Click map again to add another." % (selected + 1))
    _refresh()
    return true

func _select(index: int) -> void:
    if index < 0 or index >= world.gates.size():
        selected = -1
        _refresh()
        return
    selected = index
    moving = false
    var point: Vector3 = world.gates[index]
    var water_y := _water_level()
    var result: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point, Vector3(point.x, -100, point.z)))
    height.set_value_no_signal(clampf(point.y - maxf(water_y, result.position.y if not result.is_empty() else water_y), 60, 1200))
    _message("Gate %d: drag X/Y/Z handles, G move, or F frame." % (index + 1))
    _refresh()

func _set_height(value: float) -> void:
    if selected < 0 or selected >= world.gates.size():
        return
    var point: Vector3 = world.gates[selected]
    var water_y := _water_level()
    var result: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point, Vector3(point.x, -100, point.z)))
    var points: Array = world.gates.duplicate()
    points[selected] = Vector3(point.x, maxf(water_y, result.position.y if not result.is_empty() else water_y) + value, point.z)
    if world._set_course(points, true):
        _refresh()
    else:
        _message("Height too close to another gate or outside the course limits.")

func _shift(direction: int) -> void:
    var other := selected + direction
    if selected < 0 or other < 0 or other >= world.gates.size():
        return
    var points: Array = world.gates.duplicate()
    var old: Vector3 = points[selected]
    points[selected] = points[other]
    points[other] = old
    world._set_course(points, true)
    selected = other
    _refresh()

func _delete() -> void:
    if selected < 0 or selected >= world.gates.size():
        return
    var points: Array = world.gates.duplicate()
    points.remove_at(selected)
    world._set_course(points, true)
    selected = -1
    moving = false
    _refresh()

func _new_course() -> void:
    selected = -1
    moving = false
    world._set_course([], true)
    _message("Empty course. Click land or sea to add two gates.")
    _refresh()

func _defaults() -> void:
    selected = -1
    moving = false
    world._set_course(world._default_gates(), true)
    _message("Selected map's default course restored. Save to keep it.")
    _refresh()

func _refresh() -> void:
    list.clear()
    axis_buttons.clear()
    axis_lines.clear()
    for child in marker_layer.get_children():
        marker_layer.remove_child(child)
        child.queue_free()
    for i in world.gates.size():
        var point: Vector3 = world.gates[i]
        list.add_item("%02d    %s" % [i + 1, "START" if i == 0 else "GATE"])
        var marker := Button.new()
        marker.text = str(i + 1)
        marker.tooltip_text = "Gate %d • click to select" % (i + 1)
        marker.custom_minimum_size = Vector2(36, 36)
        marker.add_theme_color_override("font_color", Color("ffc063") if i == 0 or i == selected else Color("91e6ef"))
        marker.pressed.connect(_select.bind(i))
        marker_layer.add_child(marker)
    if selected >= 0 and selected < world.gates.size():
        for axis in 3:
            var line := Line2D.new()
            line.width = 3
            line.default_color = AXIS_COLORS[axis]
            marker_layer.add_child(line)
            axis_lines.append(line)
            var handle := Button.new()
            handle.text = ["X", "Y", "Z"][axis]
            handle.tooltip_text = "Drag %s axis to move gate %d" % [handle.text, selected + 1]
            handle.custom_minimum_size = Vector2(28, 28)
            handle.add_theme_color_override("font_color", AXIS_COLORS[axis])
            handle.gui_input.connect(_axis_input.bind(axis))
            marker_layer.add_child(handle)
            axis_buttons.append(handle)
    if selected >= 0 and selected < list.item_count:
        list.select(selected)
    world._update_race_gates_visibility()
    _position_markers()
    count.text = "%d / 32 GATES    ·    2 MINIMUM TO SAVE" % world.gates.size()

func _position_markers() -> void:
    if not marker_layer:
        return
    for i in mini(marker_layer.get_child_count(), world.gates.size()):
        var marker := marker_layer.get_child(i) as Button
        var point: Vector3 = world.gates[i]
        var screen: Vector2 = world.camera.unproject_position(point)
        marker.position = screen - Vector2(18, 18)
        marker.visible = not world.camera.is_position_behind(point) and screen.x > 355 and screen.x < size.x - 20 and screen.y > 20 and screen.y < size.y - 20
    if axis_buttons.size() == 3 and selected >= 0 and selected < world.gates.size():
        var center: Vector2 = world.camera.unproject_position(world.gates[selected])
        for axis in 3:
            var tip: Vector2 = world.camera.unproject_position(world.gates[selected] + AXES[axis] * _axis_length())
            axis_lines[axis].points = PackedVector2Array([center, tip])
            axis_lines[axis].visible = not world.camera.is_position_behind(world.gates[selected])
            axis_buttons[axis].position = tip - Vector2(14, 14)
            axis_buttons[axis].visible = axis_lines[axis].visible and tip.x > 355 and tip.x < size.x - 20 and tip.y > 20 and tip.y < size.y - 20

func _message(text: String) -> void:
    hint.text = text

func _save() -> bool:
    if not world._valid_course(world.gates):
        _message("Add at least two separated gates before saving.")
        return false
    if not world._save_course():
        _message("Could not save the course. Changes are still here.")
        return false
    _return_to_title("Saved %d gates. Host & Fly to race this course." % world.gates.size())
    return true

func _cancel() -> void:
    world._set_course(original)
    _return_to_title("Course changes discarded.")

func _return_to_title(message: String) -> void:
    hide()
    world._update_race_gates_visibility()
    world.status.hide()
    if world.combat_hud:
        world.combat_hud.hide()
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    world.menu.show()
    world._back_to_title()
    world._set_status(message)
    world.camera.fov = world.configured_fov
    world._start_intro()
