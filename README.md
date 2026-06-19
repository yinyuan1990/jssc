# 极速赛车 JSSC — Godot 4.5 客户端

对接后端 `dezhouRacing`(WebSocket 网狐协议)的极速赛车客户端。上半部赛道动画 + 红绿灯倒计时, 下半部 10×10 下注网格。

## 打开

用 **Godot 4.5** 打开本目录(`E:\godot\jssc`)的 `project.godot`。主场景 `scenes/Main.tscn`。

## 玩法/对接

- 后端: `game/dezhouRacing`(默认 `ws://111.170.34.80:8075`)。
- 顶栏输入用户ID(默认 1000833) + 服务器IP, 点「连接」。
- 自动完成: 握手 → 登录(100/6) → 进服(1/2) → 坐下(3/3) → 请求场景(220/1)。
- 开局后(下注阶段)点底部网格的格子下注: 押「X号道 = 第Y名」, 区域索引 `area = track*10 + (rank-1)`。
- 1 分钟一局。开奖时按服务端下发的名次(名次→车号)播放冲线动画并结算。

## 协议对齐(与后端 dezhouRacing 一致)

- 帧: `checkCode(1=0) + dataType(1=2) + size(2,含8头) + mainCmd(2) + subCmd(2) + body`, 全小端。
- 首包握手(0/2)头后多带 `u16(4)`。
- 字符串 UTF16LE 定长; 金币/分数 8 字节 double 小端。
- 开奖结果: `rankByTrack[10]`(下标=跑道, 值=名次) → 客户端转成 `order[名次-1]=车号`(冠军在前)。

## 目录

- `net/ByteBuf.gd` — 小端字节读写 + UTF16/double
- `net/Net.gd` — autoload 单例, WebSocket 网狐协议客户端(登录/进房/下注/收开奖)
- `scripts/Main.gd` — 主场景(赛道动画 + 下注网格)
- `scenes/Main.tscn` — 主场景
- `assets/html_racing/` — 网页版整理的赛车/赛道/灯光/赢家图 + 字体 + 音效

## 待完善(可后续迭代)

- 赢家结果页(`resultbg.jpg` + `winner1..10.png` 前三名大图)、音效(`staring/cuttime/over.mp3`)接入。
- 路单/开奖历史面板(后端已有 `/admin/control/draw`)。
- 下注广播按玩家区分(当前自己下注本地乐观显示)。
