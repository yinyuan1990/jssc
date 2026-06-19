# HTML 极速赛车资源说明

这个目录存放从网页端极速赛车开奖动画整理出来的资源，供 Godot 版本参考和直接使用。

原始网页动画入口：

`E:\godot\racing\reference\rwbgh\js\lib\finishAnimation\jisusc_index.html`

原始网页动画核心脚本：

`E:\godot\racing\reference\rwbgh\js\lib\finishAnimation\js\main.js`

原始网页样式：

`E:\godot\racing\reference\rwbgh\js\lib\finishAnimation\css\style.css`

## 目录结构

- `images`：赛车、赛道、远景、灯光、结果页图片
- `sound`：倒计时、起跑、结束音效
- `fonts`：网页倒计时数字字体
- `preview_html_racing_assets.png`：资源预览图

## 背景图对应

- `images/top_header.jpg`：顶部黑色标题栏背景，原尺寸 `1334x114`
- `images/scenery.jpg`：远景建筑横幅，原尺寸 `2668x119`
- `images/road.jpg`：赛道路面横向滚动图，原尺寸 `2660x520`
- `images/finisher.png`：终点黑白格线，原尺寸 `249x515`

网页端不是一张完整背景图，而是由上面几张图分层叠加出来的。

## 赛车图对应

- `images/car1.png`
- `images/car2.png`
- `images/car3.png`
- `images/car4.png`
- `images/car5.png`
- `images/car6.png`
- `images/car7.png`
- `images/car8.png`
- `images/car9.png`
- `images/car10.png`

这些是网页动画里跑道上的 10 辆赛车。

结果页前三名大车图：

- `images/winner1.png` 到 `images/winner10.png`

## 动画辅助图

- `images/wheel.gif`：车轮动画
- `images/wind.png`：加速风效
- `images/flame.png`：尾焰效果
- `images/trafficlight.png`：交通灯底座/背景
- `images/lightred.png`：红灯亮起
- `images/lightyellow.png`：黄灯亮起
- `images/lightgreen.png`：绿灯亮起
- `images/numbersprite.png`：名次数字精灵图
- `images/resultbg.jpg`：前三名结果页背景
- `images/result1.png` / `result2.png` / `result3.png`：前三名标识

## 音效

- `sound/cuttime.mp3`：倒计时音效
- `sound/staring.mp3`：起跑音效，原网页文件名就是 `staring`
- `sound/over.mp3`：结束音效

## 网页端动画逻辑

核心文件：

`E:\godot\racing\reference\rwbgh\js\lib\finishAnimation\js\main.js`

主要函数：

- `startcountdown(timer)`：重置车辆位置，显示倒计时和红黄绿灯
- `countdowntimer(timer)`：控制红灯、黄灯、绿灯显示
- `startanimation()`：开始跑动，赛道和远景循环滚动，车辆随机前后移动
- `animate()`：每隔一段时间给 10 辆车随机目标位置
- `checkposition()`：根据车辆当前 X 坐标刷新名次显示
- `finishgame(finalresult)`：根据开奖结果把车辆移动到终点顺序
- `resultpage(finalresult)`：固定显示最终冲线位置
- `winnerpage(results)`：展示前三名结果页

`finalresult` 是逗号分隔的 10 个车号，例如：

```text
5,1,10,9,2,4,6,3,8,7
```

表示第 1 名是 5 号车，第 2 名是 1 号车，第 3 名是 10 号车，以此类推。

## Godot 使用建议

Godot 当前脚本引用路径：

`res://assets/html_racing/images/car1.png`

`res://assets/html_racing/images/road.jpg`

`res://assets/html_racing/images/top_header.jpg`

建议在 Godot 中按网页层级重建：

1. 顶部：`top_header.jpg`
2. 远景：`scenery.jpg`
3. 赛道：`road.jpg`，横向循环滚动
4. 终点线：`finisher.png`
5. 赛车：`car1.png` 到 `car10.png`
6. 灯光：`trafficlight.png` 加 `lightred/yellow/green`
7. 倒计时：使用 Godot Label 或数字字体
8. 结果页：`resultbg.jpg` 加 `winner*.png`

网页端原始画布宽度大约按 `1334` 设计，迁移到横屏时可以按比例放大到 `1920x1080`。
