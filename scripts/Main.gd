extends Control
## 极速赛车主场景: 上半部赛道动画(分层背景 + 10 车 + 倒计时/红绿灯), 下半部 10×10 下注网格。
## 通过 autoload Net 连接后端 dezhouRacing, 收开奖结果(名次→车号)播放冲线动画。

const IMG := "res://assets/html_racing/images/"
const SND := "res://assets/html_racing/sound/"
const CHIPS := [1, 50, 100, 200, 3000]
const TRACK_COUNT := 10
const RANK_COUNT := 10

const VIEW_W := 1280.0
const BET_H := 150.0          # 底部下注区高度(仅名次+筹码+车号按钮)
const RACE_TOP := 0.0
const RACE_H := 570.0         # 720 - BET_H
const TOP_ZONE := 200.0       # 顶部区域(标题/远景/信号灯/玩家信息), 车道从此下方开始
const LANE_TOP := 212.0
const LANE_H := 33.0
const FINISH_X := 100.0       # 终点线在左侧(赛车右→左跑)
const START_X := 1150.0       # 起跑线在右侧
const CAR_W := 60.0
const MID_LEFT := 140.0       # 比赛中巡游带左界(终点线隐藏, 可跑满全程)
const MID_RIGHT := 1090.0     # 比赛中巡游带右界

var cars: Array = []          # 10 TextureRect, 下标 0 = 1 号车
var car_target: Array = []    # 冲线目标 x
var road_a: TextureRect
var road_b: TextureRect
var light: TextureRect
var countdown_label: Label
var phase_label: Label
var winner_label: Label

var my_bet: Array = []        # 100 float, 下标 = area = (car-1)*10 + (rank-1)
var selected_chip := 50
var selected_rank := 1        # 当前下注名次(1..10)
var balance_label: Label
var status_label: Label
var chip_buttons: Array = []
var rank_option: OptionButton
var car_buttons: Array = []   # 10 个车号按钮(1..10号车)
var car_bet_labels: Array = []# 每个车号当前名次下的我方下注额显示

# 头像/昵称
var avatar_rect: TextureRect
var nick_label: Label
var avatar_http: HTTPRequest
var coin_layer: Control       # 金币飞入动画层
var chip_anchor: Control      # 金币起飞点(筹码区)

# 结果页(前三名) + 音效
var result_panel: Control
var sfx_count: AudioStreamPlayer
var sfx_start: AudioStreamPlayer
var sfx_over: AudioStreamPlayer
var _count_played := false

var phase := "idle"           # idle / betting / result
var time_left := 0
var tick_acc := 0.0
var racing := false
var road_scroll := 0.0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.randomize()
	my_bet.resize(100)
	for i in range(100):
		my_bet[i] = 0.0
	_build_race_area()
	_build_bet_area()
	# 金币飞入动画层(最上层)
	coin_layer = Control.new()
	coin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coin_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(coin_layer)
	# 头像下载
	avatar_http = HTTPRequest.new()
	add_child(avatar_http)
	avatar_http.request_completed.connect(_on_avatar_downloaded)
	_build_result_page()
	_build_audio()
	_connect_net()
	# Godot 调试: 默认账号自动连接
	set_phase_text("自动连接中...")
	Net.connect_to_server(Net.user_id)

# ============================ 顶部连接栏 ============================
# ============================ 赛道动画区 ============================
var finisher_line: TextureRect  # 终点线, 仅开奖冲线时显示
var flames: Array = []        # 每辆车的加速尾焰(在车尾=右侧)
var car_anim_target: Array = []  # 比赛中每辆车的随机巡游目标 x
var car_speed: Array = []     # 每辆车当前速度(px/s, 独立, 体现快慢/超越)
var car_next_retarget: Array = []  # 每辆车下次换目标/换速的倒计时(独立)
var car_prev_x: Array = []    # 上帧 x, 用于算速度决定是否冒尾焰(超越时)

func _build_race_area() -> void:
	var area := ColorRect.new()
	area.color = Color(0.07, 0.09, 0.14)
	area.position = Vector2(0, RACE_TOP)
	area.size = Vector2(VIEW_W, RACE_H)
	area.clip_contents = true
	add_child(area)

	# 顶部标题栏
	var header := _make_texrect(IMG + "top_header.jpg")
	if header:
		header.position = Vector2(0, 0)
		header.size = Vector2(VIEW_W, 56)
		header.stretch_mode = TextureRect.STRETCH_SCALE
		area.add_child(header)

	# 远景(顶部区域内)
	var scenery := _make_texrect(IMG + "scenery.jpg")
	if scenery:
		scenery.position = Vector2(0, 56)
		scenery.size = Vector2(VIEW_W, TOP_ZONE - 56)
		scenery.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		area.add_child(scenery)

	# 信号灯: 左上角
	light = _make_texrect(IMG + "lightred.png")
	if light:
		light.position = Vector2(16, 8)
		light.size = Vector2(46, 70)
		light.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		light.visible = false
		area.add_child(light)

	# 玩家信息: 顶部右侧(圆形头像 + 昵称 + 金币)
	_build_player_info(area)

	# 阶段提示(顶部居中)
	phase_label = Label.new()
	phase_label.add_theme_font_size_override("font_size", 18)
	phase_label.add_theme_color_override("font_color", Color.WHITE)
	phase_label.position = Vector2(VIEW_W / 2 - 130, 12)
	area.add_child(phase_label)

	# 赛道(两张拼接做横向滚动), 顶部区域下方
	road_a = _make_texrect(IMG + "road.jpg")
	road_b = _make_texrect(IMG + "road.jpg")
	for r in [road_a, road_b]:
		if r:
			r.size = Vector2(VIEW_W, RACE_H - TOP_ZONE)
			r.position = Vector2(0, TOP_ZONE)
			r.stretch_mode = TextureRect.STRETCH_SCALE
			area.add_child(r)
	if road_b:
		road_b.position = Vector2(VIEW_W, TOP_ZONE)

	# 终点线(左侧): 仅开奖冲线时出现, 平时隐藏(否则跑道显短)
	finisher_line = _make_texrect(IMG + "finisher.png")
	if finisher_line:
		finisher_line.position = Vector2(FINISH_X - 44, TOP_ZONE + 2)
		finisher_line.size = Vector2(40, RACE_H - TOP_ZONE - 6)
		finisher_line.stretch_mode = TextureRect.STRETCH_SCALE
		finisher_line.visible = false
		area.add_child(finisher_line)

	# 10 辆车(车头朝左, 尾焰在车尾=右)
	for i in range(TRACK_COUNT):
		var lane_y := LANE_TOP + i * LANE_H

		var flame := _make_texrect(IMG + "flame.png")
		if flame == null:
			flame = TextureRect.new()
		flame.size = Vector2(30, 18)
		flame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		flame.visible = false
		area.add_child(flame)
		flames.append(flame)

		var car := _make_texrect(IMG + ("car%d.png" % (i + 1)))
		if car == null:
			car = TextureRect.new()
		car.custom_minimum_size = Vector2(CAR_W, 26)
		car.size = Vector2(CAR_W, 26)
		car.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		car.flip_h = false
		car.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		car.position = Vector2(START_X, lane_y)
		area.add_child(car)
		cars.append(car)
		car_target.append(START_X)
		car_anim_target.append(START_X)
		car_speed.append(rng.randf_range(160.0, 320.0))
		car_next_retarget.append(rng.randf_range(0.3, 1.0))
		car_prev_x.append(START_X)

	# 倒计时(赛道中央)
	countdown_label = Label.new()
	countdown_label.add_theme_font_size_override("font_size", 70)
	countdown_label.add_theme_color_override("font_color", Color(1, 0.9, 0.2))
	countdown_label.position = Vector2(VIEW_W / 2 - 40, (TOP_ZONE + RACE_H) / 2 - 60)
	area.add_child(countdown_label)

	winner_label = Label.new()
	winner_label.add_theme_font_size_override("font_size", 26)
	winner_label.add_theme_color_override("font_color", Color(0.4, 1, 0.5))
	winner_label.position = Vector2(VIEW_W / 2 - 220, RACE_H - 34)
	area.add_child(winner_label)

# 顶部右侧玩家信息: 圆形头像 + 昵称 + 金币 + 状态
func _build_player_info(area: Control) -> void:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.position = Vector2(VIEW_W - 320, 12)
	area.add_child(box)

	avatar_rect = TextureRect.new()
	avatar_rect.custom_minimum_size = Vector2(50, 50)
	avatar_rect.size = Vector2(50, 50)
	avatar_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	avatar_rect.material = _make_circle_material()  # 圆形裁剪
	var ph := _load_tex(IMG + "logo.png")
	if ph:
		avatar_rect.texture = ph
	box.add_child(avatar_rect)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	box.add_child(col)
	nick_label = Label.new()
	nick_label.text = "未登录"
	nick_label.add_theme_color_override("font_color", Color.WHITE)
	nick_label.add_theme_font_size_override("font_size", 15)
	col.add_child(nick_label)
	balance_label = Label.new()
	balance_label.text = "金币: -"
	balance_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	balance_label.add_theme_font_size_override("font_size", 14)
	col.add_child(balance_label)
	status_label = Label.new()
	status_label.add_theme_color_override("font_color", Color(0.6, 0.85, 1))
	status_label.add_theme_font_size_override("font_size", 11)
	col.add_child(status_label)

# 圆形头像遮罩 shader
func _make_circle_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ vec2 d = UV - vec2(0.5); if(length(d) > 0.5){ discard; } }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	return mat

# ============================ 下注网格区 ============================
func _build_bet_area() -> void:
	var panel := Panel.new()
	panel.position = Vector2(0, RACE_H)
	panel.size = Vector2(VIEW_W, BET_H)
	add_child(panel)

	var vb := VBoxContainer.new()
	vb.position = Vector2(12, 6)
	vb.add_theme_constant_override("separation", 5)
	panel.add_child(vb)

	# 第一行: 名次下拉 + 筹码 + 续投(玩家信息已移到顶部右侧)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	vb.add_child(top)

	var rl := Label.new()
	rl.text = "投注名次:"
	rl.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(rl)

	rank_option = OptionButton.new()
	for rank in range(1, RANK_COUNT + 1):
		rank_option.add_item("第%d名" % rank, rank)
	rank_option.custom_minimum_size = Vector2(110, 32)
	rank_option.item_selected.connect(func (idx):
		selected_rank = rank_option.get_item_id(idx)
		_refresh_car_bets()
	)
	top.add_child(rank_option)

	var clab := Label.new()
	clab.text = "  筹码:"
	clab.add_theme_color_override("font_color", Color.WHITE)
	top.add_child(clab)
	chip_anchor = HBoxContainer.new()
	top.add_child(chip_anchor)
	for c in CHIPS:
		var cb := Button.new()
		cb.text = str(c)
		cb.toggle_mode = true
		cb.button_pressed = (c == selected_chip)
		cb.pressed.connect(func (): _select_chip(c))
		chip_anchor.add_child(cb)
		chip_buttons.append(cb)

	var clearb := Button.new()
	clearb.text = "续投上局"
	clearb.pressed.connect(func (): Net.continue_bet())
	top.add_child(clearb)

	# 第二行: 提示
	var tip := Label.new()
	tip.text = "选好名次, 点车号即下注(押「第X名 = 该号车」, 与跑道无关)"
	tip.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	tip.add_theme_font_size_override("font_size", 12)
	vb.add_child(tip)

	# 第三行: 10 个车号按钮
	var cars_row := HBoxContainer.new()
	cars_row.add_theme_constant_override("separation", 6)
	vb.add_child(cars_row)
	car_buttons.resize(TRACK_COUNT)
	car_bet_labels.resize(TRACK_COUNT)
	for car in range(1, TRACK_COUNT + 1):
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		cars_row.add_child(col)

		var b := Button.new()
		b.custom_minimum_size = Vector2(108, 56)
		b.text = "%d号车" % car
		b.add_theme_font_size_override("font_size", 16)
		var car_no := car
		b.pressed.connect(func (): _on_car_bet(car_no))
		col.add_child(b)
		car_buttons[car - 1] = b

		var bl := Label.new()
		bl.text = ""
		bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bl.custom_minimum_size = Vector2(108, 18)
		bl.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
		bl.add_theme_font_size_override("font_size", 13)
		col.add_child(bl)
		car_bet_labels[car - 1] = bl

func _select_chip(c: int) -> void:
	selected_chip = c
	for i in range(chip_buttons.size()):
		chip_buttons[i].button_pressed = (CHIPS[i] == c)

# 点车号下注: 押「第 selected_rank 名 = car_no 号车」
func _on_car_bet(car_no: int) -> void:
	if phase != "betting":
		set_phase_text("当前不可下注")
		return
	var area := Net.area_index(car_no - 1, selected_rank)  # track=车号-1
	Net.place_bet(area, float(selected_chip))
	my_bet[area] += float(selected_chip)
	_refresh_car_bets()
	_fly_coin(car_no)

# 刷新当前名次下各车号的我方下注额
func _refresh_car_bets() -> void:
	for car in range(1, TRACK_COUNT + 1):
		var area := Net.area_index(car - 1, selected_rank)
		var v: float = my_bet[area]
		if car_bet_labels[car - 1]:
			car_bet_labels[car - 1].text = (_fmt(v) if v > 0 else "")

# 金币飞入动画: 从筹码区飞到目标车号按钮
func _fly_coin(car_no: int) -> void:
	if coin_layer == null or car_buttons[car_no - 1] == null:
		return
	var start: Vector2 = chip_anchor.global_position + Vector2(24, 12) if chip_anchor else Vector2(VIEW_W / 2, 700)
	var btn: Button = car_buttons[car_no - 1]
	var target := btn.global_position + btn.size / 2 - Vector2(16, 16)
	# Cocos 风格: 多枚金币抛物线喷洒
	var count := 4
	for k in range(count):
		_spawn_coin(start + Vector2(rng.randf_range(-14, 14), rng.randf_range(-8, 8)), target, k * 0.06)

# 单枚金币: 沿二次贝塞尔(向上拱起)抛物线飞向目标
func _spawn_coin(start: Vector2, target: Vector2, delay: float) -> void:
	var coin := _make_coin_node()
	coin_layer.add_child(coin)
	coin.global_position = start
	coin.visible = false
	# 控制点: 起点终点中点上方(抛物线弧顶)
	var ctrl := (start + target) * 0.5 + Vector2(rng.randf_range(-30, 30), -rng.randf_range(120, 200))
	var dur := 0.5
	var tw := create_tween()
	if delay > 0:
		tw.tween_interval(delay)
	tw.tween_callback(func (): coin.visible = true)
	tw.tween_method(func (t: float):
		var u := 1.0 - t
		coin.global_position = u * u * start + 2.0 * u * t * ctrl + t * t * target
	, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE)
	tw.tween_property(coin, "scale", Vector2(0.5, 0.5), 0.12)
	tw.tween_callback(coin.queue_free)

# 金币节点: 优先用 Cocos 资源 coin.png/chip.png, 否则画筹码兜底
func _make_coin_node() -> Control:
	var coin := Control.new()
	coin.size = Vector2(32, 32)
	coin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var coin_tex: Texture2D = _load_tex(IMG + "coin.png")
	if coin_tex == null:
		coin_tex = _load_tex(IMG + "chip.png")
	if coin_tex:
		var tr := TextureRect.new()
		tr.texture = coin_tex
		tr.size = Vector2(32, 32)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
		coin.add_child(tr)
	else:
		var outer := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.93, 0.2, 0.2)
		sb.set_corner_radius_all(16)
		sb.border_color = Color(1, 1, 1)
		sb.set_border_width_all(3)
		outer.add_theme_stylebox_override("panel", sb)
		outer.size = Vector2(32, 32)
		coin.add_child(outer)
		var inner := Panel.new()
		var sb2 := StyleBoxFlat.new()
		sb2.bg_color = Color(1, 0.82, 0.2)
		sb2.set_corner_radius_all(10)
		inner.add_theme_stylebox_override("panel", sb2)
		inner.size = Vector2(20, 20)
		inner.position = Vector2(6, 6)
		coin.add_child(inner)
	return coin

# ============================ Net 信号 ============================
func _connect_net() -> void:
	Net.status_changed.connect(func (t): if status_label: status_label.text = t)
	Net.logged_in.connect(func (_b): set_phase_text("已进入房间, 等待开局"))
	Net.balance_update.connect(func (b): if balance_label: balance_label.text = "金币: %s" % _fmt(b))
	Net.user_info.connect(_on_user_info)
	Net.game_free.connect(_on_game_free)
	Net.game_start.connect(_on_game_start)
	Net.bet_broadcast.connect(_on_bet_broadcast)
	Net.bet_failed.connect(func (r): set_phase_text("下注失败: " + r))
	Net.game_end.connect(_on_game_end)

func _on_user_info(nick: String, face: String) -> void:
	if nick_label:
		nick_label.text = nick if nick != "" else ("玩家" + str(Net.user_id))
	var url := Net.head_url(face)
	if url != "" and avatar_http:
		avatar_http.request(url)

func _on_avatar_downloaded(_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if code != 200 or body.size() == 0:
		return
	var img := Image.new()
	var ok := img.load_jpg_from_buffer(body)
	if ok != OK:
		ok = img.load_png_from_buffer(body)
	if ok == OK and avatar_rect:
		avatar_rect.texture = ImageTexture.create_from_image(img)

func _on_game_free(t: int) -> void:
	phase = "idle"
	time_left = t
	racing = false
	winner_label.text = ""
	if light: light.visible = false
	if finisher_line: finisher_line.visible = false
	countdown_label.text = ""
	_hide_result()
	_reset_cars()
	_clear_my_bet()
	set_phase_text("等待开局 %ds" % t)

func _on_game_start(t: int) -> void:
	phase = "betting"
	time_left = t
	racing = true
	winner_label.text = ""
	_count_played = false
	_hide_result()
	if finisher_line: finisher_line.visible = false
	if light:
		light.visible = true
		light.texture = _load_tex(IMG + "lightgreen.png")
	_reset_cars()
	for i in range(cars.size()):
		car_anim_target[i] = rng.randf_range(MID_LEFT, MID_RIGHT)
		car_speed[i] = rng.randf_range(150.0, 380.0)
		car_next_retarget[i] = rng.randf_range(0.2, 0.9)
	_play(sfx_start)
	set_phase_text("下注中 %ds" % t)

func _on_bet_broadcast(area: int, _amount: float) -> void:
	# 仅自己下注的格子本地累计显示(广播未区分玩家, 这里用余额变化间接体现)
	pass

func _on_game_end(order: Array, _area_win: Array, my_all_score: float) -> void:
	phase = "result"
	racing = false
	countdown_label.text = ""
	if light:
		light.texture = _load_tex(IMG + "lightred.png")
	# 开奖才显示终点线
	if finisher_line:
		finisher_line.visible = true
	# order[i] = 第 (i+1) 名的车号(1..10)。右→左冲线: 名次越前 x 越靠左(终点线)。
	for i in range(flames.size()):
		if flames[i]:
			flames[i].visible = false
	for pos in range(order.size()):
		var car_no: int = order[pos]
		if car_no < 1 or car_no > TRACK_COUNT:
			continue
		var idx := car_no - 1
		var target_x: float = FINISH_X + pos * 11.0
		car_target[idx] = target_x
		var tw := create_tween()
		tw.tween_property(cars[idx], "position:x", target_x, 1.2 + pos * 0.12).set_trans(Tween.TRANS_CUBIC)
	var champ: int = order[0] if order.size() > 0 else 0
	var res := "未中"
	if my_all_score > 0:
		res = "赢 %s" % _fmt(my_all_score)
	elif my_all_score < 0:
		res = "输 %s" % _fmt(-my_all_score)
	winner_label.text = "开奖: 冠军 %d号车   本局: %s" % [champ, res]
	set_phase_text("开奖! 名次: " + _order_text(order))
	_play(sfx_over)
	_clear_my_bet()
	# 先播放冲线动画, ~1.8s 后再弹前三名结果页
	get_tree().create_timer(1.8).timeout.connect(func ():
		if phase == "result":
			_show_result(order)
	)

# ============================ 每帧 ============================
func _process(delta: float) -> void:
	# 赛道滚动(赛车右→左, 路面相对向右滚)
	if racing and road_a and road_b:
		road_scroll += delta * 360.0
		var w := VIEW_W
		var off := fmod(road_scroll, w)
		road_a.position.x = off
		road_b.position.x = off - w
	# 倒计时
	if phase == "betting" or phase == "idle":
		tick_acc += delta
		if tick_acc >= 1.0:
			tick_acc -= 1.0
			if time_left > 0:
				time_left -= 1
			if phase == "betting":
				countdown_label.text = str(time_left) if time_left <= 5 and time_left > 0 else ""
				set_phase_text("下注中 %ds" % time_left)
				_update_light(time_left)
				if time_left == 5 and not _count_played:
					_count_played = true
					_play(sfx_count)
			elif phase == "idle":
				set_phase_text("等待开局 %ds" % max(time_left, 0))
	# 比赛中: 每辆车独立速度/目标在中段来回跑(有快有慢/能超越), 开奖才归位。
	if racing:
		var avg := 0.0
		for c in cars:
			avg += c.position.x
		avg /= max(1, cars.size())
		for i in range(cars.size()):
			car_next_retarget[i] -= delta
			if car_next_retarget[i] <= 0.0:
				car_next_retarget[i] = rng.randf_range(0.5, 1.7)
				car_anim_target[i] = rng.randf_range(MID_LEFT, MID_RIGHT)
				car_speed[i] = rng.randf_range(150.0, 380.0)
			var cur: float = cars[i].position.x
			var tgt: float = car_anim_target[i]
			var nx: float = move_toward(cur, tgt, car_speed[i] * delta)
			nx = clamp(nx, MID_LEFT - 20, START_X)
			var vx: float = (car_prev_x[i] - nx) / max(delta, 0.0001)  # 向左速度(px/s)
			car_prev_x[i] = nx
			cars[i].position.x = nx
			var lane_y: float = LANE_TOP + i * LANE_H
			# 尾焰: 贴车尾(右), 仅"超越"时出现(比平均靠前 且 向左加速)
			if i < flames.size() and flames[i]:
				var overtaking := nx < avg - 25.0 and vx > 90.0
				if overtaking:
					flames[i].visible = true
					flames[i].position = Vector2(nx + CAR_W - 4, lane_y + 5)
					flames[i].scale = Vector2(rng.randf_range(0.85, 1.25), 1.0)
				else:
					flames[i].visible = false

func _update_light(t: int) -> void:
	if not light:
		return
	if t <= 2:
		light.texture = _load_tex(IMG + "lightred.png")
	elif t <= 4:
		light.texture = _load_tex(IMG + "lightyellow.png")
	else:
		light.texture = _load_tex(IMG + "lightgreen.png")

# ============================ 工具 ============================
func _reset_cars() -> void:
	for i in range(cars.size()):
		var x := START_X - rng.randf_range(0, 10)
		cars[i].position.x = x
		if i < car_prev_x.size():
			car_prev_x[i] = x
		if i < flames.size() and flames[i]:
			flames[i].visible = false

func _clear_my_bet() -> void:
	for i in range(100):
		my_bet[i] = 0.0
	_refresh_car_bets()

func set_phase_text(t: String) -> void:
	if phase_label:
		phase_label.text = t

func _rank_name(rank: int) -> String:
	match rank:
		1: return "冠军"
		2: return "亚军"
		3: return "季军"
		_: return "第%d名" % rank

func _order_text(order: Array) -> String:
	var parts := []
	for c in order:
		parts.append(str(c))
	return ",".join(parts)

func _fmt(v: float) -> String:
	return str(int(round(v)))

func _make_texrect(path: String) -> TextureRect:
	var tex: Texture2D = _load_tex(path)
	if tex == null:
		return null
	var tr := TextureRect.new()
	tr.texture = tex
	return tr

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

# ============================ 结果页 + 音效 ============================
func _build_result_page() -> void:
	result_panel = Control.new()
	result_panel.position = Vector2(0, 44)
	result_panel.size = Vector2(VIEW_W, RACE_H)
	result_panel.visible = false
	result_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(result_panel)
	var bg := _make_texrect(IMG + "resultbg.jpg")
	if bg:
		bg.position = Vector2.ZERO
		bg.size = Vector2(VIEW_W, RACE_H)
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		result_panel.add_child(bg)
	var title := Label.new()
	title.name = "title"
	title.text = "本局前三名"
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1, 0.9, 0.3))
	title.position = Vector2(VIEW_W / 2 - 90, 16)
	result_panel.add_child(title)

func _show_result(order: Array) -> void:
	if result_panel == null:
		return
	for ch in result_panel.get_children():
		if ch.has_meta("slot"):
			ch.queue_free()
	var positions := [Vector2(VIEW_W / 2 - 95, 80), Vector2(VIEW_W / 2 - 340, 130), Vector2(VIEW_W / 2 + 160, 130)]
	var sizes := [Vector2(190, 150), Vector2(150, 120), Vector2(150, 120)]
	for pos_i in range(min(3, order.size())):
		var car_no: int = order[pos_i]
		if car_no < 1 or car_no > TRACK_COUNT:
			continue
		var cont := Control.new()
		cont.set_meta("slot", true)
		cont.position = positions[pos_i]
		result_panel.add_child(cont)
		var win := _make_texrect(IMG + ("winner%d.png" % car_no))
		if win:
			win.size = sizes[pos_i]
			win.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			cont.add_child(win)
		var badge := _make_texrect(IMG + ("result%d.png" % (pos_i + 1)))
		if badge:
			badge.size = Vector2(64, 42)
			badge.position = Vector2(0, -34)
			badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			cont.add_child(badge)
		var lbl := Label.new()
		lbl.text = "%d号车" % car_no
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.position = Vector2(sizes[pos_i].x / 2 - 26, sizes[pos_i].y + 4)
		cont.add_child(lbl)
	result_panel.visible = true

func _hide_result() -> void:
	if result_panel:
		result_panel.visible = false

func _build_audio() -> void:
	sfx_count = _make_audio(SND + "cuttime.mp3")
	sfx_start = _make_audio(SND + "staring.mp3")
	sfx_over = _make_audio(SND + "over.mp3")

func _make_audio(path: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	if ResourceLoader.exists(path):
		p.stream = load(path)
	add_child(p)
	return p

func _play(p: AudioStreamPlayer) -> void:
	if p and p.stream:
		p.play()
