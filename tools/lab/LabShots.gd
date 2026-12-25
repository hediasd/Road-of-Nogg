## LabShots - the pictures of a case.
##
## They go to `battle_output/lab/<case>/<seconds>.png`, with all of them in reading order on
## `sheet.png`. The seconds are battle time after `play` began, so the picture is the first
## frame that far in; 0.0 is the opened state. Needs a window, since it needs a renderer.

extends RefCounted

const LabCase = preload("res://tools/lab/LabCase.gd")
const Paths = preload("res://battle/BattleOutputPaths.gd")


## Renders one case's pictures in the Lab and prints what happened when. Returns whether
## nothing was wrong with it. Pictures that all come before the first event show nothing of
## it, so that is wrong too: it happens when an action has become slower since.
static func take(lab: Node, path: String) -> bool:
	var case := LabCase.read(path)
	var problems: Array[String] = await lab.open_case(case)
	if not problems.is_empty():
		for problem in problems:
			printerr("LAB %s: %s" % [case["name"], problem])
		if lab.station == null or lab.station.problem != "":
			return false
	var folder := ProjectSettings.globalize_path(Paths.pathFor(Paths.LAB, case["name"]))
	DirAccess.make_dir_recursive_absolute(folder)
	for old in DirAccess.get_files_at(folder):
		if old.get_extension() == "png":
			DirAccess.remove_absolute(folder.path_join(old))

	var shots: Array = case["shots"].map(func(seconds: Variant) -> float: return float(seconds))
	shots.sort()
	var pictures: Array[Image] = []
	var plays := false
	# The windows inside the view are drawn a frame behind it.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for seconds: float in shots:
		if seconds > 0.0 and not plays:
			plays = true
			lab.play_case()
		while lab.clock.elapsed < seconds - 0.001:
			await RenderingServer.frame_post_draw
		var picture: Image = lab.picture()
		picture.save_png(folder.path_join("%s.png" % seconds))
		pictures.append(picture)
	_sheet(pictures).save_png(folder.path_join("sheet.png"))
	while lab.playing:
		await lab.get_tree().process_frame
	print("LAB %s: %d pictures in %s" % [case["name"], pictures.size(), folder])
	for beat: Dictionary in lab.beats:
		print("  %.3f  %s  %s" % [beat["at"], beat["what"], beat["detail"]])
	var problem: String = lab.station.problem
	if problem == "" and lab.beats.size() > 1 and shots[-1] < lab.beats[0]["at"]:
		problem = "its pictures end at %s s, before anything happens; change its shots" % shots[-1]
	if problem != "":
		printerr("LAB %s: %s" % [case["name"], problem])
	return problems.is_empty() and problem == ""


static func _sheet(pictures: Array[Image]) -> Image:
	var columns := ceili(sqrt(pictures.size()))
	var size := pictures[0].get_size()
	var sheet := Image.create(size.x * columns, size.y * ceili(pictures.size() / float(columns)), false,
		Image.FORMAT_RGB8)
	for index in pictures.size():
		sheet.blit_rect(pictures[index], Rect2i(Vector2i.ZERO, size), Vector2i(index % columns, index / columns) * size)
	return sheet
