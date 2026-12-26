extends Node2D

const W := 960.0
const H := 540.0
const FLOOR_Y := 430.0
const PLAYER_X := 205.0
const GRAVITY := 1950.0
const FALL_GRAVITY_MULT := 1.32
const JUMP_VELOCITY := -710.0
const JUMP_CUT_VELOCITY := -260.0
const FAST_FALL_VELOCITY := 680.0
const COYOTE_TIME := 0.11
const JUMP_BUFFER_TIME := 0.14
const SLIDE_BUFFER_TIME := 0.16
const SLIDE_DURATION := 0.56
const VAULT_DURATION := 0.52

const RUN_FRAMES := ["res://assets/sprites/run_1.png", "res://assets/sprites/run_2.png", "res://assets/sprites/run_3.png", "res://assets/sprites/run_4.png"]
const SPRITES := {
	"jump": "res://assets/sprites/jump.png",
	"slide": "res://assets/sprites/slide.png",
	"vault_1": "res://assets/sprites/vault_1.png",
	"vault_2": "res://assets/sprites/vault_2.png",
	"stun": "res://assets/sprites/stun.png",
	"drone": "res://assets/sprites/drone.png",
	"coin": "res://assets/sprites/coin.png",
	"vent": "res://assets/sprites/vent.png",
	"barrier": "res://assets/sprites/barrier.png",
	"crate": "res://assets/sprites/crate.png"
}

var textures: Dictionary = {}
var run_textures: Array[Texture2D] = []
var game_state := "menu"
var difficulty := "Medium"
var player_y := FLOOR_Y
var player_vy := 0.0
var on_ground := true
var slide_timer := 0.0
var vault_timer := 0.0
var stun_anim_timer := 0.0
var stunned_on_end := false
var fell_in_gap := false
var game_over_title := "CAUGHT!"
var game_over_subtitle := "Security Drone menangkapmu"
var coyote_timer := 0.0
var jump_buffer_timer := 0.0
var slide_buffer_timer := 0.0
var jump_held := false
var player_scale := Vector2.ONE
var player_tilt := 0.0
var footstep_timer := 0.0
var anim_time := 0.0
var world_speed := 330.0
var distance_score := 0
var coin_score := 0
var last_coin_milestone := 0
var best_score := 0
var new_best_shown := false
var drone_gap := 185.0
var drone_y := FLOOR_Y - 86.0
var drone_tilt := 0.0
var bg_scroll := 0.0
var spawn_timer := 1.0
var coin_spawn_timer := 1.4
var obstacles: Array[Dictionary] = []
var coins: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var popups: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var hit_flash := 0.0
var shake_timer := 0.0
var shake_strength := 0.0
const SFX_CONFIG := {
	"game_over": {"path": "res://assets/audio/sound-fx-game-over-.mp3", "volume_db": 0.0},
	"jump": {"path": "res://assets/audio/sound-fx-jump.mp3", "volume_db": -2.0},
	"slide": {"path": "res://assets/audio/sound-fx-slide.mp3", "volume_db": -2.0},
}
var music_player: AudioStreamPlayer
var sfx_players: Dictionary = {}
var music_muted := false

func _ready() -> void:
	rng.randomize()
	_setup_music()
	_setup_sfx()
	for path in SPRITES.values():
		textures[path] = load(path)
	for path in RUN_FRAMES:
		run_textures.append(load(path))
	_load_best_score()
	queue_redraw()

func _setup_music() -> void:
	# Original looping chiptune soundtrack for menu and gameplay.
	music_player = AudioStreamPlayer.new()
	music_player.name = "MusicPlayer"
	var music_stream := load("res://assets/audio/rooftop_escape_theme.wav")
	if music_stream is AudioStreamWAV:
		var wav := music_stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		# Ensure loop_end covers the entire WAV length when .import has loop_mode=0.
		var total_frames := int(round(wav.get_length() * float(wav.mix_rate)))
		if total_frames > 0:
			wav.loop_end = total_frames
		music_player.stream = wav
	elif music_stream is AudioStream:
		music_player.stream = music_stream
	if music_player.stream != null:
		music_player.volume_db = -6.0
		music_player.finished.connect(_on_music_finished)
		add_child(music_player)
		music_player.play()

func _on_music_finished() -> void:
	if not music_muted and music_player != null and music_player.stream != null:
		music_player.play()

func _ensure_playtime_music() -> void:
	if music_player == null or music_player.stream == null:
		return
	music_player.stream_paused = false
	if music_muted:
		if music_player.playing:
			music_player.stop()
		return
	var target_db := -6.0 if game_state == "playing" else -12.0
	var game_over_player: AudioStreamPlayer = sfx_players.get("game_over")
	if game_over_player != null and game_over_player.playing:
		target_db = -24.0
	music_player.volume_db = lerpf(music_player.volume_db, target_db, 0.12)
	if not music_player.playing:
		music_player.play()

func _setup_sfx() -> void:
	for key in SFX_CONFIG.keys():
		var cfg: Dictionary = SFX_CONFIG[key]
		var player := AudioStreamPlayer.new()
		player.name = "Sfx_" + key
		var sfx_stream := load(cfg.path)
		if sfx_stream is AudioStreamMP3:
			var mp3 := sfx_stream as AudioStreamMP3
			mp3.loop = false
			player.stream = mp3
		elif sfx_stream is AudioStream:
			player.stream = sfx_stream
		if player.stream != null:
			player.volume_db = float(cfg.volume_db)
			add_child(player)
			sfx_players[key] = player

func _play_sfx(key: String) -> void:
	var player: AudioStreamPlayer = sfx_players.get(key)
	if player != null and player.stream != null:
		player.stop()
		player.play()

func _stop_sfx(key: String) -> void:
	var player: AudioStreamPlayer = sfx_players.get(key)
	if player != null and player.playing:
		player.stop()

func _process(delta: float) -> void:
	anim_time += delta
	bg_scroll += delta * (world_speed if game_state == "playing" else 45.0)
	_ensure_playtime_music()
	_update_particles(delta)
	_update_popups(delta)
	if shake_timer > 0.0:
		shake_timer = maxf(0.0, shake_timer - delta)
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
	if game_state == "playing":
		_update_game(delta)
	elif game_state == "game_over" and stunned_on_end:
		if stun_anim_timer > 0.0:
			stun_anim_timer = maxf(0.0, stun_anim_timer - delta)
		player_scale = player_scale.lerp(Vector2.ONE, minf(1.0, delta * 12.0))
		player_tilt = lerpf(player_tilt, 0.0, minf(1.0, delta * 10.0))
		if player_y < FLOOR_Y and _has_roof_at(PLAYER_X):
			player_vy += GRAVITY * delta
			player_y += player_vy * delta
			if player_y >= FLOOR_Y:
				player_y = FLOOR_Y
				player_vy = 0.0
				player_scale = Vector2(1.20, 0.80)
		var target_drone_y := clampf(player_y - 48.0, 70.0, H - 44.0)
		drone_y = lerpf(drone_y, target_drone_y, minf(1.0, delta * 6.0))
		drone_tilt = lerpf(drone_tilt, 0.0, minf(1.0, delta * 8.0))
	elif game_state == "game_over" and fell_in_gap:
		if player_y < H + 90.0:
			player_vy += GRAVITY * FALL_GRAVITY_MULT * delta
			player_y = minf(H + 90.0, player_y + player_vy * delta)
			player_tilt = lerpf(player_tilt, 0.28, minf(1.0, delta * 8.0))
	queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		if event.pressed and event.keycode == KEY_M:
			music_muted = not music_muted
			_save_config()
			_ensure_playtime_music()
			return
		if event.pressed and event.keycode == KEY_Q and game_state == "paused":
			game_state = "menu"
			return
		match event.keycode:
			KEY_ENTER, KEY_SPACE:
				if event.pressed:
					if game_state == "menu" or game_state == "game_over":
						_start_game()
					elif game_state == "playing":
						jump_held = true
						jump_buffer_timer = JUMP_BUFFER_TIME
					elif game_state == "paused":
						game_state = "playing"
				else:
					jump_held = false
					if game_state == "playing" and player_vy < JUMP_CUT_VELOCITY:
						player_vy = JUMP_CUT_VELOCITY
			KEY_S, KEY_DOWN:
				if event.pressed and game_state == "playing":
					_request_slide()
			KEY_ESCAPE:
				if event.pressed:
					if game_state == "playing":
						game_state = "paused"
					elif game_state == "paused":
						game_state = "playing"
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if game_state == "playing":
				jump_held = true
				jump_buffer_timer = JUMP_BUFFER_TIME
		else:
			jump_held = false
			if game_state == "playing" and player_vy < JUMP_CUT_VELOCITY:
				player_vy = JUMP_CUT_VELOCITY

func _start_game() -> void:
	game_state = "playing"
	player_y = FLOOR_Y
	player_vy = 0.0
	on_ground = true
	slide_timer = 0.0
	vault_timer = 0.0
	stun_anim_timer = 0.0
	stunned_on_end = false
	fell_in_gap = false
	game_over_title = "CAUGHT!"
	game_over_subtitle = "Security Drone menangkapmu"
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	slide_buffer_timer = 0.0
	jump_held = false
	player_scale = Vector2.ONE
	player_tilt = 0.0
	footstep_timer = 0.0
	distance_score = 0
	coin_score = 0
	last_coin_milestone = 0
	new_best_shown = false
	drone_gap = 185.0
	drone_y = FLOOR_Y - 86.0
	drone_tilt = 0.0
	world_speed = _base_speed()
	spawn_timer = 0.9
	coin_spawn_timer = 1.0
	obstacles.clear()
	coins.clear()
	particles.clear()
	popups.clear()
	hit_flash = 0.0
	shake_timer = 0.0
	_stop_sfx("game_over")
	_ensure_playtime_music()

func _base_speed() -> float:
	match difficulty:
		"Easy": return 280.0
		"Hard": return 390.0
		_: return 330.0

func _request_slide() -> void:
	if on_ground:
		_start_slide()
	else:
		# Fast-fall and buffer slide so mid-air transitions into slide feel snappy.
		player_vy = maxf(player_vy, FAST_FALL_VELOCITY)
		slide_buffer_timer = SLIDE_BUFFER_TIME
		player_scale = Vector2(0.84, 1.18)

func _start_slide() -> void:
	var was_sliding := slide_timer > 0.0
	slide_timer = SLIDE_DURATION
	vault_timer = 0.0
	slide_buffer_timer = 0.0
	player_scale = Vector2(1.22, 0.78)
	_spawn_dust(Vector2(PLAYER_X - 10.0, FLOOR_Y - 4.0), 6, Color("c7d2f4"), -1.0)
	if not was_sliding:
		_play_sfx("slide")

func _is_near_crate(o: Dictionary) -> bool:
	return o.type == "crate" and o.x > PLAYER_X - 30.0 and o.x < PLAYER_X + 125.0

func _jump_or_vault() -> void:
	var near_crate := false
	for obstacle in obstacles:
		if _is_near_crate(obstacle):
			near_crate = true
			break

	slide_timer = 0.0
	slide_buffer_timer = 0.0
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	on_ground = false

	if near_crate:
		vault_timer = VAULT_DURATION
		player_vy = -495.0
		player_scale = Vector2(1.16, 0.88)
		player_tilt = 0.18
		_spawn_dust(Vector2(PLAYER_X + 8.0, FLOOR_Y - 12.0), 8, Color("7ee8fa"), -0.8)
		_spawn_popup("VAULT!", Vector2(PLAYER_X, player_y - 96.0), Color("7ee8fa"))
	else:
		vault_timer = 0.0
		player_vy = JUMP_VELOCITY
		player_scale = Vector2(0.82, 1.22)
		player_tilt = -0.08
		_spawn_dust(Vector2(PLAYER_X, FLOOR_Y - 2.0), 7, Color("d8e5ff"), -0.5)
	_play_sfx("jump")

func _update_game(delta: float) -> void:
	var speed_factor := 1.0 + minf(float(distance_score) / 5000.0, 0.45)
	world_speed = _base_speed() * speed_factor
	distance_score += int(world_speed * delta * 0.08)

	if slide_timer > 0.0:
		slide_timer = maxf(0.0, slide_timer - delta)
		if int(anim_time * 24.0) % 2 == 0 and on_ground:
			_spawn_dust(Vector2(PLAYER_X - 18.0, FLOOR_Y - 3.0), 1, Color("ffd45c", 0.7), -1.2)
	if vault_timer > 0.0:
		vault_timer = maxf(0.0, vault_timer - delta)
	if jump_buffer_timer > 0.0:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)
	if slide_buffer_timer > 0.0:
		slide_buffer_timer = maxf(0.0, slide_buffer_timer - delta)

	# Smoothly recover squash-and-stretch and tilt.
	player_scale = player_scale.lerp(Vector2.ONE, minf(1.0, delta * 14.0))
	var target_tilt := 0.0
	if slide_timer > 0.0:
		target_tilt = -0.10
	elif not on_ground:
		target_tilt = clampf(player_vy / 2600.0, -0.14, 0.16)
	player_tilt = lerpf(player_tilt, target_tilt, minf(1.0, delta * 14.0))

	if on_ground:
		coyote_timer = COYOTE_TIME
		if slide_timer <= 0.0:
			footstep_timer -= delta
			if footstep_timer <= 0.0:
				footstep_timer = 0.18
				_spawn_dust(Vector2(PLAYER_X - 14.0, FLOOR_Y - 2.0), 2, Color("9aa6d1", 0.55), -0.9)
		if not _has_roof_at(PLAYER_X):
			on_ground = false
	else:
		if coyote_timer > 0.0:
			coyote_timer = maxf(0.0, coyote_timer - delta)
		var prev_y := player_y
		var grav := GRAVITY * (FALL_GRAVITY_MULT if player_vy > 0.0 else 1.0)
		player_vy += grav * delta
		player_y += player_vy * delta
		if player_vy > 0.0 and prev_y <= FLOOR_Y + 2.0 and _has_roof_at(PLAYER_X):
			if player_y >= FLOOR_Y:
				player_y = FLOOR_Y
				var impact := player_vy
				player_vy = 0.0
				on_ground = true
				vault_timer = 0.0
				if impact > 260.0:
					player_scale = Vector2(1.24, 0.76)
					_spawn_dust(Vector2(PLAYER_X, FLOOR_Y - 2.0), 6, Color("c7d2f4"), 0.0)
				if slide_buffer_timer > 0.0:
					_start_slide()
		elif player_y > FLOOR_Y + 18.0:
			fell_in_gap = true
			_end_game(false, "FELL!", "Kamu jatuh ke celah atap")
			return

	if jump_buffer_timer > 0.0 and (on_ground or coyote_timer > 0.0):
		_jump_or_vault()

	spawn_timer -= delta
	if spawn_timer <= 0.0:
		_spawn_obstacle()
		var diff_scale := 1.0 if difficulty == "Easy" else (0.78 if difficulty == "Hard" else 0.9)
		spawn_timer = rng.randf_range(0.95, 1.50) * diff_scale
	coin_spawn_timer -= delta
	if coin_spawn_timer <= 0.0:
		_spawn_coins()
		coin_spawn_timer = rng.randf_range(1.15, 1.9)

	for i in range(obstacles.size() - 1, -1, -1):
		obstacles[i].x -= world_speed * delta
		var o: Dictionary = obstacles[i]
		if o.x < -180.0:
			obstacles.remove_at(i)
			continue
		if o.type != "gap":
			var overlaps := _player_rect().intersects(_obstacle_rect(o))
			if o.type == "barrier" and slide_timer > 0.0:
				overlaps = false
			if o.type == "crate" and vault_timer > 0.0:
				overlaps = false
			if overlaps:
				_end_game(true, "CRASHED!", "Kamu menabrak rintangan")
				return

	for i in range(coins.size() - 1, -1, -1):
		coins[i].x -= world_speed * delta
		if coins[i].x < -40.0:
			coins.remove_at(i)
			continue
		var coin_rect := Rect2(coins[i].x - 15.0, coins[i].y - 15.0, 30.0, 30.0)
		if _player_rect().intersects(coin_rect):
			coin_score += 1
			_spawn_dust(Vector2(coins[i].x, coins[i].y), 6, Color("ffd45c"), 0.0)
			_spawn_popup("+10", Vector2(coins[i].x, coins[i].y - 12.0), Color("ffd45c"))
			coins.remove_at(i)

	var current_score := distance_score + coin_score * 10
	if not new_best_shown and best_score > 0 and current_score > best_score:
		new_best_shown = true
		_spawn_popup("NEW BEST!", Vector2(PLAYER_X, player_y - 126.0), Color("ffd45c"))

	# Drone pressure rises gradually; collecting coins slightly rewards the player.
	drone_gap = maxf(92.0, drone_gap - delta * (2.8 if difficulty == "Hard" else 1.6))
	var milestone := int(coin_score / 5)
	if milestone > last_coin_milestone:
		last_coin_milestone = milestone
		drone_gap = minf(190.0, drone_gap + 22.0)
		_spawn_popup("DRONE PUSHED!", Vector2(PLAYER_X - 40.0, player_y - 110.0), Color("7ee8fa"))
	if drone_gap <= 94.0:
		_end_game()
		return

	var target_drone_y := player_y - (48.0 if slide_timer > 0.0 else 86.0)
	target_drone_y = clampf(target_drone_y, 70.0, H - 44.0)
	var prev_drone_y := drone_y
	drone_y = lerpf(drone_y, target_drone_y, minf(1.0, delta * 7.5))
	var drone_vy := (drone_y - prev_drone_y) / maxf(delta, 0.0001)
	var target_drone_tilt := clampf(drone_vy / 1600.0, -0.22, 0.22)
	drone_tilt = lerpf(drone_tilt, target_drone_tilt, minf(1.0, delta * 10.0))

func _spawn_obstacle() -> void:
	# Ensure enough horizontal breathing room from the previous obstacle.
	var min_gap := maxf(230.0, world_speed * 0.62)
	if not obstacles.is_empty():
		var last_o: Dictionary = obstacles[obstacles.size() - 1]
		if W + 60.0 - (last_o.x + last_o.w) < min_gap:
			return
	var choices := ["vent", "barrier", "crate", "gap"]
	var kind: String = choices[rng.randi_range(0, choices.size() - 1)]
	if difficulty == "Easy" and kind == "gap":
		kind = "vent"
	var width := 105.0 if kind == "gap" else (66.0 if kind == "barrier" else 54.0)
	obstacles.append({"type": kind, "x": W + 60.0, "w": width})

func _spawn_coins() -> void:
	var start_x := W + rng.randf_range(70.0, 160.0)
	var height := rng.randf_range(300.0, 365.0)
	for i in range(4):
		coins.append({"x": start_x + i * 34.0, "y": height - (18.0 if i == 1 or i == 2 else 0.0)})

func _has_roof_at(x: float) -> bool:
	for o in obstacles:
		if o.type == "gap" and x >= o.x and x <= o.x + o.w:
			return false
	return true

func _player_rect() -> Rect2:
	if slide_timer > 0.0:
		return Rect2(PLAYER_X - 24.0, player_y - 28.0, 54.0, 26.0)
	return Rect2(PLAYER_X - 20.0, player_y - 82.0, 42.0, 76.0)

func _obstacle_rect(o: Dictionary) -> Rect2:
	match o.type:
		"barrier": return Rect2(o.x + 8.0, FLOOR_Y - 68.0, 48.0, 64.0)
		"crate": return Rect2(o.x + 7.0, FLOOR_Y - 44.0, 42.0, 42.0)
		_: return Rect2(o.x + 6.0, FLOOR_Y - 39.0, 44.0, 37.0)

func _end_game(stunned := false, title := "CAUGHT!", subtitle := "Security Drone menangkapmu") -> void:
	if game_state == "game_over":
		return
	stunned_on_end = stunned
	stun_anim_timer = 0.55 if stunned else 0.0
	game_over_title = title
	game_over_subtitle = subtitle
	game_state = "game_over"
	if stunned:
		slide_timer = 0.0
		vault_timer = 0.0
		player_scale = Vector2(1.28, 0.72)
		player_tilt = -0.10
		player_vy = maxf(player_vy, 120.0)
		_spawn_dust(Vector2(PLAYER_X, player_y - 12.0), 10, Color("ffd45c"), -0.7)
	hit_flash = 0.22
	shake_timer = 0.22
	shake_strength = 7.0
	best_score = maxi(best_score, distance_score + coin_score * 10)
	_save_best_score()
	_stop_sfx("jump")
	_stop_sfx("slide")
	_play_sfx("game_over")

func _spawn_dust(pos: Vector2, count: int, color: Color, dir_x: float) -> void:
	for _i in range(count):
		particles.append({
			"x": pos.x + rng.randf_range(-6.0, 6.0),
			"y": pos.y + rng.randf_range(-4.0, 2.0),
			"vx": dir_x * rng.randf_range(35.0, 120.0) + rng.randf_range(-35.0, 35.0),
			"vy": rng.randf_range(-95.0, -20.0),
			"life": rng.randf_range(0.20, 0.38),
			"max_life": 0.38,
			"size": rng.randf_range(3.0, 6.0),
			"color": color,
		})

func _update_particles(delta: float) -> void:
	for i in range(particles.size() - 1, -1, -1):
		var p: Dictionary = particles[i]
		p.life -= delta
		if p.life <= 0.0:
			particles.remove_at(i)
			continue
		p.x += p.vx * delta
		p.y += p.vy * delta
		p.vy += 260.0 * delta

func _draw_particles() -> void:
	for p in particles:
		var alpha := clampf(p.life / p.max_life, 0.0, 1.0)
		var col := Color(p.color.r, p.color.g, p.color.b, p.color.a * alpha)
		draw_rect(Rect2(p.x - p.size * 0.5, p.y - p.size * 0.5, p.size, p.size), col)

func _spawn_popup(text_val: String, pos: Vector2, color: Color) -> void:
	popups.append({
		"text": text_val,
		"x": pos.x,
		"y": pos.y,
		"life": 0.55,
		"max_life": 0.55,
		"color": color,
	})

func _update_popups(delta: float) -> void:
	for i in range(popups.size() - 1, -1, -1):
		var pop: Dictionary = popups[i]
		pop.life -= delta
		if pop.life <= 0.0:
			popups.remove_at(i)
			continue
		pop.y -= 36.0 * delta

func _draw_popups() -> void:
	for pop in popups:
		var alpha := clampf(pop.life / pop.max_life, 0.0, 1.0)
		var col := Color(pop.color.r, pop.color.g, pop.color.b, alpha)
		_text(pop.text, Vector2(pop.x, pop.y), 13, col, true, true)

func _load_best_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://rooftop_escape.cfg") == OK:
		best_score = int(cfg.get_value("score", "best", 0))
		music_muted = bool(cfg.get_value("audio", "music_muted", false))

func _save_best_score() -> void:
	_save_config()

func _save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("score", "best", best_score)
	cfg.set_value("audio", "music_muted", music_muted)
	cfg.save("user://rooftop_escape.cfg")

func _draw() -> void:
	var shake_offset := Vector2.ZERO
	if shake_timer > 0.0:
		var mag := shake_strength * (shake_timer / 0.22)
		shake_offset = Vector2(rng.randf_range(-mag, mag), rng.randf_range(-mag, mag))
		draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	_draw_background()
	if game_state == "playing" or game_state == "paused" or game_state == "game_over":
		_draw_rooftops()
		_draw_coins()
		_draw_obstacles()
		_draw_particles()
		_draw_drone(shake_offset)
		_draw_player()
		_draw_popups()
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_hud()
		if game_state == "paused":
			_draw_overlay("PAUSED", "Tekan ESC untuk melanjutkan")
		elif game_state == "game_over":
			_draw_overlay(game_over_title, game_over_subtitle)
	else:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_draw_menu()
	if hit_flash > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 0.12, 0.18, hit_flash * 0.45))

func _draw_background() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("10152f"))
	draw_circle(Vector2(770, 95), 48, Color("45417b"))
	draw_circle(Vector2(785, 82), 43, Color("10152f"))
	for layer in range(3):
		var speed := 0.12 + layer * 0.12
		var base_y := 330.0 + layer * 22.0
		var block_w := 75.0 + layer * 12.0
		var offset := fmod(bg_scroll * speed, block_w)
		for i in range(-1, 16):
			var x := i * block_w - offset
			var h := 100.0 + float((i * 37 + layer * 19) % 105)
			var col: Color = [Color("20284f"), Color("24264c"), Color("29294f")][layer]
			draw_rect(Rect2(x, base_y - h, block_w - 7, h), col)
			for wy in range(int(base_y - h + 14), int(base_y - 10), 22):
				for wx in range(int(x + 10), int(x + block_w - 12), 20):
					draw_rect(Rect2(wx, wy, 6, 9), Color("f5a65c", 0.65) if (wx + wy) % 3 == 0 else Color("4b9cce", 0.55))

func _draw_rooftops() -> void:
	draw_rect(Rect2(0, FLOOR_Y, W, H - FLOOR_Y), Color("20263f"))
	draw_rect(Rect2(0, FLOOR_Y, W, 12), Color("69708f"))
	var roof_offset := fmod(bg_scroll, 120.0)
	for i in range(-1, 10):
		var x := i * 120.0 - roof_offset
		var blocked := false
		for o in obstacles:
			if o.type == "gap" and x + 120.0 > o.x and x < o.x + o.w:
				blocked = true
		if not blocked:
			draw_rect(Rect2(x, FLOOR_Y + 12, 114, 110), Color("282d49"))
			draw_rect(Rect2(x + 12, FLOOR_Y + 34, 18, 25), Color("e98a54"))
			draw_rect(Rect2(x + 52, FLOOR_Y + 34, 18, 25), Color("e98a54"))

func _draw_obstacles() -> void:
	for o in obstacles:
		if o.type == "gap":
			draw_rect(Rect2(o.x, FLOOR_Y - 1, o.w, 120), Color("080c1c"))
			draw_line(Vector2(o.x, FLOOR_Y), Vector2(o.x + o.w, FLOOR_Y), Color("ff526b"), 3.0)
		else:
			var path: String = SPRITES["vent" if o.type == "vent" else o.type]
			var tex: Texture2D = textures[path]
			var target := Rect2(o.x, FLOOR_Y - (72.0 if o.type == "barrier" else 62.0), 68.0, 68.0)
			draw_texture_rect(tex, target, false)
			if game_state == "playing" and _is_near_crate(o):
				draw_rect(Rect2(o.x - 2.0, FLOOR_Y - 64.0, 72.0, 64.0), Color("7ee8fa", 0.85), false, 2.0)
				_text("VAULT! [SPACE]", Vector2(o.x + 34.0, FLOOR_Y - 72.0), 11, Color("7ee8fa"), true, true)

func _draw_coins() -> void:
	var tex: Texture2D = textures[SPRITES.coin]
	for c in coins:
		var bob := sin(anim_time * 5.0 + float(c.x) * 0.04) * 3.5
		draw_texture_rect(tex, Rect2(c.x - 15.0, c.y - 15.0 + bob, 30.0, 30.0), false)

func _draw_drone(shake_offset := Vector2.ZERO) -> void:
	var tex: Texture2D = textures[SPRITES.drone]
	var x := PLAYER_X - drone_gap
	var hover := sin(anim_time * 6.0) * 2.5 if game_state == "playing" else 0.0
	var draw_y := drone_y + hover
	var target_y := player_y - (32.0 if (slide_timer > 0.0 or (game_state == "game_over" and stunned_on_end)) else 68.0)
	draw_line(Vector2(x + 12.0, draw_y + 10.0), Vector2(PLAYER_X - 16.0, target_y), Color(1.0, 0.18, 0.28, 0.16), 2.0)
	if drone_gap < 125.0:
		draw_circle(Vector2(x, draw_y), 40.0, Color(1, 0.08, 0.18, 0.08))
	draw_set_transform(shake_offset + Vector2(x, draw_y), drone_tilt, Vector2.ONE)
	draw_texture_rect(tex, Rect2(-34.0, -26.0, 68.0, 52.0), false)
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)

func _draw_player() -> void:
	if game_state == "game_over" and stunned_on_end:
		var stun_tex: Texture2D = textures[SPRITES.stun]
		var stun_jitter := sin(anim_time * 38.0) * 3.0 * (stun_anim_timer / 0.55) if stun_anim_timer > 0.0 else 0.0
		draw_set_transform(Vector2(PLAYER_X + stun_jitter, player_y), player_tilt, player_scale)
		draw_texture_rect(stun_tex, Rect2(-55.0, -56.0, 110.0, 62.0), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	var tex: Texture2D
	if slide_timer > 0.0:
		tex = textures[SPRITES.slide]
	elif vault_timer > 0.0:
		var is_first_vault_phase := player_vy < 0.0 and vault_timer > VAULT_DURATION * 0.45
		draw_set_transform(Vector2(PLAYER_X, player_y), player_tilt, player_scale)
		if is_first_vault_phase:
			draw_texture_rect(textures[SPRITES.vault_1], Rect2(-40.0, -85.0, 82.0, 86.0), false)
		else:
			draw_texture_rect_region(
				textures[SPRITES.vault_2],
				Rect2(-39.0, -83.0, 80.0, 71.0),
				Rect2(357.0, 0.0, 754.0, 671.0)
			)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return
	elif not on_ground:
		tex = textures[SPRITES.jump]
	else:
		tex = run_textures[int(anim_time * 10.0) % run_textures.size()]
	var h := 86.0 if slide_timer <= 0.0 else 58.0
	var y_off := -85.0 if slide_timer <= 0.0 else -55.0
	draw_set_transform(Vector2(PLAYER_X, player_y), player_tilt, player_scale)
	draw_texture_rect(tex, Rect2(-40.0, y_off, 82.0, h), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

func _draw_hud() -> void:
	draw_rect(Rect2(18, 16, 310, 54), Color(0.04, 0.06, 0.15, 0.85), true, 8)
	_text("SCORE  %06d" % (distance_score + coin_score * 10), Vector2(34, 39), 19, Color("ffffff"), true)
	_text("COINS  %02d" % coin_score, Vector2(34, 59), 13, Color("ffd45c"), true)
	_text("DRONE", Vector2(730, 27), 12, Color("ff657a"), true)
	draw_rect(Rect2(730, 37, 190, 12), Color("353953"), true)
	var drone_danger := clampf((190.0 - drone_gap) / 100.0, 0.0, 1.0)
	draw_rect(Rect2(730, 37, drone_danger * 190.0, 12), Color("ff4d69"), true)
	var music_label := "MUSIC: OFF (M)" if music_muted else "MUSIC: ON (M)"
	_text(difficulty.to_upper() + "   |   " + music_label, Vector2(730, 73), 12, Color("d4dcff"), true)
	_text("SPACE: JUMP / VAULT     S / DOWN: SLIDE / FAST-FALL     ESC: PAUSE", Vector2(215, 520), 12, Color("c6cce8"), false)

func _draw_menu() -> void:
	_text("ROOFTOP", Vector2(480, 130), 54, Color("d8e5ff"), true, true)
	_text("ESCAPE", Vector2(480, 184), 54, Color("ff5578"), true, true)
	_text("A PIXEL PARKOUR RUNNER", Vector2(480, 220), 16, Color("b9c7ef"), false, true)
	_panel(Rect2(280, 252, 400, 222))
	_text("SELECT DIFFICULTY", Vector2(480, 284), 18, Color("ffffff"), true, true)
	var modes := ["Easy", "Medium", "Hard"]
	for i in range(modes.size()):
		var r := Rect2(350, 300 + i * 43, 260, 35)
		draw_rect(r, Color("26345e") if difficulty != modes[i] else Color("7a3767"), true, 7)
		if difficulty == modes[i]:
			draw_rect(r, Color("ff6684"), false, 2.0, true)
		_text(modes[i].to_upper(), Vector2(480, 324 + i * 43), 16, Color("ffffff"), true, true)
	_text("PRESS ENTER OR CLICK TO START", Vector2(480, 455), 15, Color("ffd45c"), true, true)
	_text("BEST SCORE  %06d" % best_score, Vector2(480, 500), 13, Color("c7d2f4"), false, true)
	_text("Change difficulty: 1 EASY   2 MEDIUM   3 HARD", Vector2(480, 520), 11, Color("8f9bc5"), false, true)

func _draw_overlay(title: String, subtitle: String) -> void:
	var dim_alpha := 0.52 if (game_state == "game_over" and stunned_on_end) else 0.78
	var panel_y := 125.0 if game_state == "game_over" else 155.0
	var y_shift := panel_y - 155.0
	draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.03, 0.09, dim_alpha))
	_panel(Rect2(250, panel_y, 460, 224))
	_text(title, Vector2(480, 220 + y_shift), 42, Color("ff5578"), true, true)
	_text(subtitle, Vector2(480, 255 + y_shift), 16, Color("ffffff"), false, true)
	if game_state == "game_over":
		_text("SCORE  %d     COINS  %d" % [distance_score + coin_score * 10, coin_score], Vector2(480, 298 + y_shift), 18, Color("ffd45c"), true, true)
		_text("BEST  %d" % best_score, Vector2(480, 326 + y_shift), 15, Color("cbd5f5"), false, true)
		_text("ENTER / CLICK: RESTART     ESC: MENU", Vector2(480, 360 + y_shift), 13, Color("ffffff"), true, true)
	else:
		_text("ESC: RESUME     Q: MENU", Vector2(480, 335 + y_shift), 15, Color("ffd45c"), true, true)

func _panel(rect: Rect2) -> void:
	draw_rect(rect, Color(0.045, 0.06, 0.15, 0.94), true, 16)
	draw_rect(rect, Color("777ac0"), false, 2.0, true)

func _text(value: String, pos: Vector2, size: int, color: Color, bold := false, centered := false) -> void:
	var font := ThemeDB.fallback_font
	var x := pos.x
	if centered:
		x -= font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2.0
	draw_string(font, Vector2(x, pos.y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

# Menu shortcuts and mouse selection.
func _input(event: InputEvent) -> void:
	if game_state == "menu":
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_1:
				difficulty = "Easy"
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_2:
				difficulty = "Medium"
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_3:
				difficulty = "Hard"
				get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var mouse: Vector2 = event.position
			# Each difficulty row is independently clickable. Do not start the game
			# when the player is only selecting a difficulty.
			if Rect2(350, 300, 260, 35).has_point(mouse):
				difficulty = "Easy"
				get_viewport().set_input_as_handled()
			elif Rect2(350, 343, 260, 35).has_point(mouse):
				difficulty = "Medium"
				get_viewport().set_input_as_handled()
			elif Rect2(350, 386, 260, 35).has_point(mouse):
				difficulty = "Hard"
				get_viewport().set_input_as_handled()
			elif Rect2(280, 430, 400, 48).has_point(mouse):
				_start_game()
				get_viewport().set_input_as_handled()
	elif game_state == "game_over":
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_stop_sfx("game_over")
			game_state = "menu"
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_start_game()
			get_viewport().set_input_as_handled()
