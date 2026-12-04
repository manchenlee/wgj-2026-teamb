class_name LocaleService
extends Node

const CHINESE := "zh_TW"
const ENGLISH := "en"
const UI_TRANSLATIONS := [
	preload("res://assets/translations/ui.zh_TW.translation"),
	preload("res://assets/translations/ui.en.translation"),
]
const SCENE_KEYS := [
	"ui.TitleScreen.StartButtonRoot/ButtonLabel.text",
	"ui.TitleScreen.CreditsButtonRoot/ButtonLabel.text",
	"ui.WarningScreen.ModalCenter/PromptPanel/PanelLayout/Header/Title.text",
	"ui.WarningScreen.ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/ButtonRow/LeaveButton.text",
	"ui.WarningScreen.ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/ButtonRow/ContinueButton.text",
	"ui.WarningScreen.BodyLabel.text",
	"ui.SafeWordScreen.ModalCenter/PromptPanel/PanelLayout/Header/Title.text",
	"ui.SafeWordScreen.ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/PromptLabel.text",
	"ui.SafeWordScreen.ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/SafeWordInput.placeholder_text",
	"ui.SafeWordScreen.ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/ButtonRow/ResetButton.text",
	"ui.SafeWordScreen.ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/ButtonRow/ContinueButton.text",
	"ui.EndingScreen.ChapterTitle/RestartButtons/RestartButton.button_text",
	"ui.EndingScreen.ChapterTitle/RestartButtons/BackToTitleButton.button_text",
	"ui.EndingScreen.FeedbackSurvey/FeedbackTitle.text",
	"ui.CreditsScreen.Scroll/Content/TeamHeading.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor1/Name.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor1/Roles.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor2/Name.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor2/Roles.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor3/Name.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor3/Roles.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor4/Roles.text",
	"ui.CreditsScreen.Scroll/Content/TeamColumns/Inner/Rows/Contributor5/Roles.text",
	"ui.CreditsScreen.Scroll/Content/AssetsHeading.text",
	"ui.CreditsScreen.Scroll/Content/AssetColumns/Inner/Rows/Music/Category.text",
	"ui.CreditsScreen.Scroll/Content/AssetColumns/Inner/Rows/Sound/Category.text",
	"ui.CreditsScreen.Scroll/Content/AssetColumns/Inner/Rows/Sound/Description.text",
	"ui.CreditsScreen.BackButton/Label.text",
	"ui.InteractionModeToggle.SwitchHintGroup/ToggleButton.tooltip_text",
	"ui.PauseMenu.Buttons/ContinueButton.button_text",
	"ui.PauseMenu.Buttons/TitleButton.button_text",
	"ui.PauseMenu.Buttons/ExitButton.button_text",
	"ui.TutorialOverlay.Navigation/PreviousButton.text",
	"ui.TutorialOverlay.Navigation/NextButton.text",
	"ui.UiToggleHint.ActionLabel.text",
]

static var _initialized: bool = false

func _ready() -> void:
	initialize()

static func initialize() -> void:
	if _initialized:
		return
	_initialized = true
	for translation in UI_TRANSLATIONS:
		TranslationServer.add_translation(translation)
	TranslationServer.set_locale(CHINESE)

static func set_locale(next_locale: String) -> void:
	initialize()
	if next_locale != CHINESE and next_locale != ENGLISH:
		return
	TranslationServer.set_locale(next_locale)
	DisplayServer.window_set_title(ui("project.display_name"))

static func current_locale() -> String:
	initialize()
	return TranslationServer.get_locale()

static func ui(key: String) -> String:
	initialize()
	return TranslationServer.translate(key)

static func dialogue_path(name: String) -> String:
	return "res://assets/dialogue/%s%s.json" % [name, "_en" if current_locale() == ENGLISH else ""]

static func feedback_path(path: String) -> String:
	if current_locale() == ENGLISH and path == "res://assets/dialogue/feedback.json":
		return dialogue_path("feedback")
	return path

static func default_safe_word() -> String:
	return "red" if current_locale() == ENGLISH else "紅色"

static func display_speaker(authored_speaker: String) -> String:
	if current_locale() != ENGLISH:
		return authored_speaker
	match authored_speaker:
		"主角":
			return ui("code.player_speaker")
		"小提琴":
			return ui("code.companion_speaker")
		"小提琴？":
			return ui("code.companion_speaker") + "?"
	return authored_speaker

static func localize_tree(root: Node) -> void:
	for key: String in SCENE_KEYS:
		var parts: PackedStringArray = key.split(".")
		var scene_name: String = parts[1]
		var suffix: String = key.substr(("ui." + scene_name + ".").length())
		var last_dot: int = suffix.rfind(".")
		var node_path: String = suffix.substr(0, last_dot)
		var property_name: String = suffix.substr(last_dot + 1)
		if key == "ui.WarningScreen.BodyLabel.text":
			node_path = "ModalCenter/PromptPanel/PanelLayout/ContentMargin/Content/BodyLabel"
		_apply_to_named_roots(root, scene_name, node_path, property_name, key)

static func _apply_to_named_roots(root: Node, scene_name: String, node_path: String, property_name: String, key: String) -> void:
	if root.name == scene_name or (scene_name == "UiToggleHint" and root.name == "UiHint"):
		var target := root.get_node_or_null(node_path)
		if target != null:
			target.set(property_name, ui(key))
	for child in root.get_children():
		_apply_to_named_roots(child, scene_name, node_path, property_name, key)
