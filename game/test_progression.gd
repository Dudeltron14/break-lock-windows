extends SceneTree

const Progression = preload("res://progression.gd")
const PaintFinish = preload("res://planes/skins/finishes/paint_finish.gd")
const VoidBloom = preload("res://planes/skins/finishes/void_bloom.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	print("======================================================================")
	print("  TESTING PROGRESSION, PER-PLANE SKINS, COLLECTION & ACHIEVEMENTS UI")
	print("======================================================================")

	var tmp_save := "user://test_progression_tmp.json"
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))

	var prog := Progression.new(tmp_save)

	# 1. Default skins unlocked on all 6 planes, unlockable skins locked
	for p in range(6):
		assert(prog.is_skin_unlocked(p, "default"), "Default skin must be unlocked")
		assert(not prog.is_skin_unlocked(p, "arctic-signal"), "Unlockable skin must start locked")
		assert(not prog.equip_skin(p, "arctic-signal"), "Cannot equip locked skin")

	# 2. Per-plane isolation: 35 kills in F-16 (0) unlocks arctic-signal & apex-red ONLY for F-16 (0)
	for k in range(35):
		prog.record_kill(0, "Guns" if k < 25 else "Missile", 5 if k == 4 else 1)
	assert(prog.is_skin_unlocked(0, "arctic-signal"), "F-16 arctic-signal must unlock at 35 kills")
	assert(prog.is_skin_unlocked(0, "apex-red"), "F-16 apex-red must unlock at 25 gun kills")
	assert(prog.is_skin_unlocked(0, "sunset-edition"), "F-16 sunset-edition must unlock on 5-kill streak")
	assert(not prog.is_skin_unlocked(1, "arctic-signal"), "F/A-18F arctic-signal must stay LOCKED")
	assert(not prog.is_skin_unlocked(3, "arctic-signal"), "Su-35 arctic-signal must stay LOCKED")
	assert(prog.equip_skin(0, "arctic-signal"), "Equipping unlocked F-16 skin must succeed")
	assert(prog.get_equipped_skin(0) == "arctic-signal", "Equipped F-16 skin must persist")

	# 3. 15 missile evasions in Su-35 unlocks pop-art ONLY for Su-35
	var ue: Array[Dictionary] = []
	for _e in range(15):
		ue = prog.record_missile_evasion(3)
	assert(ue.size() == 1 and ue[0].skin_slug == "pop-art", "15 evasions in Su-35 must unlock pop-art")
	assert(not prog.is_skin_unlocked(0, "pop-art"), "Su-35 evasion unlock must NOT unlock F-16 pop-art")

	# 4. 3 match wins in MiG-25 unlocks jade-kintsugi
	prog.record_match_win(4, 6)
	prog.record_match_win(4, 8)
	assert(not prog.is_skin_unlocked(4, "jade-kintsugi"), "2 wins must not yet unlock jade-kintsugi")
	var uw := prog.record_match_win(4, 5)
	assert(uw.size() == 1 and uw[0].skin_slug == "jade-kintsugi", "3rd match win in MiG-25 must unlock jade-kintsugi")

	# 4b. Verify MYTHIC Void Bloom unlocks at 150 kills per aircraft & binds shader surfaces
	for _k2 in range(115):
		prog.record_kill(0, "Missile", 1)
	assert(prog.is_skin_unlocked(0, "void-bloom"), "F-16 void-bloom MYTHIC must unlock at 150 kills")
	assert(not prog.is_skin_unlocked(1, "void-bloom"), "F/A-18F void-bloom must stay LOCKED")
	assert(prog.equip_skin(0, "void-bloom"), "Equipping unlocked MYTHIC void-bloom must succeed")
	assert(prog.get_equipped_skin(0) == "void-bloom", "Equipped MYTHIC void-bloom must persist")

	# 5. Verify persistence reload
	var prog2 := Progression.new(tmp_save)
	assert(prog2.get_equipped_skin(0) == "void-bloom", "Equipped skin must survive reload")
	assert(prog2.is_skin_unlocked(4, "jade-kintsugi"), "MiG-25 jade-kintsugi must survive reload")
	assert(prog2.get_summary_stats().completed == 7, "Summary completed count must be 7")

	# 6. Verify all 42 livery GLBs + 6 detail maps + 48 thumbnails exist & load in Godot
	for p in range(6):
		for s in Progression.SKIN_CATALOG:
			var glb_p := Progression.get_skin_glb_path(p, s.slug)
			var thm_p := Progression.get_skin_thumb_path(p, s.slug)
			assert(ResourceLoader.exists(glb_p), "Missing GLB: %s" % glb_p)
			assert(ResourceLoader.exists(thm_p), "Missing thumbnail: %s" % thm_p)
		var vb_scene := load(Progression.get_skin_glb_path(p, "void-bloom")) as PackedScene
		var vb_inst := vb_scene.instantiate() as Node3D
		var vb_surfaces := VoidBloom.apply_to(vb_inst)
		assert(vb_surfaces >= 2, "VoidBloom shader must bind painted surfaces on plane %d (got %d)" % [p, vb_surfaces])
		vb_inst.free()
	for slug in PaintFinish.PALETTES:
		var dp := Progression.get_skin_detail_path(slug)
		assert(ResourceLoader.exists(dp), "Missing finish detail map: %s" % dp)

	# 7. Verify CollectionScreen & AchievementsScreen open cleanly in main.tscn
	var scene: Node3D = load("res://main.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene._open_collection_screen()
	await process_frame
	assert(scene.collection_screen.visible, "Collection screen must open")
	scene._open_achievements_screen()
	await process_frame
	assert(scene.achievements_screen.visible and not scene.collection_screen.visible, "Achievements screen must open")
	scene._close_progression_screens()

	# Clean up temp save
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	scene.queue_free()
	await process_frame

	print("  -> ALL 7 PROGRESSION, 36-SKIN ASSET, & UI SCREEN TESTS PASSED!")
	print("======================================================================")
	quit(0)
