class_name ChineseTextLayout
extends RefCounted

static func configure_label(label: Label) -> void:
	label.language = LocaleService.current_locale()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

static func configure_rich_text(label: RichTextLabel) -> void:
	label.language = LocaleService.current_locale()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
