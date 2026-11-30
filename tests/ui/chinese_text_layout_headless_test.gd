extends SceneTree

const BUBBLE_SCENE := preload("res://scenes/components/CurrentSpeechBubble.tscn")
const TUTORIAL_SCENE := preload("res://scenes/components/TutorialOverlay.tscn")
const ENDING_SCENE := preload("res://scenes/screens/EndingScreen.tscn")
const ENDING_SCRIPT := preload("res://scripts/core/ending_screen.gd")
const CLOSING_PUNCTUATION := "，。！？；：、）》」』】〉〕,.!?;:)]}”’"
const OPENING_PUNCTUATION := "（《「『【〈〔([{“‘"

var _failures: Array[String] = []
var _checked_lines := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var bubble := BUBBLE_SCENE.instantiate() as CurrentSpeechBubble
	root.add_child(bubble)
	var dialogue_texts: Array[String] = []
	_collect_dialogue_texts(dialogue_texts)
	for viewport_width in [1440.0, 1024.0]:
		bubble.max_width = minf(1000.0, viewport_width - 56.0)
		var expected_text_width := bubble.max_width - bubble.text_margins.x - bubble.text_margins.z
		for source in dialogue_texts:
			bubble.set_dialogue_text(source)
			bubble.finish_dialogue_stream()
			await process_frame
			_check_label(bubble.text_label, source, expected_text_width, viewport_width)
		await _check_tutorial(viewport_width)
		await _check_fallback_endings(viewport_width)

	if _failures.is_empty():
		print("Chinese text layout passed: %d dialogue entries, %d rendered lines." % [dialogue_texts.size(), _checked_lines])
		quit(0)
	else:
		for failure in _failures:
			printerr(failure)
		quit(1)

func _collect_dialogue_texts(out: Array[String]) -> void:
	var opening: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/dialogue/opening.json"))
	for step in opening.get("steps", []):
		var value := str((step as Dictionary).get("text", ""))
		if not value.is_empty():
			out.append(value)
	var feedback: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/dialogue/feedback.json"))
	for entry in feedback.get("entries", []):
		var item := entry as Dictionary
		for value in item.get("feedback", []):
			out.append(str(value))
		for response in (item.get("response", {}) as Dictionary).values():
			for value in response:
				out.append(str(value))
	var endings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/dialogue/endings.json"))
	for entry in (endings.get("entries", {}) as Dictionary).values():
		var item := entry as Dictionary
		var transition := str(item.get("transition_line", ""))
		if not transition.is_empty():
			out.append(transition)
		for step in item.get("steps", []):
			var value := str((step as Dictionary).get("text", ""))
			if not value.is_empty():
				out.append(value)

func _check_label(label: Label, source: String, expected_width: float, viewport_width: float) -> void:
	if absf(label.size.x - expected_width) > 1.0:
		_failures.append("Label width changed at %.0f: %.1f / %.1f" % [viewport_width, label.size.x, expected_width])
	var lines: Array[String] = []
	var line_starts: Array[int] = []
	var previous_y := -999.0
	for index in label.text.length():
		var bounds := label.get_character_bounds(index)
		if bounds.size == Vector2.ZERO:
			continue
		if bounds.position.y > previous_y + 1.0:
			lines.append("")
			line_starts.append(index)
			previous_y = bounds.position.y
		if bounds.end.x > expected_width + 1.0:
			_failures.append("Label overflow at %.0f: %s" % [viewport_width, source])
		lines[lines.size() - 1] += label.text[index]
	for line_index in lines.size():
		_check_line_boundaries(lines[line_index], source, viewport_width, line_starts[line_index])
	_checked_lines += lines.size()
	if label.get_visible_line_count() < label.get_line_count():
		_failures.append("Label clips lines at %.0f: %s" % [viewport_width, source])

func _check_tutorial(viewport_width: float) -> void:
	var tutorial: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/dialogue/tutorial.json"))
	var card_widths := [530.0, 655.0, 610.0, 715.0]
	var overlay := TUTORIAL_SCENE.instantiate() as Control
	overlay.set_script(null)
	overlay.set_anchors_preset(Control.PRESET_TOP_LEFT)
	overlay.size = Vector2(viewport_width, 1024.0)
	root.add_child(overlay)
	var card := overlay.get_node("TutorialCard") as PanelContainer
	var body := overlay.get_node("TutorialCard/Margin/Content/Body") as RichTextLabel
	body.language = "zh_TW"
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for index in 4:
		var card_width := minf(card_widths[index], viewport_width - 36.0)
		var width := card_width - 56.0
		body.custom_minimum_size.x = width
		card.custom_minimum_size.x = card_width
		var source := str((tutorial["steps"][index] as Dictionary).get("body", ""))
		body.text = source
		card.reset_size()
		await process_frame
		if card.size.x > card_width + 1.0 or body.size.x > width + 1.0:
			_failures.append("Tutorial card expands at %.0f step %d: card %.1f / body %.1f" % [viewport_width, index, card.size.x, body.size.x])
		for line in body.get_line_count():
			_checked_lines += 1
			if body.get_line_width(line) > body.size.x + 1.0:
				_failures.append("Tutorial overflow at %.0f step %d line %d" % [viewport_width, index, line])
		var tag_pattern := RegEx.create_from_string("\\[/?color[^]]*\\]")
		var expected_plain := tag_pattern.sub(source, "", true)
		var plain := body.get_parsed_text()
		if plain != expected_plain:
			_failures.append("Tutorial text or paragraph break changed at step %d" % index)
		var rich_lines := {}
		for character_index in plain.length():
			if plain[character_index] == "\n":
				continue
			var line_index := body.get_character_line(character_index)
			if line_index < 0:
				continue
			if not rich_lines.has(line_index):
				rich_lines[line_index] = {"text": "", "start": character_index}
			rich_lines[line_index]["text"] += plain[character_index]
		for rich_line in rich_lines.values():
			_check_line_boundaries(rich_line["text"], plain, viewport_width, rich_line["start"])
	overlay.queue_free()

func _check_fallback_endings(viewport_width: float) -> void:
	var screen := ENDING_SCENE.instantiate() as Control
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(viewport_width, 1024.0)
	root.add_child(screen)
	await process_frame
	var body := screen.get_node("OuterMargin/Layout/EndingBody") as Label
	var expected_width := viewport_width * 0.45 - 100.0
	for entry in ENDING_SCRIPT.DEFAULT_ENDING_TEXTS.values():
		var source := str((entry as Dictionary).get("body", ""))
		body.text = source
		await process_frame
		_check_label(body, source, expected_width, viewport_width)
	screen.queue_free()

func _check_line_boundaries(line: String, source: String, viewport_width: float, start_index: int) -> void:
	if line.is_empty():
		return
	if start_index > 0 and source[start_index - 1] != "\n" and CLOSING_PUNCTUATION.contains(line[0]):
		_failures.append("Closing punctuation starts a line at %.0f: %s / %s" % [viewport_width, line, source])
	if OPENING_PUNCTUATION.contains(line[-1]):
		_failures.append("Opening punctuation ends a line at %.0f: %s / %s" % [viewport_width, line, source])
