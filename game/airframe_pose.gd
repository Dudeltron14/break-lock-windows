extends RefCounted
## Drive the visual model from normalized game controls, independent of flight physics.

var nozzles: Dictionary[MeshInstance3D, int] = {}
var controls: Dictionary[MeshInstance3D, int] = {}
var rudders: Dictionary[MeshInstance3D, int] = {}
var wing_flaps: Dictionary[MeshInstance3D, int] = {}
var wing_folds: Dictionary[MeshInstance3D, int] = {}

func bind(airframe: Node3D) -> bool:
    nozzles.clear()
    controls.clear()
    rudders.clear()
    wing_flaps.clear()
    wing_folds.clear()
    for part in airframe.find_children("*", "MeshInstance3D", true, false):
        var mesh := part as MeshInstance3D
        var fold := mesh.find_blend_shape_by_name(&"WingFold")
        if fold != -1:
            wing_folds[mesh] = fold
        var opening := mesh.find_blend_shape_by_name(&"NozzleOpen")
        var deflection := mesh.find_blend_shape_by_name(&"Flaps")
        if deflection == -1:
            deflection = mesh.find_blend_shape_by_name(&"Stabilators")
        if deflection == -1:
            deflection = mesh.find_blend_shape_by_name(&"Canards")
        var wing_flap := mesh.find_blend_shape_by_name(&"WingFlaps")
        # The auxiliary surface input drives stabilators on the F-16.
        if wing_flap == -1:
            wing_flap = mesh.find_blend_shape_by_name(&"StabilatorPitch")
        if wing_flap != -1:
            wing_flaps[mesh] = wing_flap
        var yaw := mesh.find_blend_shape_by_name(&"Rudders")
        if yaw != -1:
            rudders[mesh] = yaw
        if opening != -1:
            nozzles[mesh] = opening
        if deflection != -1:
            controls[mesh] = deflection
    return not nozzles.is_empty()

func _set_bs(mesh: MeshInstance3D, idx: int, val: float) -> void:
    if is_instance_valid(mesh) and idx >= 0 and idx < mesh.get_blend_shape_count():
        mesh.set_blend_shape_value(idx, val)

func set_pose(throttle: float, deployment: float, yaw: float = 0.0, flap: float = 0.0, fold: float = 0.0) -> void:
    for mesh in wing_folds:
        _set_bs(mesh, wing_folds[mesh], clampf(fold, 0.0, 1.0))
    for mesh in wing_flaps:
        _set_bs(mesh, wing_flaps[mesh], clampf(flap, 0.0, 1.0))
    for mesh in rudders:
        _set_bs(mesh, rudders[mesh], clampf(yaw, -1.0, 1.0))
    for mesh in nozzles:
        _set_bs(mesh, nozzles[mesh], clampf(throttle, 0.0, 1.0))
    for mesh in controls:
        _set_bs(mesh, controls[mesh], clampf(deployment, 0.0, 1.0))
