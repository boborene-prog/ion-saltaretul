extends Node2D
## Ion Saltaretul - a retro arcade platformer.
## 8 wrap-around floors with scrolling holes. Jump up through a hole that
## passes overhead, avoid the holes under your feet. Every jump opens a new
## hole on a random floor. Reach the top floor to clear the level (20 levels).
## All sound effects are synthesized in code (see make_sweep).

const W := 768
const H := 576
const FLOORS := 8
const FLOOR_GAP := 62
const BASE_Y := 530
const HOLE_W := 84.0
const WALK_SPEED := 150.0
const JUMP_TIME := 0.55
const FALL_TIME := 0.35
const MAX_LEVEL := 20
const START_LIVES := 8

enum State { TITLE, PLAY, LEVEL_CLEAR, GAME_OVER, WIN }
enum JState { WALK, JUMP, FALL, STUN }

const FLOOR_COLORS := [
	Color("ff7a90"), Color("ffb86b"), Color("f9e26b"), Color("7be0a0"),
	Color("6bd0ff"), Color("9b8cff"), Color("e58cff"), Color("ff7a90"),
]

var state: State = State.TITLE
var level := 1
var score := 0
var hi_score := 0
var lives := START_LIVES

var hole_speed: Array[float] = []
var holes: Array[Dictionary] = []   # {floor:int, x:float}
var enemies: Array[Dictionary] = [] # {floor:int, x:float, dir:int, speed:float, kind:int}

# Jack
var jx := W / 2.0
var jy := 0.0
var jfloor := 0
var jstate: JState = JState.WALK
var jt := 0.0
var jump_pass := false
var jump_x0 := 0.0
var jump_land_x := 0.0
var facing := 1
var invuln := 0.0
var walk_phase := 0.0
var moving := false
var fall_y0 := 0.0

# Autopilot ("simulare") button
const AI_BUTTON := Rect2(W - 140.0, 40.0, 128.0, 30.0)
var ai_on := false

# Belly: a spring that lags behind the body (gravity, jumps, walking)
var belly := Vector2.ZERO
var belly_v := Vector2.ZERO
var prev_vy := 0.0
var prev_jy := 0.0
var cur_vx := 0.0
var prev_vx := 0.0

var banner_t := 0.0
var state_t := 0.0
var jump_pressed := false
var start_pressed := false

const MIX_RATE := 22050
var snd_jump: AudioStreamPlayer
var snd_fall: AudioStreamPlayer
var snd_step: AudioStreamPlayer
var snd_hit: AudioStreamPlayer
var snd_clear: AudioStreamPlayer
var snd_over: AudioStreamPlayer
var step_t := 0.0


func _ready() -> void:
	randomize()
	hole_speed.resize(FLOORS)
	# Stepped pitches give the raspy "1-bit beeper" character.
	snd_jump = add_player(make_sweep(300.0, 900.0, 0.20, 0.30, true, 0.6, 6))
	snd_fall = add_player(make_sweep(640.0, 80.0, 0.40, 0.30, true, 0.6, 9))
	snd_step = add_player(make_sweep(140.0, 140.0, 0.04, 0.25, true, 2.0, 1))
	snd_hit = add_player(make_sweep(420.0, 60.0, 0.30, 0.30, false, 0.8, 5))
	snd_clear = add_player(make_melody([392.0, 523.0, 659.0, 784.0, 1046.0], 0.09, 0.28))
	snd_over = add_player(make_melody([440.0, 370.0, 311.0, 247.0, 196.0], 0.16, 0.28))


func add_player(stream: AudioStream) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	add_child(p)
	return p


## Builds a little tune: one short square-wave note per frequency.
func make_melody(freqs: Array, note_dur: float, vol: float) -> AudioStreamWAV:
	var per := int(MIX_RATE * note_dur)
	var data := PackedByteArray()
	data.resize(per * freqs.size() * 2)
	var phase := 0.0
	for k in freqs.size():
		for i in per:
			var t := float(i) / per
			phase += float(freqs[k]) / MIX_RATE
			var s := -1.0
			if fposmod(phase, 1.0) < 0.5:
				s = 1.0
			var env := minf(1.0, (1.0 - t) * 3.0)
			data.encode_s16((k * per + i) * 2, int(s * env * vol * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	return w


## Builds a short retro beep: a square wave whose pitch goes from f0 to f1.
## steps > 1 quantizes the pitch into that many discrete notes.
func make_sweep(f0: float, f1: float, dur: float, vol: float, square: bool, decay: float, steps: int = 0) -> AudioStreamWAV:
	var n := int(MIX_RATE * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase := 0.0
	for i in n:
		var t := float(i) / n
		var tq := t
		if steps > 1:
			tq = floorf(t * steps) / (steps - 1.0)
		phase += lerpf(f0, f1, minf(tq, 1.0)) / MIX_RATE
		var s := -1.0
		if fposmod(phase, 1.0) < 0.5:
			s = 1.0
		if not square:
			s = fposmod(phase, 1.0) * 2.0 - 1.0
		var env := pow(1.0 - t, decay)
		data.encode_s16(i * 2, int(s * env * vol * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = MIX_RATE
	w.stereo = false
	w.data = data
	return w


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				jump_pressed = true
				start_pressed = true
			KEY_UP, KEY_W:
				jump_pressed = true
			KEY_ENTER, KEY_KP_ENTER:
				start_pressed = true
			KEY_S:
				ai_on = not ai_on
			KEY_ESCAPE:
				get_tree().quit()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if AI_BUTTON.has_point(get_global_mouse_position()):
			ai_on = not ai_on


# ---------------------------------------------------------------- helpers

func floor_y(f: int) -> float:
	return BASE_Y - f * FLOOR_GAP


## True if some hole of floor `f` covers x (hole position projected `ahead` s).
func hole_covers(f: int, x: float, ahead: float, margin: float) -> bool:
	for h in holes:
		if h.floor != f:
			continue
		var hx: float = h.x + hole_speed[f] * ahead
		var d := fposmod(x - hx, W)
		if d >= margin and d <= HOLE_W - margin:
			return true
	return false


func find_hole(f: int, x: float, ahead: float, margin: float) -> Dictionary:
	for h in holes:
		if h.floor != f:
			continue
		var hx: float = h.x + hole_speed[f] * ahead
		var d := fposmod(x - hx, W)
		if d >= margin and d <= HOLE_W - margin:
			return h
	return {}


func holes_on_floor(f: int) -> int:
	var n := 0
	for h in holes:
		if h.floor == f:
			n += 1
	return n


func spawn_hole() -> void:
	var max_per_floor := 2 + level / 5
	for _try in 20:
		var f := randi_range(1, FLOORS - 1)
		if holes_on_floor(f) >= max_per_floor:
			continue
		var x := randf() * W
		if f == jfloor and absf(wrapf(x + HOLE_W / 2.0 - jx, -W / 2.0, W / 2.0)) < HOLE_W:
			continue
		holes.append({"floor": f, "x": x})
		return


# ----------------------------------------------------------------- flow

func new_game() -> void:
	level = 1
	score = 0
	lives = START_LIVES
	start_level()


func start_level() -> void:
	holes.clear()
	enemies.clear()
	for f in FLOORS:
		var sgn := 1.0 if f % 2 == 0 else -1.0
		hole_speed[f] = 0.0 if f == 0 else sgn * (38.0 + level * 3.5) * randf_range(0.7, 1.3)
	for f in range(1, FLOORS):
		holes.append({"floor": f, "x": randf() * W})
	if level >= 6:
		for _i in (level - 4) / 2:
			holes.append({"floor": randi_range(1, FLOORS - 1), "x": randf() * W})
	# enemies from level 2: snakes and aliens patrolling the floors
	var n := mini(level - 1, 8)
	for i in n:
		enemies.append({
			"floor": randi_range(1, FLOORS - 1),
			"x": randf() * W,
			"dir": 1 if randf() < 0.5 else -1,
			"speed": 50.0 + level * 4.0 + randf() * 30.0,
			"kind": i % 2,
		})
	jx = W / 2.0
	jfloor = 0
	jy = floor_y(0)
	prev_jy = jy
	prev_vy = 0.0
	cur_vx = 0.0
	prev_vx = 0.0
	belly = Vector2.ZERO
	belly_v = Vector2.ZERO
	jstate = JState.WALK
	invuln = 1.0
	state = State.PLAY


func next_level() -> void:
	level += 1
	if level > MAX_LEVEL:
		hi_score = maxi(hi_score, score)
		state = State.WIN
		state_t = 0.0
		return
	start_level()


func lose_life() -> void:
	lives -= 1
	jstate = JState.STUN
	jt = 0.0
	snd_hit.play()
	if lives <= 0:
		hi_score = maxi(hi_score, score)
		state = State.GAME_OVER
		state_t = 0.0
		snd_over.play()


# --------------------------------------------------------------- update

func _process(delta: float) -> void:
	state_t += delta
	match state:
		State.TITLE:
			if start_pressed:
				new_game()
		State.PLAY:
			update_play(delta)
		State.LEVEL_CLEAR:
			banner_t -= delta
			if banner_t <= 0.0:
				next_level()
		State.GAME_OVER, State.WIN:
			if start_pressed and state_t > 1.0:
				state = State.TITLE
				state_t = 0.0
	start_pressed = false
	jump_pressed = false
	queue_redraw()


func update_play(delta: float) -> void:
	# scrolling holes
	for h in holes:
		h.x = fposmod(h.x + hole_speed[h.floor] * delta, W)
	# patrolling enemies
	for e in enemies:
		e.x = fposmod(e.x + e.dir * e.speed * delta, W)

	invuln = maxf(0.0, invuln - delta)
	moving = false
	cur_vx = 0.0

	match jstate:
		JState.WALK:
			var dir := 0
			if ai_on:
				dir = ai_think()
			else:
				if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
					dir -= 1
				if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
					dir += 1
			if dir != 0:
				facing = dir
				moving = true
				cur_vx = dir * WALK_SPEED
				jx = fposmod(jx + dir * WALK_SPEED * delta, W)
				walk_phase += delta * 14.0
				step_t -= delta
				if step_t <= 0.0:
					snd_step.play()
					step_t = 0.17
			else:
				step_t = 0.0
			jy = floor_y(jfloor)
			if jfloor > 0 and hole_covers(jfloor, jx, 0.0, 10.0):
				jstate = JState.FALL
				jt = 0.0
				fall_y0 = floor_y(jfloor)
				snd_fall.play()
			elif jump_pressed:
				begin_jump()
		JState.JUMP:
			jt += delta
			var p := clampf(jt / JUMP_TIME, 0.0, 1.0)
			var y0 := floor_y(jfloor)
			if jump_pass:
				var y1 := floor_y(jfloor + 1)
				jy = lerpf(y0, y1, smoothstep(0.0, 1.0, p)) - sin(p * PI) * 14.0
				if p > 0.5:
					var dx := wrapf(jump_land_x - jump_x0, -W / 2.0, W / 2.0)
					jx = fposmod(jump_x0 + dx * (p - 0.5) * 2.0, W)
			else:
				jy = y0 - sin(p * PI) * 34.0
				# no hole overhead: Ion bumps his head on the ceiling and gets dizzy
				if p >= 0.45:
					jstate = JState.STUN
					jt = 0.0
					snd_hit.play()
			if p >= 1.0:
				if jump_pass:
					jfloor += 1
					score += 10 * jfloor
				jy = floor_y(jfloor)
				jstate = JState.WALK
				if jfloor == FLOORS - 1:
					score += 100 * level
					state = State.LEVEL_CLEAR
					banner_t = 1.6
					snd_clear.play()
		JState.FALL:
			jt += delta
			var p := clampf(jt / FALL_TIME, 0.0, 1.0)
			jy = lerpf(fall_y0, floor_y(jfloor - 1), p * p)
			if p >= 1.0:
				jfloor -= 1
				jy = floor_y(jfloor)
				jstate = JState.STUN
				jt = 0.0
				if jfloor == 0:
					lose_life()   # a life is lost only when Ion falls all the way down
		JState.STUN:
			jt += delta
			jy = move_toward(jy, floor_y(jfloor), 500.0 * delta)   # drop back to the floor
			if jt >= 1.0 and state == State.PLAY:
				jstate = JState.WALK
				invuln = 1.2

	# enemy collisions
	if invuln <= 0.0 and jstate in [JState.WALK, JState.JUMP] and state == State.PLAY:
		for e in enemies:
			var ey := floor_y(e.floor)
			var dx := absf(wrapf(e.x - jx, -W / 2.0, W / 2.0))
			if dx < 20.0 and jy > ey - 24.0 and jy - 40.0 < ey:
				lose_life()
				break

	update_belly(delta)


## Belly physics: a damped spring pushed by the body's changes in velocity
## (jumps, landings, starting/stopping to walk) and pulled down by gravity.
func update_belly(delta: float) -> void:
	if delta <= 0.0:
		return
	var vy := (jy - prev_jy) / delta
	belly_v.y -= (vy - prev_vy) * 0.35
	belly_v.x -= (cur_vx - prev_vx) * 0.4
	prev_jy = jy
	prev_vy = vy
	prev_vx = cur_vx
	belly_v.y += (-180.0 * belly.y - 9.0 * belly_v.y + 250.0) * delta   # +250 = gravity droop
	belly_v.x += (-180.0 * belly.x - 9.0 * belly_v.x) * delta
	if moving and jstate == JState.WALK:
		belly_v.y += sin(walk_phase * 2.0) * 500.0 * delta               # bounce while walking
	belly += belly_v * delta
	belly = belly.clamp(Vector2(-7.0, -5.0), Vector2(7.0, 7.0))


func begin_jump() -> void:
	jstate = JState.JUMP
	jt = 0.0
	snd_jump.play()
	jump_x0 = jx
	jump_pass = false
	if jfloor < FLOORS - 1:
		var up := jfloor + 1
		var h := find_hole(up, jx, 0.25, 6.0)
		if not h.is_empty():
			jump_pass = true
			# land just outside the hole, on the side it is moving away from
			var hx_land: float = h.x + hole_speed[up] * JUMP_TIME
			if hole_speed[up] > 0.0:
				jump_land_x = fposmod(hx_land - 14.0, W)
			else:
				jump_land_x = fposmod(hx_land + HOLE_W + 14.0, W)
	spawn_hole()


## True if standing at x on this floor, `t` seconds from now, means falling in a hole.
func ai_unsafe_at(x: float, t: float) -> bool:
	if jfloor <= 0:
		return false
	for h in holes:
		if h.floor != jfloor:
			continue
		var hx: float = h.x + hole_speed[jfloor] * t
		if fposmod(x - hx + 14.0, W) <= HOLE_W + 28.0:
			return true
	return false


## True if an enemy of this floor will be next to x, `t` seconds from now.
func ai_enemy_near(x: float, t: float) -> bool:
	for e in enemies:
		if e.floor != jfloor:
			continue
		var ex: float = e.x + e.dir * e.speed * t
		if absf(wrapf(ex - x, -W / 2.0, W / 2.0)) < 30.0:
			return true
	return false


## Autopilot: returns the walking direction (-1, 0, 1) and presses jump when a
## safe hole is overhead. It looks 0.45 s ahead for each direction and picks the
## one that avoids holes and enemies while closing in on the best hole above.
func ai_think() -> int:
	var up := jfloor + 1
	var have_target := false
	var target_x := 0.0
	var target_rel := 0.0
	var target_cost := 1.0e9
	if up <= FLOORS - 1:
		for h in holes:
			if h.floor != up:
				continue
			var cx: float = h.x + hole_speed[up] * 0.3 + HOLE_W / 2.0
			var rel := wrapf(cx - jx, -W / 2.0, W / 2.0)
			var cost := absf(rel)
			# do not pick a hole whose landing spot has an enemy on it
			var hl: float = h.x + hole_speed[up] * JUMP_TIME
			var lx := hl + HOLE_W + 14.0
			if hole_speed[up] > 0.0:
				lx = hl - 14.0
			for e in enemies:
				if e.floor == up:
					var ex: float = e.x + e.dir * e.speed * JUMP_TIME
					if absf(wrapf(ex - lx, -W / 2.0, W / 2.0)) < 40.0:
						cost += 150.0
			if cost < target_cost:
				target_cost = cost
				target_rel = rel
				target_x = cx
				have_target = true
	# jump as soon as a clean hole is overhead
	if have_target and absf(target_rel) < 22.0 and target_cost < 150.0 and not ai_unsafe_at(jx, 0.1):
		jump_pressed = true
		return 0
	var best_dir := 0
	var best_c := 1.0e12
	for d in [0, 1, -1]:
		var c := 0.0
		for t in [0.1, 0.2, 0.3, 0.4, 0.5]:
			var x: float = jx + d * WALK_SPEED * t
			if ai_unsafe_at(x, t):
				c += 1000.0
			if ai_enemy_near(x, t):
				c += 500.0
		if have_target:
			var xa: float = jx + d * WALK_SPEED * 0.3
			c += absf(wrapf(target_x - xa, -W / 2.0, W / 2.0))
		if c < best_c:
			best_c = c
			best_dir = d
	return best_dir

# ---------------------------------------------------------------- draw

func _draw() -> void:
	var font := ThemeDB.fallback_font
	if state == State.TITLE:
		draw_title(font)
		return
	draw_world()
	draw_hud(font)
	match state:
		State.LEVEL_CLEAR:
			draw_banner(font, "LEVEL %d COMPLETE!" % level, Color("d7d700"))
		State.GAME_OVER:
			draw_banner(font, "GAME OVER", Color("d70000"))
		State.WIN:
			draw_banner(font, "YOU REACHED THE TOP OF ALL 20 SCREENS!", Color("00d700"))


func draw_world() -> void:
	# background tint changes with every level
	draw_rect(Rect2(0, 0, W, H), Color.from_hsv(fmod(level * 0.07, 1.0), 0.55, 0.16))
	# floors
	for f in FLOORS:
		var fy := floor_y(f)
		draw_rect(Rect2(0, fy, W, 6), FLOOR_COLORS[f])
		for h in holes:
			if h.floor != f:
				continue
			for off in [-W, 0]:
				var hx: float = h.x + off
				if hx + HOLE_W > 0 and hx < W:
					draw_rect(Rect2(hx, fy - 1, HOLE_W, 8), Color.BLACK)
	# enemies
	for e in enemies:
		draw_enemy(e)
	# Jack (drawn twice near the wrap edge)
	for off in [-W, 0, W]:
		var x: float = jx + off
		if x > -24 and x < W + 24:
			draw_jack(x, jy)


func draw_jack(x: float, y: float) -> void:
	if jstate == JState.STUN:
		# dizzy: Ion lies on the floor, horizontal and shaking
		var t := Time.get_ticks_msec()
		var shake := Vector2(sin(t / 37.0) * 2.0, cos(t / 29.0) * 1.5)
		var tilt := facing * (PI / 2.0) + sin(t / 60.0) * 0.12
		draw_set_transform(Vector2(x, y - 10.0) + shake, tilt, Vector2.ONE)
		draw_jack_pose(0.0, 20.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# dizzy stars circle above him
		var a := t / 130.0
		for i in 3:
			var ang := a + i * TAU / 3.0
			draw_circle(Vector2(x + cos(ang) * 16.0, y - 26.0 + sin(ang) * 4.0), 2.5, Color("ffe066"))
	else:
		draw_jack_pose(x, y)


func draw_jack_pose(x: float, y: float) -> void:
	# Ion: a little man with a cap, a moustache, a red shirt and blue trousers.
	if invuln > 0.0 and jstate == JState.WALK and int(Time.get_ticks_msec() / 80) % 2 == 0:
		return
	var skin := Color("f2c29b")
	var shirt := Color("d9453b")
	var trousers := Color("3b5fb0")
	var shoes := Color("4a2f1e")
	var cap := Color("6b4a2b")
	var air := jstate == JState.JUMP
	var agitated := jstate == JState.STUN
	var kick := Time.get_ticks_msec() / 45.0
	var swing := 0.0
	if moving and not air:
		swing = sin(walk_phase) * 6.0
	if agitated:
		swing = sin(kick) * 11.0   # legs kick back and forth
	# legs and shoes
	if air:
		draw_line(Vector2(x - 3, y - 14), Vector2(x - 8, y - 5), trousers, 5.0)
		draw_line(Vector2(x + 3, y - 14), Vector2(x + 8, y - 9), trousers, 5.0)
		draw_circle(Vector2(x - 8, y - 4), 3.2, shoes)
		draw_circle(Vector2(x + 8, y - 8), 3.2, shoes)
	else:
		draw_line(Vector2(x - 3, y - 14), Vector2(x - 3 - swing, y - 3), trousers, 5.0)
		draw_line(Vector2(x + 3, y - 14), Vector2(x + 3 + swing, y - 3), trousers, 5.0)
		draw_circle(Vector2(x - 3 - swing + facing * 1.5, y - 2), 3.2, shoes)
		draw_circle(Vector2(x + 3 + swing + facing * 1.5, y - 2), 3.2, shoes)
	# torso
	draw_rect(Rect2(x - 7, y - 29, 14, 16), shirt)
	# belly: swings with gravity and with jumps
	var bc := Vector2(x + facing * 4.0 + belly.x, y - 19.0 + belly.y)
	draw_circle(bc, 9.0 + belly.y * 0.25, shirt.lightened(0.08))
	draw_circle(bc + Vector2(facing * 3.0, -2.5), 2.6, shirt.lightened(0.28))
	draw_circle(bc + Vector2(facing * 1.0, 1.5), 1.2, shirt.darkened(0.35))
	# arms
	if air:
		draw_line(Vector2(x - 7, y - 27), Vector2(x - 12, y - 38), skin, 3.5)
		draw_line(Vector2(x + 7, y - 27), Vector2(x + 12, y - 38), skin, 3.5)
	elif agitated:
		var flail := sin(kick + 1.6) * 9.0   # arms flail
		draw_line(Vector2(x - 7, y - 27), Vector2(x - 13, y - 33 + flail), skin, 3.5)
		draw_line(Vector2(x + 7, y - 27), Vector2(x + 13, y - 33 - flail), skin, 3.5)
	else:
		draw_line(Vector2(x - 7, y - 27), Vector2(x - 8 + swing, y - 16), skin, 3.5)
		draw_line(Vector2(x + 7, y - 27), Vector2(x + 8 - swing, y - 16), skin, 3.5)
	# head
	draw_circle(Vector2(x, y - 35), 7.5, skin)
	# cap with a brim in the direction he is facing
	draw_rect(Rect2(x - 7.5, y - 45, 15, 6), cap)
	draw_rect(Rect2(x - 1 + facing * 4.0 - 4.0, y - 40, 8, 2.5), cap)
	# eye and moustache
	draw_circle(Vector2(x + facing * 3.5, y - 36), 1.4, Color("1b1b2f"))
	draw_line(Vector2(x + facing * 1.0, y - 31.5), Vector2(x + facing * 7.0, y - 31.5), Color("3a2412"), 2.0)

func draw_enemy(e: Dictionary) -> void:
	var fy := floor_y(e.floor)
	var t := Time.get_ticks_msec() / 120.0
	for off in [-W, 0, W]:
		var x: float = e.x + off
		if x < -24 or x > W + 24:
			continue
		if e.kind == 0:
			# snake: wavy green body with a head in front
			var prev := Vector2(x - e.dir * 14.0, fy - 4)
			for i in range(1, 8):
				var px: float = x - e.dir * 14.0 + e.dir * i * 4.0
				var py: float = fy - 5 - sin(t + i * 0.9) * 4.0
				draw_line(prev, Vector2(px, py), Color("00d700"), 4.0)
				prev = Vector2(px, py)
			draw_circle(prev + Vector2(e.dir * 2, -2), 4.5, Color("00d700"))
			draw_circle(prev + Vector2(e.dir * 3, -3), 1.2, Color.BLACK)
		else:
			# alien: red dome with eyes and legs
			draw_circle(Vector2(x, fy - 14), 10.0, Color("d70000"))
			draw_rect(Rect2(x - 10, fy - 14, 20, 6), Color("d70000"))
			draw_circle(Vector2(x - 4, fy - 16), 2.0, Color.WHITE)
			draw_circle(Vector2(x + 4, fy - 16), 2.0, Color.WHITE)
			var s := sin(t) * 3.0
			draw_line(Vector2(x - 6, fy - 8), Vector2(x - 6 - s, fy), Color("d70000"), 2.0)
			draw_line(Vector2(x + 6, fy - 8), Vector2(x + 6 + s, fy), Color("d70000"), 2.0)


func draw_hud(font: Font) -> void:
	var txt := "LEVEL %02d   SCORE %05d   HI %05d   LIVES %d" % [level, score, hi_score, lives]
	draw_string(font, Vector2(0, 28), txt, HORIZONTAL_ALIGNMENT_CENTER, W, 22, Color.WHITE)
	# autopilot button (click it or press S)
	var bcol := Color("3a3a5a")
	var label := "SIMULARE [S]"
	if ai_on:
		bcol = Color("2f9e5b")
		label = "SIMULARE: ON"
	draw_rect(AI_BUTTON, bcol)
	draw_rect(AI_BUTTON, Color.WHITE, false, 2.0)
	draw_string(font, Vector2(AI_BUTTON.position.x, AI_BUTTON.position.y + 20.0), label, HORIZONTAL_ALIGNMENT_CENTER, AI_BUTTON.size.x, 14, Color.WHITE)


func draw_banner(font: Font, text: String, col: Color) -> void:
	draw_rect(Rect2(0, H / 2.0 - 48, W, 80), Color(0, 0, 0, 0.75))
	draw_string(font, Vector2(0, H / 2.0 + 4), text, HORIZONTAL_ALIGNMENT_CENTER, W, 36, col)
	if state == State.GAME_OVER or state == State.WIN:
		draw_string(font, Vector2(0, H / 2.0 + 28), "press SPACE", HORIZONTAL_ALIGNMENT_CENTER, W, 18, Color.WHITE)


func draw_title(font: Font) -> void:
	var cols := [Color("d70000"), Color("d7d700"), Color("00d700"), Color("00d7d7"), Color("d700d7")]
	var title := "ION SALTARETUL"
	var size := 64
	var total := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := (W - total) / 2.0
	for i in title.length():
		var c := title.substr(i, 1)
		draw_string(font, Vector2(x, 190), c, HORIZONTAL_ALIGNMENT_LEFT, -1, size, cols[i % cols.size()])
		x += font.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, Vector2(0, 240), "un joc arcade retro facut cu Godot", HORIZONTAL_ALIGNMENT_CENTER, W, 18, Color("00d7d7"))
	var lines := [
		"LEFT / RIGHT  or  A / D   -  walk",
		"SPACE / UP  or  W   -  jump",
		"",
		"Jump up through a hole as it passes overhead.",
		"Do not step on a hole - you fall a floor. Hit the ground and lose a life.",
		"Every jump opens a new hole. No hole above? You bump your head.",
		"Beware of snakes and aliens. Reach the top of 20 screens!",
	]
	var y := 310.0
	for l in lines:
		draw_string(font, Vector2(0, y), l, HORIZONTAL_ALIGNMENT_CENTER, W, 20, Color.WHITE)
		y += 28.0
	if int(Time.get_ticks_msec() / 500) % 2 == 0:
		draw_string(font, Vector2(0, 540), "PRESS SPACE TO START", HORIZONTAL_ALIGNMENT_CENTER, W, 26, Color("d7d700"))
