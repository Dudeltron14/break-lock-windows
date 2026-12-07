class_name MouseAim
extends RefCounted

const CONVERGENCE_DISTANCE := 1000.0

var virtual_cursor := Vector2.ZERO
var cursor_initialized := false
var last_viewport_size := Vector2.ZERO
var sensitivity := 1.0
var invert_y := false
var aim_dir := Vector3.FORWARD
var cursor_world_pos := Vector3.FORWARD * CONVERGENCE_DISTANCE
var instructor_state: Dictionary = {}
var _pending_sync := false
var _last_input_was_stick := false

func reset(viewport_size: Vector2 = Vector2.ZERO) -> void:
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		center_cursor(viewport_size)
	else:
		virtual_cursor = Vector2.ZERO
		cursor_initialized = false
		last_viewport_size = Vector2.ZERO
	instructor_state.clear()
	aim_dir = Vector3.FORWARD
	cursor_world_pos = Vector3.FORWARD * CONVERGENCE_DISTANCE
	_pending_sync = false

## Centers the virtual cursor in the viewport
func center_cursor(viewport_size: Vector2) -> void:
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		virtual_cursor = viewport_size * 0.5
		cursor_initialized = true
		last_viewport_size = viewport_size

func handle_mouse_motion(relative: Vector2, viewport_size: Vector2 = Vector2.ZERO) -> void:
	if is_nan(relative.x) or is_nan(relative.y) or is_inf(relative.x) or is_inf(relative.y):
		return
	
	_last_input_was_stick = false
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		if not cursor_initialized:
			center_cursor(viewport_size)
		elif last_viewport_size.x > 0.0 and last_viewport_size.y > 0.0 and last_viewport_size != viewport_size:
			var old_center := last_viewport_size * 0.5
			var new_center := viewport_size * 0.5
			virtual_cursor = new_center + (virtual_cursor - old_center)
			last_viewport_size = viewport_size
	
	var rel := Vector2(relative.x, -relative.y if invert_y else relative.y)
	virtual_cursor += rel * sensitivity
	
	if viewport_size.x > 0.0 and viewport_size.y > 0.0:
		var center := viewport_size * 0.5
		var max_radius: float = minf(viewport_size.x, viewport_size.y) * 0.42
		var offset := virtual_cursor - center
		if offset.length() > max_radius:
			virtual_cursor = center + offset.normalized() * max_radius

## Handles controller joystick deflection for steering the third-person targeting circle
func handle_stick_input(stick_vec: Vector2, viewport_size: Vector2 = Vector2.ZERO, delta: float = 0.0) -> void:
	if is_nan(stick_vec.x) or is_nan(stick_vec.y) or is_inf(stick_vec.x) or is_inf(stick_vec.y):
		return

	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		var w: float = float(ProjectSettings.get_setting("display/window/size/viewport_width", 1920))
		var h: float = float(ProjectSettings.get_setting("display/window/size/viewport_height", 1080))
		viewport_size = Vector2(w, h)

	if not cursor_initialized:
		center_cursor(viewport_size)
	elif last_viewport_size.x > 0.0 and last_viewport_size.y > 0.0 and last_viewport_size != viewport_size:
		var old_center := last_viewport_size * 0.5
		var new_center := viewport_size * 0.5
		virtual_cursor = new_center + (virtual_cursor - old_center)
		last_viewport_size = viewport_size

	var center := viewport_size * 0.5
	var max_radius: float = minf(viewport_size.x, viewport_size.y) * 0.42
	var stick_len := stick_vec.length()

	if stick_len > 0.06:
		_last_input_was_stick = true
		var clamped_stick := stick_vec
		if stick_len > 1.0:
			clamped_stick = stick_vec / stick_len
		var target_cursor := center + clamped_stick * max_radius
		if delta > 0.0:
			var t: float = clampf(20.0 * delta, 0.0, 1.0)
			virtual_cursor = virtual_cursor.lerp(target_cursor, t)
		else:
			virtual_cursor = target_cursor
	elif _last_input_was_stick:
		if delta > 0.0:
			var t: float = clampf(14.0 * delta, 0.0, 1.0)
			virtual_cursor = virtual_cursor.lerp(center, t)
			if virtual_cursor.distance_to(center) < 1.0:
				virtual_cursor = center
				_last_input_was_stick = false
		else:
			virtual_cursor = center
			_last_input_was_stick = false

func _apply_heading_sync_cursor(camera: Camera3D) -> void:
	if not camera:
		return
	var vp := camera.get_viewport()
	var vp_size := vp.get_visible_rect().size if vp else Vector2.ZERO
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		var w: float = float(ProjectSettings.get_setting("display/window/size/viewport_width", 1920))
		var h: float = float(ProjectSettings.get_setting("display/window/size/viewport_height", 1080))
		vp_size = Vector2(w, h)
	
	var center: Vector2 = vp_size * 0.5
	if not camera.is_position_behind(cursor_world_pos):
		virtual_cursor = camera.unproject_position(cursor_world_pos)
		var max_radius: float = minf(vp_size.x, vp_size.y) * 0.42
		var offset: Vector2 = virtual_cursor - center
		if offset.length() > max_radius:
			virtual_cursor = center + offset.normalized() * max_radius
	else:
		virtual_cursor = center
	cursor_initialized = true
	last_viewport_size = vp_size
	_pending_sync = false

func sync_to_plane_heading(plane_transform: Transform3D, camera: Camera3D = null) -> void:
	var forward := -plane_transform.basis.z.normalized()
	aim_dir = forward
	cursor_world_pos = plane_transform.origin + forward * CONVERGENCE_DISTANCE
	instructor_state["prev_pitch_err"] = 0.0
	instructor_state["prev_roll_err"] = 0.0
	instructor_state["prev_yaw_err"] = 0.0
	instructor_state["w_btt"] = 0.0
	_pending_sync = true
	if camera:
		_apply_heading_sync_cursor(camera)

## Tier 1: 3D World-Space Aim Projection
static func project_aim_direction(
	camera: Camera3D,
	screen_pos: Vector2,
	plane_world_pos: Vector3 = Vector3.ZERO,
	convergence_dist: float = CONVERGENCE_DISTANCE
) -> Dictionary:
	if not camera:
		return {"aim_dir": Vector3.FORWARD, "cursor_world_pos": Vector3.FORWARD * convergence_dist}
	
	var ray_origin: Vector3 = camera.project_ray_origin(screen_pos)
	var ray_normal: Vector3 = camera.project_ray_normal(screen_pos)
	var target_world_pos: Vector3 = ray_origin + ray_normal * convergence_dist
	
	var target_aim_dir: Vector3
	if plane_world_pos != Vector3.ZERO:
		target_aim_dir = (target_world_pos - plane_world_pos).normalized()
	else:
		target_aim_dir = ray_normal
	
	return {"aim_dir": target_aim_dir, "cursor_world_pos": target_world_pos}

## Tier 2: Pure Math Virtual Instructor Solver (Headless Compatible)
static func solve_instructor(
	plane_basis: Basis,
	aim_direction: Vector3,
	dt: float,
	state: Dictionary = {},
	yaw_only_horizontal: bool = false
) -> Dictionary:
	var right: Vector3 = plane_basis.x
	var up: Vector3 = plane_basis.y
	var forward: Vector3 = -plane_basis.z
	
	var dir_norm: Vector3 = aim_direction.normalized() if not aim_direction.is_zero_approx() else forward
	
	var dx: float = dir_norm.dot(right)
	var dy: float = dir_norm.dot(up)
	var dz: float = dir_norm.dot(forward)
	
	var total_err: float = acos(clampf(dz, -1.0, 1.0))
	
	# 1. Pitch PD (Kp = 2.4, Kd = 0.35)
	var e_pitch: float = atan2(dy, dz)
	var prev_pitch: float = float(state.get("prev_pitch_err", 0.0))
	var d_pitch: float = (e_pitch - prev_pitch) / dt if dt > 0.0 else 0.0
	state["prev_pitch_err"] = e_pitch
	var pitch_cmd: float = clampf(2.4 * e_pitch + 0.35 * d_pitch, -1.0, 1.0)
	
	# Cockpit / first-person yaw-steering mode: horizontal mouse movement controls yaw directly, roll is manual (Q/E)
	if yaw_only_horizontal:
		var e_yaw_fp: float = atan2(dx, dz)
		var prev_yaw_fp: float = float(state.get("prev_yaw_err", 0.0))
		var d_yaw_fp: float = (e_yaw_fp - prev_yaw_fp) / dt if dt > 0.0 else 0.0
		state["prev_yaw_err"] = e_yaw_fp
		state["prev_roll_err"] = 0.0
		state["w_btt"] = 0.0
		var yaw_cmd_fp: float = clampf(2.4 * e_yaw_fp + 0.35 * d_yaw_fp, -1.0, 1.0)
		if total_err < 0.003:
			pitch_cmd = 0.0
			yaw_cmd_fp = 0.0
		return {
			"pitch": pitch_cmd,
			"roll": 0.0,
			"yaw": yaw_cmd_fp,
			"total_err": total_err,
			"w_btt": 0.0
		}
	
	# 2. Bank-to-Turn vs Wings-Level Roll (Kp = 2.8, Kd = 0.35)
	var e_roll_btt: float = atan2(dx, dy)
	var e_roll_level: float = asin(clampf(right.y, -1.0, 1.0))
	var vert_fade: float = clampf((0.95 - absf(forward.y)) / 0.10, 0.0, 1.0)
	# Fade out auto-leveling during active pitch maneuvers or when inverted so pilots can perform clean 360-degree backflips/loops
	var pitch_loop_fade: float = clampf((0.25 - absf(e_pitch)) / 0.15, 0.0, 1.0)
	var upright_fade: float = clampf((up.y - 0.15) / 0.35, 0.0, 1.0)
	var level_weight: float = vert_fade * pitch_loop_fade * upright_fade
	
	var w_angle: float = smoothstep(0.035, 0.18, total_err)
	var w_lat: float = smoothstep(0.025, 0.12, absf(dx))
	var w_btt: float = w_angle * w_lat
	state["w_btt"] = w_btt
	
	var e_roll: float = w_btt * e_roll_btt + (1.0 - w_btt) * (e_roll_level * level_weight)
	var prev_roll: float = float(state.get("prev_roll_err", 0.0))
	var d_roll: float = (e_roll - prev_roll) / dt if dt > 0.0 else 0.0
	state["prev_roll_err"] = e_roll
	var roll_cmd: float = clampf(3.4 * e_roll + 0.35 * d_roll, -1.0, 1.0)
	
	# 3. Fine Yaw vs Coordinated Yaw (Kp = 2.0, Kd = 0.30)
	var e_yaw: float = atan2(dx, dz)
	var prev_yaw: float = float(state.get("prev_yaw_err", 0.0))
	var d_yaw: float = (e_yaw - prev_yaw) / dt if dt > 0.0 else 0.0
	state["prev_yaw_err"] = e_yaw
	
	var yaw_fine: float = clampf(2.0 * e_yaw + 0.30 * d_yaw, -1.0, 1.0)
	var yaw_coord: float = clampf(dx * 1.0, -0.5, 0.5)
	var yaw_cmd: float = lerpf(yaw_fine, yaw_coord, w_btt)
	
	# Settled micro-deadband
	if total_err < 0.003 and absf(right.y) < 0.005:
		pitch_cmd = 0.0
		roll_cmd = 0.0
		yaw_cmd = 0.0
	
	return {
		"pitch": pitch_cmd,
		"roll": roll_cmd,
		"yaw": yaw_cmd,
		"total_err": total_err,
		"w_btt": w_btt
	}

## Tier 3: Runtime Interface Matching PROJECT.md Contract
func update_mouse_aim(
	camera: Camera3D,
	pos_or_transform: Variant,
	dt: float,
	extra: Variant = null,
	yaw_only_horizontal: bool = false
) -> Dictionary:
	var plane_basis := Basis.IDENTITY
	var plane_pos := Vector3.ZERO
	var screen_pos := virtual_cursor
	var free_look_active := false
	
	if pos_or_transform is Transform3D:
		plane_basis = pos_or_transform.basis
		plane_pos = pos_or_transform.origin
		if extra is bool:
			free_look_active = extra
	elif pos_or_transform is Vector2:
		screen_pos = pos_or_transform
		if extra is Node3D and is_instance_valid(extra):
			plane_basis = extra.global_basis
			plane_pos = extra.global_position
		elif extra is Transform3D:
			plane_basis = extra.basis
			plane_pos = extra.origin
	elif pos_or_transform is Node3D and is_instance_valid(pos_or_transform):
		plane_basis = pos_or_transform.global_basis
		plane_pos = pos_or_transform.global_position
		if extra is bool:
			free_look_active = extra
	
	if _pending_sync and camera:
		_apply_heading_sync_cursor(camera)
		if not (pos_or_transform is Vector2):
			screen_pos = virtual_cursor
	elif not cursor_initialized and camera:
		var vp_size := Vector2.ZERO
		if camera.is_inside_tree():
			var vp := camera.get_viewport()
			if vp:
				vp_size = vp.get_visible_rect().size
		if vp_size.x <= 0.0 or vp_size.y <= 0.0:
			var w: float = float(ProjectSettings.get_setting("display/window/size/viewport_width", 1920))
			var h: float = float(ProjectSettings.get_setting("display/window/size/viewport_height", 1080))
			vp_size = Vector2(w, h)
		center_cursor(vp_size)
		if not (pos_or_transform is Vector2):
			screen_pos = virtual_cursor

	if not free_look_active and camera:
		var proj := project_aim_direction(camera, screen_pos, plane_pos, CONVERGENCE_DISTANCE)
		aim_dir = proj.aim_dir
		cursor_world_pos = proj.cursor_world_pos
	elif not camera:
		aim_dir = -plane_basis.z
		cursor_world_pos = plane_pos + aim_dir * CONVERGENCE_DISTANCE
		_pending_sync = false
	
	var solved := solve_instructor(plane_basis, aim_dir, dt, instructor_state, yaw_only_horizontal)
	
	return {
		"pitch": solved.pitch,
		"roll": solved.roll,
		"yaw": solved.yaw,
		"aim_dir": aim_dir,
		"cursor_world_pos": cursor_world_pos,
		"total_err": solved.total_err,
		"w_btt": solved.w_btt
	}

## Applies per-axis manual keyboard overrides (WASDQE) over virtual instructor output
static func apply_manual_overrides(instructor_controls: Dictionary, keyboard_inputs: Vector3) -> Vector3:
	var pitch: float = keyboard_inputs.x if absf(keyboard_inputs.x) > 0.01 else float(instructor_controls.get("pitch", 0.0))
	var roll: float = keyboard_inputs.y if absf(keyboard_inputs.y) > 0.01 else float(instructor_controls.get("roll", 0.0))
	var yaw: float = keyboard_inputs.z if absf(keyboard_inputs.z) > 0.01 else float(instructor_controls.get("yaw", 0.0))
	return Vector3(pitch, roll, yaw)

## Computes 2.5° auto-gimbal weapon fire direction for raw-stick players
static func compute_auto_gimbal_dir(
	origin: Vector3,
	forward: Vector3,
	target_pos: Vector3,
	is_raw_stick: bool = true,
	max_gimbal_deg: float = 2.5
) -> Vector3:
	var fwd_norm: Vector3 = forward.normalized()
	if not is_raw_stick:
		return fwd_norm
	
	var to_target: Vector3 = target_pos - origin
	if to_target.is_zero_approx():
		return fwd_norm
	
	var target_dir: Vector3 = to_target.normalized()
	var dot: float = clampf(fwd_norm.dot(target_dir), -1.0, 1.0)
	
	# Only targets in forward hemisphere are eligible
	if dot <= 0.0:
		return fwd_norm
	
	var angle: float = acos(dot)
	var max_gimbal_rad: float = deg_to_rad(max_gimbal_deg)
	
	if angle <= max_gimbal_rad:
		return target_dir
	else:
		return fwd_norm.slerp(target_dir, max_gimbal_rad / angle)

## Finds the best target candidate in the forward hemisphere
static func find_best_auto_gimbal_target(
	origin: Vector3,
	forward: Vector3,
	targets: Array,
	max_range: float = 1200.0,
	max_angle_deg: float = 60.0
) -> Vector3:
	var best_target := Vector3.ZERO
	var min_angle := deg_to_rad(max_angle_deg)
	var fwd_norm: Vector3 = forward.normalized()
	
	for t in targets:
		var pos: Vector3 = Vector3.ZERO
		if t is Vector3:
			pos = t
		elif t is Node3D:
			pos = t.global_position
		elif t is Dictionary:
			if t.get("destroyed", false):
				continue
			if t.has("node") and is_instance_valid(t.node):
				if t.node.is_inside_tree():
					pos = t.node.global_position
				else:
					pos = t.node.position
			if pos == Vector3.ZERO and t.has("p"):
				pos = t.p
			elif not t.has("node") and not t.has("p"):
				continue
		
		var to_t: Vector3 = pos - origin
		var dist: float = to_t.length()
		if dist < 0.1 or dist > max_range:
			continue
		
		var dir: Vector3 = to_t / dist
		var dot: float = clampf(fwd_norm.dot(dir), -1.0, 1.0)
		if dot <= 0.0:
			continue
		
		var angle: float = acos(dot)
		if angle < min_angle:
			min_angle = angle
			best_target = pos
			
	return best_target
