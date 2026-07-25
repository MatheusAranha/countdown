extends Control

@export var player_count: int = 4:
	set(value):
		player_count = clampi(value, 2, 4)

var _match: MatchAuthority
var _hand_containers: Array[VBoxContainer] = []
var _countdown_label: Label
var _lives_label: Label
var _summary_label: Label
var _continue_button: Button

func _ready() -> void:
	_match = MatchAuthority.new()
	add_child(_match)
	_match.round_started.connect(_on_round_started)
	_match.play_resolved.connect(_on_play_resolved)
	_match.round_result.connect(_on_round_result)
	_match.match_ended.connect(_on_match_ended)

	_build_ui()
	_match.start_match(player_count)

func _build_ui() -> void:
	var root_box := VBoxContainer.new()
	root_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root_box)

	var status_box := HBoxContainer.new()
	root_box.add_child(status_box)

	_countdown_label = Label.new()
	status_box.add_child(_countdown_label)

	_lives_label = Label.new()
	status_box.add_child(_lives_label)

	var hands_box := HBoxContainer.new()
	root_box.add_child(hands_box)

	for player_index in range(player_count):
		var hand_container := VBoxContainer.new()
		hand_container.name = "Hand%d" % player_index
		hands_box.add_child(hand_container)
		_hand_containers.append(hand_container)

	_summary_label = Label.new()
	root_box.add_child(_summary_label)

	_continue_button = Button.new()
	_continue_button.text = "Continue"
	_continue_button.visible = false
	_continue_button.pressed.connect(_on_continue_pressed)
	root_box.add_child(_continue_button)

func _refresh_hands() -> void:
	for player_index in range(_hand_containers.size()):
		var container := _hand_containers[player_index]
		for child in container.get_children():
			child.queue_free()
		var hand: Array[int] = _match.get_hand(player_index)
		for card_value in hand:
			var button := Button.new()
			button.text = str(card_value)
			button.pressed.connect(_on_card_pressed.bind(player_index, card_value))
			container.add_child(button)

func _on_round_started(_round_index: int, countdown_value: int) -> void:
	_countdown_label.text = "Countdown %d" % countdown_value
	_lives_label.text = "Lives: %d" % _match.lives
	_summary_label.text = ""
	_continue_button.visible = false
	_refresh_hands()

func _on_play_resolved(_player_index: int, _card_value: int, _was_valid: bool, lives_remaining: int) -> void:
	_lives_label.text = "Lives: %d" % lives_remaining
	_refresh_hands()

func _on_round_result(round_index: int, countdown_value: int, cards_correct: int, cards_burned: int, lives_remaining: int) -> void:
	_summary_label.text = "Round %d (Countdown %d) done — correct: %d, burned: %d, lives: %d" % [round_index, countdown_value, cards_correct, cards_burned, lives_remaining]
	_continue_button.visible = true

func _on_match_ended(victory: bool) -> void:
	_summary_label.text = "VICTORY" if victory else "DEFEAT"
	_continue_button.visible = false

func _on_card_pressed(player_index: int, card_value: int) -> void:
	_match.request_play(player_index, card_value)

func _on_continue_pressed() -> void:
	_match.advance_after_round_result()
