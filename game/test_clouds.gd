extends SceneTree

func _initialize() -> void:
    call_deferred("_test")

func _test() -> void:
    var scene: Node3D = load("res://main.tscn").instantiate()
    root.add_child(scene)
    var clouds := scene.get_node_or_null("CloudField") as MultiMeshInstance3D
    if clouds == null or clouds.multimesh == null or clouds.multimesh.instance_count < 50:
        push_error("CLOUD_TEST missing scattered cloud field")
        quit(1)
        return
    var material := clouds.material_override as ShaderMaterial
    if material == null:
        push_error("CLOUD_TEST missing soft cloud material")
        quit(1)
        return
    var first := clouds.multimesh.get_instance_transform(0).origin
    var second := clouds.multimesh.get_instance_transform(1).origin
    if first == second or first.y < 1000 or second.y < 1000:
        push_error("CLOUD_TEST cloud instances must be scattered above the terrain")
        quit(1)
        return
    scene._set_sky_time(900.0)
    var night: Color = material.get_shader_parameter("tint")
    scene._set_sky_time(0.0)
    var day: Color = material.get_shader_parameter("tint")
    if night.get_luminance() >= day.get_luminance():
        push_error("CLOUD_TEST clouds should darken at night")
        quit(1)
        return
    print("CLOUD_TEST scattered, softly shaded clouds follow the sky cycle")
    quit(0)
