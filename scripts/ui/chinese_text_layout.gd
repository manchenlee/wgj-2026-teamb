class_name ChineseTextLayout
extends RefCounted

const LANGUAGE := "zh_TW"

static func configure_label(label: Label) -> void:
	label.language = LANGUAGE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

static func configure_rich_text(label: RichTextLabel) -> void:
	label.language = LANGUAGE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
