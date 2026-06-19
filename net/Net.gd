extends Node
## 极速赛车 网狐协议 WebSocket 客户端(autoload 单例 Net)。
## 对接后端 dezhouRacing: 握手 → 登录(100/6) → 进服(1/2) → 坐下(3/3) → 请求场景(220/1) → 游戏循环。
## 线格式(小端): checkCode(1=0) + dataType(1=2) + size(2,含8头) + mainCmd(2) + subCmd(2) + body。
## 首包握手(0/2)在 8 字节头后多带一个 u16(4)。

# ---------------- 命令号(对齐后端 Cmd.java) ----------------
const MDM_KEEP := 0
const SUB_HEARTBEAT := 1
const SUB_HANDSHAKE := 2

const MDM_MB_LOGON := 100
const SUB_MB_LOGON_THIRD := 6
const SUB_MB_LOGON_SUCCESS := 100
const SUB_MB_LOGON_FAILURE := 11

const MDM_STATUS_SERVICE := 101

const MDM_GR_LOGON := 1
const SUB_GR_LOGON_MOBILE := 2
const SUB_GR_LOGON_FINISH := 102

const MDM_GR_USER := 3
const SUB_GR_USER_SITDOWN := 3
const SUB_GR_USER_ENTER := 100
const SUB_GR_USER_SCORE := 101
const SUB_GR_USER_STATUS := 102

const MDM_GF_FRAME := 220
const SUB_GF_GAME_OPTION := 1
const SUB_GF_GAME_STATUS := 100
const SUB_GF_GAME_SCENE := 101

const MDM_GF_GAME := 200
const SUB_C_PLACE_JETTON := 1
const SUB_C_CONTINUE_JETTON := 9
const SUB_S_GAME_FREE := 99
const SUB_S_GAME_START := 100
const SUB_S_PLACE_BET := 101
const SUB_S_GAME_END := 102
const SUB_S_SEND_RECORD := 106
const SUB_S_PLACE_JETTON_FAIL := 107

const TRACK_COUNT := 10
const RANK_COUNT := 10
const AREA_MAX := 100

# ---------------- 信号 ----------------
signal status_changed(text: String)
signal logged_in(balance: float)
signal balance_update(balance: float)
signal user_info(nick: String, face_url: String)
signal game_free(time_left: int)
signal game_start(time_left: int)
signal bet_broadcast(area: int, amount: float)
signal bet_failed(reason: String)
# order: 名次→车号(index 0=冠军, 值=车号 1..10); area_win[100]; my_all_score 本人本局净输赢
signal game_end(order: Array, area_win: Array, my_all_score: float)
signal game_record(order: Array)

# ---------------- 配置/状态 ----------------
var host := "111.170.34.80"
var port := 8075
var user_id := 1000833
var account := ""
var balance := 0.0

var _ws := WebSocketPeer.new()
var _state := WebSocketPeer.STATE_CLOSED
var _hb_acc := 0.0

func connect_to_server(p_user_id: int = -1, p_host: String = "", p_port: int = -1) -> void:
	if p_user_id > 0:
		user_id = p_user_id
	if p_host != "":
		host = p_host
	if p_port > 0:
		port = p_port
	account = str(user_id)
	var url := "ws://%s:%d" % [host, port]
	emit_signal("status_changed", "连接中: " + url)
	var err := _ws.connect_to_url(url)
	if err != OK:
		emit_signal("status_changed", "连接失败 err=%d" % err)

func _process(delta: float) -> void:
	_ws.poll()
	var s := _ws.get_ready_state()
	if s != _state:
		_state = s
		if s == WebSocketPeer.STATE_OPEN:
			_on_open()
		elif s == WebSocketPeer.STATE_CLOSED:
			emit_signal("status_changed", "连接已断开")
	if s == WebSocketPeer.STATE_OPEN:
		while _ws.get_available_packet_count() > 0:
			_on_packet(_ws.get_packet())
		# 心跳: 每 20s 发一次
		_hb_acc += delta
		if _hb_acc >= 20.0:
			_hb_acc = 0.0
			_send(MDM_KEEP, SUB_HEARTBEAT, ByteBuf.new())

# ---------------- 连接建立: 握手 + 登录 ----------------
func _on_open() -> void:
	emit_signal("status_changed", "已连接, 握手登录中...")
	_send_handshake()
	_send_login()

func _send_handshake() -> void:
	# 首包: 8 字节头(0/2) + u16(4) 标志
	var body := ByteBuf.new()
	body.u16(4)
	_send(MDM_KEEP, SUB_HANDSHAKE, body)

func _send_login() -> void:
	# 100/6: byte(logoTimes) + utf16(passMd5,33) + utf16(account,32) + utf16(machineId,33)
	var b := ByteBuf.new()
	b.u8(0)
	# 空 MD5(后端识别为"未提供密码"则跳过校验): d41d8cd98f00b204e9800998ecf8427e
	b.utf16("d41d8cd98f00b204e9800998ecf8427e", 33)
	b.utf16(account, 32)
	b.utf16("godot-jssc", 33)
	_send(MDM_MB_LOGON, SUB_MB_LOGON_THIRD, b)

func _send_game_logon() -> void:
	# 1/2: u32(userId) + utf16(passMd5,33) + utf16(machineId,33)
	var b := ByteBuf.new()
	b.u32(user_id)
	b.utf16("", 33)
	b.utf16("godot-jssc", 33)
	_send(MDM_GR_LOGON, SUB_GR_LOGON_MOBILE, b)

func _send_enter_scene() -> void:
	_send(MDM_GR_USER, SUB_GR_USER_SITDOWN, ByteBuf.new())
	_send(MDM_GF_FRAME, SUB_GF_GAME_OPTION, ByteBuf.new())

# ---------------- 下注 ----------------
## area = track*10 + (rank-1), track 0..9, rank 1..10
func place_bet(area: int, amount: float) -> void:
	if area < 0 or area >= AREA_MAX:
		return
	var b := ByteBuf.new()
	b.u8(area)
	b.f64(amount)
	_send(MDM_GF_GAME, SUB_C_PLACE_JETTON, b)

func continue_bet() -> void:
	_send(MDM_GF_GAME, SUB_C_CONTINUE_JETTON, ByteBuf.new())

func area_index(track: int, rank: int) -> int:
	return track * RANK_COUNT + (rank - 1)

# ---------------- 发送(封帧) ----------------
func _send(main_cmd: int, sub_cmd: int, body: ByteBuf) -> void:
	if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var payload := body.bytes() if body != null else PackedByteArray()
	var total := 8 + payload.size()
	var out := ByteBuf.new()
	out.u8(0)            # checkCode
	out.u8(2)            # dataType
	out.u16(total)       # size(含头)
	out.u16(main_cmd)
	out.u16(sub_cmd)
	var head := out.bytes()
	var frame := PackedByteArray()
	frame.append_array(head)
	frame.append_array(payload)
	_ws.send(frame, WebSocketPeer.WRITE_MODE_BINARY)

# ---------------- 接收(解帧 + 分发) ----------------
func _on_packet(frame: PackedByteArray) -> void:
	if frame.size() < 8:
		return
	var buf := ByteBuf.new(frame)
	buf.r_u8()             # checkCode
	buf.r_u8()             # dataType
	buf.r_u16()            # size
	var main_cmd := buf.r_u16()
	var sub_cmd := buf.r_u16()
	_dispatch(main_cmd, sub_cmd, buf)

func _dispatch(main_cmd: int, sub_cmd: int, b: ByteBuf) -> void:
	if main_cmd == MDM_MB_LOGON and sub_cmd == SUB_MB_LOGON_SUCCESS:
		_parse_logon_success(b)
		emit_signal("status_changed", "大厅登录成功")
		_send_game_logon()
	elif main_cmd == MDM_MB_LOGON and sub_cmd == SUB_MB_LOGON_FAILURE:
		emit_signal("status_changed", "登录失败")
	elif main_cmd == MDM_GR_LOGON and sub_cmd == SUB_GR_LOGON_FINISH:
		emit_signal("status_changed", "进入游戏服, 坐下中...")
		_send_enter_scene()
		emit_signal("logged_in", balance)
	elif main_cmd == MDM_GR_USER and sub_cmd == SUB_GR_USER_SCORE:
		_parse_user_score(b)
	elif main_cmd == MDM_GF_GAME and sub_cmd == SUB_S_GAME_FREE:
		var t := b.r_u8()
		emit_signal("game_free", t)
	elif main_cmd == MDM_GF_GAME and sub_cmd == SUB_S_GAME_START:
		var t := b.r_u8()
		emit_signal("game_start", t)
	elif main_cmd == MDM_GF_GAME and sub_cmd == SUB_S_PLACE_BET:
		b.r_u16()            # chair
		var area := b.r_u8()
		var amt := b.r_f64()
		emit_signal("bet_broadcast", area, amt)
	elif main_cmd == MDM_GF_GAME and sub_cmd == SUB_S_PLACE_JETTON_FAIL:
		b.r_u16()
		b.r_u8()
		b.r_f64()
		b.r_u8()
		var desc := b.r_utf16(128)
		emit_signal("bet_failed", desc)
	elif main_cmd == MDM_GF_GAME and sub_cmd == SUB_S_GAME_END:
		_parse_game_end(b)
	elif main_cmd == MDM_GF_GAME and sub_cmd == SUB_S_SEND_RECORD:
		var rank := _read_rank(b)
		emit_signal("game_record", _order_from_rank(rank))
	# 其余(场景 220/101、用户进入 3/100 等)暂不解析, 状态由 start/free/end 驱动。

func _parse_user_score(b: ByteBuf) -> void:
	b.r_u32()              # userId
	balance = b.r_f64()    # score
	emit_signal("balance_update", balance)

# 解析登录成功 100/100(对齐 LobbyPackets.logonSuccess 字段顺序)
func _parse_logon_success(b: ByteBuf) -> void:
	b.r_u16()                 # wFaceID
	b.r_u8()                  # cbGender
	b.r_u32()                 # dwCustomID
	b.r_u32()                 # dwUserID
	b.r_u32()                 # dwGameID
	b.r_utf16(32)             # szAccounts
	var nick := b.r_utf16(32) # szNickName
	var face := b.r_utf16(128)# szSign(=faceUrl)
	balance = b.r_f64()       # lUserScore
	emit_signal("balance_update", balance)
	emit_signal("user_info", nick, face)

# 头像完整 URL: face 为空→空; http 开头→原样; 否则按头像服务器拼 8600/dzfile/img/{face}
func head_url(face: String) -> String:
	if face == null or face == "" or face == "-1":
		return ""
	if face.begins_with("http"):
		return face
	return "http://%s:8600/dzfile/img/%s" % [host, face]

func _read_rank(b: ByteBuf) -> Array:
	var rank := []
	for i in range(TRACK_COUNT):
		rank.append(b.r_u8())
	return rank

# rank[track] = 名次(1..10) → order[名次-1] = 车号(track+1)
func _order_from_rank(rank: Array) -> Array:
	var order := []
	order.resize(RANK_COUNT)
	for i in range(RANK_COUNT):
		order[i] = 0
	for track in range(TRACK_COUNT):
		var r: int = rank[track]
		if r >= 1 and r <= RANK_COUNT:
			order[r - 1] = track + 1
	return order

func _parse_game_end(b: ByteBuf) -> void:
	# byte timeLeave + rank[10] + areaWin[100] + double[100] myAreaScore + double myAllScore + ...
	b.r_u8()                                   # timeLeave
	var rank := _read_rank(b)                  # rank[10]
	var area_win := []
	for i in range(AREA_MAX):
		area_win.append(b.r_u8())              # areaWin[100]
	for i in range(AREA_MAX):
		b.r_f64()                              # myAreaScore[100], 跳过
	var my_all := 0.0
	if b.remaining() >= 8:
		my_all = b.r_f64()                     # myAllScore
	emit_signal("game_end", _order_from_rank(rank), area_win, my_all)
