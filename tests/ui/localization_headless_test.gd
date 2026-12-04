extends SceneTree

const TITLE_SCENE := preload("res://scenes/screens/TitleScreen.tscn")
const WARNING_SCENE := preload("res://scenes/screens/WarningScreen.tscn")
const SAFE_WORD_SCENE := preload("res://scenes/screens/SafeWordScreen.tscn")
const ENDING_SCENE := preload("res://scenes/screens/EndingScreen.tscn")
const TUTORIAL_SCENE := preload("res://scenes/components/TutorialOverlay.tscn")
const OPENING_SCENE := preload("res://scenes/screens/OpeningScreen.tscn")
const GAME_SCENE := preload("res://scenes/screens/GameScreen.tscn")
const MAIN_SCENE := preload("res://scenes/Main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	assert(LocaleService.current_locale() == "zh_TW")
	for locale in ["zh_TW", "en"]:
		LocaleService.set_locale(locale)
		var is_english: bool = locale == "en"
		_check_catalog(locale)
		assert(LocaleService.default_safe_word() == ("red" if is_english else "紅色"))
		assert(GameConfig.normalize_safe_word(" ") == LocaleService.default_safe_word())
		assert(GameConfig.normalize_safe_word("custom") == "custom")
		for name in ["opening", "tutorial", "feedback", "endings"]:
			var path := LocaleService.dialogue_path(name)
			assert(FileAccess.file_exists(path))
			assert(JSON.parse_string(FileAccess.get_file_as_string(path)) is Dictionary)
		var title := TITLE_SCENE.instantiate()
		root.add_child(title)
		LocaleService.localize_tree(title)
		assert(title.get_node("StartButtonRoot/ButtonLabel").text == ("Start Game" if is_english else "遊戲開始"))
		assert(title.get_node("StartButtonRoot/ButtonLabel").get_theme_font_size("font_size") == (36 if is_english else 42))
		assert(title.get_node("CreditsButtonRoot/ButtonLabel").text == ("Credits" if is_english else "開發團隊"))
		assert(title.get_node("LanguageButton").text == ("ENG" if is_english else "繁中"))
		if not is_english:
			title.get_node("LanguageButton").emit_signal("pressed")
			assert(LocaleService.current_locale() == "en")
			assert(title.get_node("StartButtonRoot/ButtonLabel").text == "Start Game")
			assert(title.get_node("StartButtonRoot/ButtonLabel").get_theme_font_size("font_size") == 36)
		else:
			title.get_node("LanguageButton").emit_signal("pressed")
			assert(LocaleService.current_locale() == "zh_TW")
			assert(title.get_node("StartButtonRoot/ButtonLabel").text == "遊戲開始")
			assert(title.get_node("StartButtonRoot/ButtonLabel").get_theme_font_size("font_size") == 42)
		title.queue_free()
		await process_frame
		LocaleService.set_locale(locale)
		var warning := WARNING_SCENE.instantiate()
		root.add_child(warning)
		LocaleService.localize_tree(warning)
		assert(warning.get_node("ModalCenter/PromptPanel/PanelLayout/Header/Title").text == ("Adult Content Warning" if is_english else "成人內容提醒"))
		warning.queue_free()
		var opening := OPENING_SCENE.instantiate()
		root.add_child(opening)
		var opening_data := JSON.parse_string(FileAccess.get_file_as_string(LocaleService.dialogue_path("opening"))) as Dictionary
		assert(opening._entries[0]["text"] == opening_data["steps"][0]["text"])
		for authored_speaker in ["主角", "小提琴？"]:
			opening._apply_dialogue({"speaker": authored_speaker, "text": "Test"})
			var expected_speaker: String = authored_speaker
			if is_english:
				expected_speaker = "You" if authored_speaker == "主角" else "Violin?"
			assert(opening.dialogue_bubble.speaker_label.text == expected_speaker)
		opening._apply_dialogue({"speaker": "小提琴", "text": "Test"})
		assert(opening.dialogue_bubble.speaker_label.text == ("Violin" if is_english else "小提琴"))
		if is_english:
			var ending_data := JSON.parse_string(FileAccess.get_file_as_string(LocaleService.dialogue_path("endings"))) as Dictionary
			var longest_text := ""
			for ending_entry in (ending_data["entries"] as Dictionary).values():
				for step in ending_entry["steps"]:
					var step_text := str(step.get("text", ""))
					if step_text.length() > longest_text.length():
						longest_text = step_text
			opening._apply_dialogue({"text": longest_text})
			await process_frame
			var bubble := opening.dialogue_bubble as CurrentSpeechBubble
			var required_height: float = bubble.text_label.get_combined_minimum_size().y + bubble.text_margins.y + bubble.text_margins.w
			assert(bubble.size.y >= required_height)
			assert(bubble.position.y + bubble.size.y <= opening.size.y)
		opening.queue_free()
		var safe_screen := SAFE_WORD_SCENE.instantiate()
		root.add_child(safe_screen)
		LocaleService.localize_tree(safe_screen)
		assert(safe_screen.safe_word_input.text == LocaleService.default_safe_word())
		safe_screen.queue_free()
		var endings := JSON.parse_string(FileAccess.get_file_as_string(LocaleService.dialogue_path("endings"))) as Dictionary
		assert(endings["entries"].size() == 5)
		for ending_id in endings["entries"]:
			var ending := ENDING_SCENE.instantiate()
			ending.safe_word = "custom"
			ending.set_result(ending_id)
			root.add_child(ending)
			LocaleService.localize_tree(ending)
			assert(ending.ending_texts_by_type[ending_id]["title"] == endings["entries"][ending_id]["title"])
			assert(ending.heading_label.text == endings["entries"][ending_id]["title"])
			ending.queue_free()
			await process_frame
		var game := GAME_SCENE.instantiate()
		game.tutorial_mode = true
		root.add_child(game)
		var feedback := JSON.parse_string(FileAccess.get_file_as_string(LocaleService.dialogue_path("feedback"))) as Dictionary
		assert(game.psychological_dialogue_controller.entries[0]["feedback"][0] == feedback["entries"][0]["feedback"][0])
		var tutorial := game.get_node("TutorialOverlay") as TutorialOverlay
		LocaleService.localize_tree(game)
		var tutorial_data := JSON.parse_string(FileAccess.get_file_as_string(LocaleService.dialogue_path("tutorial"))) as Dictionary
		assert(tutorial._tutorial_steps[0]["heading"] == tutorial_data["steps"][0]["heading"])
		assert(tutorial._game.choice_panel != null)
		tutorial._step = 3
		tutorial._show_step()
		await process_frame
		assert(tutorial.get_node("Navigation/PreviousButton").text == ("Previous" if is_english else "上一步"))
		assert(tutorial.get_node("Navigation/NextButton").size.x == (220.0 if is_english else 160.0))
		game.queue_free()
		await process_frame
		var main := MAIN_SCENE.instantiate()
		root.add_child(main)
		LocaleService.set_locale(locale)
		main._show_title()
		assert(LocaleService.current_locale() == locale)
		assert(main.current_screen.get_node("LanguageButton").text == ("ENG" if is_english else "繁中"))
		assert(main.pause_menu.get_node("Buttons/ContinueButton/SkipLabel").text == ("Resume" if is_english else "繼續遊戲"))
		if not is_english:
			main.current_screen.get_node("LanguageButton").emit_signal("pressed")
			assert(main.pause_menu.get_node("Buttons/ContinueButton/SkipLabel").text == "Resume")
		main.queue_free()
		await process_frame
	LocaleService.set_locale("zh_TW")
	print("Localization headless tests passed.")
	quit(0)

func _check_catalog(locale: String) -> void:
	var file := FileAccess.open("res://assets/translations/ui.csv", FileAccess.READ)
	assert(file != null)
	assert(file.get_csv_line() == PackedStringArray(["keys", "zh_TW", "en"]))
	var count := 0
	while not file.eof_reached():
		var row := file.get_csv_line()
		if row.size() == 1 and row[0].is_empty():
			continue
		assert(row.size() == 3)
		var expected: String = row[2] if locale == "en" else row[1]
		assert(LocaleService.ui(row[0]) == expected)
		assert(LocaleService.ui(row[0]) != row[0])
		count += 1
	assert(count == 49)
