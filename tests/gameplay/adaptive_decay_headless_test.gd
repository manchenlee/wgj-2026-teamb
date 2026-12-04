extends SceneTree

const MODEL := preload("res://scripts/gameplay/arousal_model.gd")
const PHASE := preload("res://data/phases/phase_config.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var fixed = PHASE.new({"adaptive_decay_enabled": false})
	check(is_equal_approx(fixed.physical_decay_rate, 0.2), "Fixed physical initial rate")
	check(is_equal_approx(fixed.emotional_decay_rate, 0.2), "Fixed emotional initial rate")
	check(fixed.choice_penalty_values["bad"] == 8.0, "Wrong choice penalty")
	check(fixed.choice_timeout_emotional_penalty == 3.0, "No-choice penalty")
	check(fixed.physical_activity_grace_seconds == 2.8 and fixed.emotional_activity_grace_seconds == 2.8, "Activity grace config")
	var model = MODEL.new()
	model.set_phase_config(fixed)
	model.reset()
	model.record_physical_outcome(100.0)
	model.record_emotional_outcome(-100.0)
	check(model.physical_outcome_counter == 24.0 and model.emotional_outcome_counter == -8.0, "Independent saturation")
	check(model.get_physical_decay_rate() == 0.2 and model.get_emotional_decay_rate() == 0.2, "Disabled adaptive uses fixed rates")
	model.refresh_physical_activity()
	model.refresh_emotional_activity()
	model.apply_decay(2.0)
	check(is_equal_approx(model.physical, 10.0) and is_equal_approx(model.emotional, 10.0), "Grace blocks both decays")
	model.apply_decay(1.0)
	check(is_equal_approx(model.physical, 9.8) and is_equal_approx(model.emotional, 9.8), "Fixed decay resumes after grace")
	var adaptive = PHASE.new({"adaptive_decay_enabled": true})
	model.set_phase_config(adaptive)
	model.reset()
	check(is_equal_approx(model.get_physical_decay_rate(), 0.2) and is_equal_approx(model.get_emotional_decay_rate(), 0.2), "Adaptive initial rates")
	var last_physical := 0.5
	for counter in range(-24, 25):
		model.physical_outcome_counter = float(counter)
		var rate := model.get_physical_decay_rate()
		check(rate >= 0.05 - 0.0001 and rate <= 0.5 + 0.0001, "Physical bounds")
		check(rate <= last_physical + 0.0001, "Physical monotonicity")
		last_physical = rate
	check(is_equal_approx(model.get_physical_decay_rate(), 0.05), "Physical positive saturation")
	model.physical_outcome_counter = -24.0
	check(is_equal_approx(model.get_physical_decay_rate(), 0.5), "Physical negative saturation")
	var last_emotional := 0.5
	for counter in range(-8, 9):
		model.emotional_outcome_counter = float(counter)
		var rate := model.get_emotional_decay_rate()
		check(rate >= 0.05 - 0.0001 and rate <= 0.5 + 0.0001, "Emotional bounds")
		check(rate <= last_emotional + 0.0001, "Emotional monotonicity")
		last_emotional = rate
	check(is_equal_approx(model.get_emotional_decay_rate(), 0.05), "Emotional positive saturation")
	model.emotional_outcome_counter = -8.0
	check(is_equal_approx(model.get_emotional_decay_rate(), 0.5), "Emotional negative saturation")
	model.reset()
	model.record_physical_outcome(-5.0)
	model.record_emotional_outcome(-2.5)
	var physical_before := model.get_physical_decay_rate()
	var emotional_before := model.get_emotional_decay_rate()
	model.record_physical_outcome(1.0)
	model.record_emotional_outcome(1.0)
	check(model.get_physical_decay_rate() < physical_before and model.get_emotional_decay_rate() < emotional_before, "Recovery after mistakes")
	model.reset()
	check(model.physical_outcome_counter == 0.0 and model.emotional_outcome_counter == 0.0, "New run resets counters")
	if failures.is_empty():
		print("Adaptive decay headless tests passed.")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)

func check(condition: bool, label: String) -> void:
	if not condition:
		failures.append(label)
