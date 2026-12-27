# 开发说明

项目简介、截图和许可见 [README](../README.md)。

## 构建和测试

```sh
xcodegen generate
xcodebuild test -project YunxinDrift.xcodeproj -scheme YunxinDrift -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' CODE_SIGNING_ALLOWED=NO
xcodebuild build -project YunxinDrift.xcodeproj -scheme YunxinDrift -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' CODE_SIGNING_ALLOWED=NO
xcrun simctl boot 'iPhone 18 Pro Max' || true
APP_PATH="$(xcodebuild -project YunxinDrift.xcodeproj -scheme YunxinDrift -sdk iphonesimulator -showBuildSettings CODE_SIGNING_ALLOWED=NO | awk -F ' = ' '/TARGET_BUILD_DIR/ { print $2; exit }')/YunxinDrift.app"
xcrun simctl install booted "$APP_PATH"
xcrun simctl launch booted com.yunxin.drift
```

工程版本为 **1.2.0 (18)**，横屏 3D 街机赛车，界面用 UIKit，画面用 RealityKit。五条带高低起伏的闭合赛道：落日海岸、高山公路、午夜街区、沙漠峡谷、港口码头。每条有两圈四车竞速、90 秒漂移挑战、限时闯关三项赛事，另有漂移广场的自由驾驶。车库有十五辆车，每辆都是独立的 3D 车身。原车辆 ID、价格及解锁存档继续有效。

流程为首页 → 赛事 → 片头 → 倒计时 → 比赛 → 结算 → 下一项/重开/返回。首页大按钮直接进入下一项没拿满星的赛事，底部四个按钮是赛事、车库、改装、自由驾驶，设置在右上角。首次从常规入口开赛前先看驾驶指南，以后可从赛事页和设置重看。比赛中的操作提示每种最多出现两次，会用了就不再出现。首页的「漂移教学」用初始车在落日海岸自动演示三星跑法，逐帧点亮方向、刹车和漂移键。可切换半速、暂停或重看。点「跟练」后，游戏会在关键动作前暂停，按下亮起的单键或同时按齐亮起的组合键后继续。点「看演示」可从当前位置恢复自动演示。演示和跟练不发奖励、不计入生涯，结束后点「自己试试」会用玩家的车辆和操控设置直接进入正式漂移挑战。

默认自动油门，可在设置切换手动。转向可选左右按键或滑杆，灵敏度分三档，还有左手布局。按键支持按住、多指同时操作和左右键之间直接滑动。外接键盘和模拟器用 A/D 转向、W 油门、S 刹车、空格漂移、N 氮气、Esc 暂停，方向键也可以。切到后台会暂停比赛并松开所有按键。

## 赛道、星星和奖励

| 赛道 | 解锁所需星数 | 漂移一/二/三星分数 | 闯关起始秒数 | 每道门加秒 |
| --- | --- | --- | --- | --- |
| 落日海岸 | 0 | 1,400 / 2,700 / 9,700 | 11.5 | 9 |
| 高山公路 | 3 | 2,000 / 3,000 / 22,500 | 13.4 | 12 |
| 午夜街区 | 7 | 1,500 / 2,500 / 19,500 | 11 | 11 |
| 沙漠峡谷 | 12 | 1,000 / 1,900 / 6,100 | 12 | 12 |
| 港口码头 | 18 | 2,000 / 3,100 / 27,000 | 12.6 | 12 |

这些数字和每条赛道的对手都写在 `RaceTrackCatalog.swift`。十五项赛事各有三颗星，共 45 颗。竞速按完赛、前三、冠军授予，漂移按上表分数授予，限时闯关按完赛、精准过 3 道门、精准过 5 道门授予。星星永久保留。完成赛前任务或赢得竞速才发金币，当局每颗新星额外奖励 75 金币。每条赛道的各项赛事在完赛后轮换任务，重开或提前退出沿用原任务。

- **竞速**：任务依次为完赛、进入前三、两次干净过弯后完赛、超车一次后完赛，各奖 110、170、190、170 金币。普通赛夺冠另奖 180 金币并解锁本赛道的精英重赛。精英赛轮换后三项任务，夺冠另奖 330 金币。对手全部冲线后还有 90 秒，超时算未完赛。
- **漂移挑战**：完成 90 秒挑战并达到本局目标奖 180 金币。目标在一星线、二星线、一二星中点和二三星中点之间轮换。
- **限时闯关**：单人一圈，按顺序过六道门，每过一道加时，压中蓝线再加 3 秒。撞墙扣 2 秒。倒计时耗尽或车辆报废就结束。完赛且精准过门达到本局目标才发奖。目标依次为 0、2、1、4 道，分别奖 150、200、175、250 金币。
- **自由驾驶**：在开阔的漂移广场（`RaceTrack.arena`）单人随便开，不计时、没有对手、撞不坏，显示漂移分但不结算金币和星星。

赛道上没有金币。驾驶技巧可补充氮气，其中干净超车和干净过弯还可推进相应任务。中途退出、超时或报废未完赛均不发奖。同一局只结算一次。

「回到赛道」会把车摆回路上的空位。竞速给自己的成绩加 5 秒，不影响对手。玩家冲线后，按罚时继续模拟未完赛对手的行驶来判定名次。已冲线的车不再参与碰撞和跟车加速。漂移挑战从剩余时间里扣 5 秒，但最多扣到剩 5 秒，不会直接结束。限时闯关扣 5 秒倒计时，扣完就结束，操作前会提示确认。发车前和自由驾驶不罚时。暂停和救援界面按当时的剩余时间显示实际罚时。车辆报废后每局可花金币修一次，从原地继续，罚时规则相同；限时闯关不能修。摆回和修好后有 2.5 秒保护（`RaceSimulation.shelter`），对手会变透明穿过去，不会撞上玩家。

## 驾驶、对手与成长规则

每辆车的基础抓地力由 `VehicleSkin.raceGrip` 决定，单位为 m/s²，速度过高会推头。触屏方向键轻点微调，持续按住逐渐增加转向力度。单独使用键盘或大幅滑杆转向也有长按辅助。按住方向进入急弯时，自动油门根据弯度和车速适当收油，手动给油和氮气加速保留原有动力。松手、切向、漂移或暂停会重置长按计时。按住漂移并向弯内打方向，车尾就会甩出去，方向打得越多角度越大。车头朝向与实际行驶方向分开计算，夹角就是仪表上的侧滑角。松开漂移后保持方向和油门，车会以较小的角度继续滑；反打或松开方向就回正。高速时左右快速甩方向也能不按键起漂。横滑会损失车速。玩家在急弯起漂时，游戏根据弯度、车速、抓地力和向弯内的移动速度短暂增加横向抓地力。自动油门同步收油，主动给油和使用氮气时保留动力。持续漂移后回正并给油，出弯加速先强后弱，再次起漂或刹车会取消剩余加速。

氮气开局是满的，满罐大约能用 5 秒。平时缓慢回充，漂移时快得多，驾驶技巧也会补一些。用空后要回到 15% 才能再点。保持给油，在绿灯亮起的瞬间按氮气是完美起步，按早了会打滑。

漂移只在弯道里计分：半径 90 米以内算弯（`RaceTrack.cornerRadius`），约 70 米以内才有分，越急分越高，而且甩尾方向要与弯道一致。直道上左右甩、倒回去重复漂同一段都不得分。连段在离开弯道后保留 2.5 秒（`RaceSimulation.chainWindow`），期间接上另一个弯算一次衔接，衔接和持续时间都会提高倍率，最高 5 倍。撞墙只保留当前连段的四分之一并断开连段，碰到别的车只断连段。之后 0.6 秒内不计漂移分（`impactLockout`）。暂停会冻结连段。

漂移挑战（`RaceMode.drift`）给顺着弯道前进的漂移增加基础分，随本局得分逐渐减少这部分加分。入弯前连续刹车减速再起漂有额外加成，撞墙或复位会清除加成。直道乱滑、反复换向和长时间打死方向会降低得分和倍率增长速度。单次反打有容错，松开漂移回正行驶后逐步恢复。任务进度与星级只计算已结算的连段。漂移挑战里撞墙的车损减半；车况越差，每次撞墙掉得越少，最低按六成算。坡度按 `RaceHandling.slopeEffect` 影响加速，停车不踩油门时不会顺坡溜车。

竞速中玩家从最后一位发车。三名对手由 `RaceDriver`（`RaceRivals.swift`）驾驶，各有名字和性格：有的守位置，有的敢超车，有的爱漂移，也会失误。他们会绕开前车和停在路上的车，直道上会用氮气，并在领先或落后玩家 110 米内按差距收放速度，最多 ±6%。精英赛每局会变化重点对手，车手更早用氮气。精英赛和后三站普通赛的对手会在最后 200 米寻找直道冲刺机会。对手的车漆会自动避开玩家的颜色。越往后的赛道越需要更快的车或改装，港口码头最难夺冠。

十五辆车分四类（`VehicleSkin.bodyTypes`）：轿车 2、跑车 6、SUV 3、性能车 4，极速、加速、抓地和耐撞各不相同。车辆 id 只增不改，老存档的解锁照旧。三项改装沿用原存档的三个栏位，各三级：

| 改装 | 存档栏位 | 每级效果 | 三级价格 |
| --- | --- | --- | --- |
| 操控 | `steer` | 抓地 +4%、转向响应 +9% | 150 / 400 / 900 |
| 引擎 | `magnet` | 加速 +4%、极速 +1.5% | 100 / 300 / 700 |
| 车身 | `revive` | 撞墙损伤 −12%，修车费 50 依次降到 40 / 30 / 20 | 200 / 500 / 1,000 |

旧存档里的磁吸、救援等级直接计为引擎、车身等级。

车库左侧是车名和四条数值：极速为千米/时，其余三项为百分制，并标出和当前车的差值。下面一行是车型分页（`garage.type`）、喷漆、细看和解锁/装备按钮，最底下是横向车辆卡片。首页和车库里拖动车身可以转着看，「细看」里还能上下改变视角和双指缩放，右上角重置镜头。未解锁的车也能预览，只有确认解锁才扣金币。喷漆有十六种颜色，已拥有的车随时免费更换。

当前是第 11 版规则（`RaceObjectives.rules`）。竞速和闯关纪录从第 5 版起、漂移纪录从第 7 版起继续作为挑战目标。更早的纪录保留到该赛道首次按新规则完赛。已有车辆、改装、金币、星级和赛道解锁都保留。没有单独保存星级的旧漂移纪录，按各自版本的分数线折算。以后修改操控、计分或赛道时需递增规则版本，并核对受影响的赛事。

改动操控、对手、赛道、计分或车辆数值后，用下面的脚本在本机无界面地跑真实的比赛模拟，再按结果调整 `RaceTrackCatalog.swift`：

```sh
tools/balance/run.sh circuit
```

`circuit` 看各种水平和车辆的名次，`drift` 看漂移得分和星级线，`checkpoint` 看闯关时间，`traffic` 看对手避让，`wall` 看撞墙和贴墙，`slide` 重放自由驾驶和午夜街区首弯，`feel` 看转向和漂移的反应快慢，`soak` 用乱按的方式长跑找异常，`career` 模拟从零打满生涯。`slide` 列出的 30、60、120 是输入采样频率，不能用来判断设备渲染帧率。

## 画面

`RaceWorld` 负责总装。`RaceStageKit*.swift` 是各赛道共用的路面、护栏、起点、地形、阴影和检查门，每条赛道自己的布景在 `RaceStageCoast*`、`RaceStageAlpine*`、`RaceStageCity*`、`RaceStageDesert*`、`RaceStageHarbor*`，漂移广场在 `RaceStageKitPad.swift`，材质库由 `RaceGraphs` 在首页后台提前加载，天空、雾和调色在各自的 `RaceAtmosphere`。车是 `RaceVehicleModel`，展厅是 `RaceShowroom`，跟车镜头是 `RaceChaseCamera` 和 `RaceCameraRig`，胎烟、胎印、火花、灯光和尾焰是 `RaceEffects*`。

每帧画完后由 `RacePostProcess` 用计算着色器再处理一遍：环境光遮蔽、湿地反射、动态模糊、泛光、阳光光束、雾和调色，着色器源码在 `RaceRenderShaders.swift`，启动时编译。画质分 0 到 4 五档，`RaceRenderBudget` 按芯片定起始档，再按显卡耗时、机身温度和低电量模式自动升降。模拟器不自动升降，固定为第 4 档，可用 `-raceQuality 0` 到 `-raceQuality 4` 指定，这个参数在真机上无效。

模拟器不会把深度图交给后期处理，`RaceRenderSimulator.swift` 会在 Debug 模拟器里截留一份补上。真机和 Release 都不含这段代码。

## 声音

声音由 `FeedbackController`（`RaceFeedback.swift`）统一管理。`RaceSoundModel` 按车速、挡位、油门、侧滑、贴墙和附近对手算出每种声音该多响，`RaceSoundMixer` 实时混音，`RaceSoundOutput` 负责播放和音频会话。发动机声为四缸、六缸、八缸、十缸四套合成音色，每套按七个转速、收油和给油两种状态衔接。风声、路噪、路肩、擦墙、氮气和大部分提示音也是合成的，只有按钮声、重撞击、氮气点火和胎叫来自 CC0 录音。音效为 `iOS/Resources/Racing` 下的单声道 44.1 kHz WAV。

背景音乐在 `FeedbackController.Music` 中按场景选择。菜单和展厅播放《Showroom Glow》，白天的竞速与闯关播放《Golden Apex》，午夜街区、漂移挑战及自由驾驶播放《Midnight Slip》，均为 44.1 kHz 双声道 AAC 循环。音效和音乐开关相互独立，震动跟随音效开关。音频会话为 `.ambient`，遵循静音开关；其他 App 正在播放音乐时不播放背景音乐。

## 素材和生成脚本

素材来源、许可及修改说明位于 `iOS/Resources/AssetCredits.txt`，也可在游戏帮助中查看。界面使用 Lucide 图标，ISC 与 MIT 许可随包保留。没有添加第三方运行库。

车辆、赛道、天空、特效图和合成音效都由 `tools` 里的脚本生成。生成脚本会直接覆盖目标文件，先输出到临时目录，看过再替换；只有 `prepare_studio_light.py` 拒绝覆盖已有文件。需要读原图的脚本，要先把原图复制进临时目录。

```sh
out="$(mktemp -d)"
blender -b --factory-startup --python-exit-code 1 --python tools/prepare_smooth_car.py -- sedan "$out/SmoothSedan.usdz"
python3 tools/prepare_studio_light.py "$out/race_studio.hdr"
python3 tools/prepare_sound_engines.py "$out"
python3 tools/prepare_sound_effects.py "$out"
python3 tools/prepare_effect_sprites.py "$out"
blender -b --factory-startup --python-exit-code 1 -P tools/check_vehicle_clearance.py -- iOS/Resources/Racing
```

- 赛道中心线：`tools/track/layout.swift` 设计，`tools/track/run.sh points` 输出控制点 `[x, y, 高度]`，贴进 `RaceTrackCatalog.swift`。高山和沙漠的地形按中心线生成，改了这两条赛道要重跑 `prepare_alpine_land.py`、`prepare_desert_canyon.py`。
- 各赛道：`prepare_coast_*`、`prepare_alpine_*`、`prepare_city_*`、`prepare_desert_*`、`prepare_harbor_*`。名字带 `sky` 的做天空，带 `graphs` 的做材质（沙漠和港口在 `surfaces`）。
- 共用：`prepare_road_surfaces.py` 做路面和地面贴图，`prepare_surface_graphs.py` 做共用材质，`prepare_stage_cards.py` 做植物和观众。沙地、混凝土和岩石由三张 CC0 照片加工，其中 `tools/sand_diff.jpg` 只供生成使用，不进安装包。
- 车身反射：天空改过之后重跑 `prepare_car_lights.py`，更新 `car_*.skybox`。
- 车库和赛事卡片图：车或赛道外观改过之后，在模拟器装好 Debug 版，用 `python3 tools/bake_cards.py <模拟器编号> iOS/Resources/Assets.xcassets/Cards` 重拍。

十五辆车的设计在 `tools/cars/designs`，共用零件在 `tools/cars`，不含任何下载的车模，文件名表在 `RaceVehicleModel.assets`。模型必须保留这些节点：

- `Body_paint` 是车漆，游戏里换色只改它；`Cabin_glass` 是玻璃。
- `BodyHeadlights`、`BodyTaillights` 是前后灯；`BodyCenterStop` 是高位刹车灯，只有刹车时点亮；`BodyReverse` 是倒车灯，只有倒车时点亮。
- 名字里有 `Exhaust` 和 `bore` 的是排气口，尾焰从那里喷出。
- `WheelFrontL/R`、`WheelRearL/R` 是四个轮子，下面的 `_tyre`、`_disc` 随轮转动，`_caliper` 卡钳固定不转。

轮胎间隙检查逐辆导入 USDZ，采样转向和悬挂位置，发现穿插会返回非零退出码。每辆车检查 108 个姿态，不能代替连续驾驶验证。更换模型后运行 `RacePresentationTests` 和 `RaceWorldQualityTests`，再用 `testShowroomPreviewsEveryCarWithoutBuying` 检查全部车型。

## 调试启动参数

只在 Debug 版有效，Release 不包含这些代码。

| 参数 | 作用 |
| --- | --- |
| `-raceScreen` | 直接打开 `home`、`garage`、`showcase`、`paint`、`upgrades`、`events`、`settings`、`guide`、`intro`、`race`、`pause`、`wrecked`、`finish` 或 `result`。下面的参数除另有说明外都要和它一起用 |
| `-raceTrack 0`–`4`，`-raceMode 0`–`3` | 赛道（海岸、高山、街区、沙漠、港口）和模式（竞速、漂移、闯关、自由驾驶） |
| `-raceVehicle 0`–`14`，`-raceCoins` | 指定车辆或金币。会解锁全部车辆并写进当前存档 |
| `-racePreview 0`–`14` | 展厅里显示的车，不改存档 |
| `-raceSkip` | 先快进多少秒，最多 240 |
| `-racePilot` | `race` 正常驾驶、`drift` 多漂移、`flat` 只踩油门、`idle` 不动；`-racePace 0.88` 调水平 |
| `-raceClean YES` | 隐藏界面 |
| `-raceCanvas 667x375` | 模拟其他屏幕尺寸，可单独用 |
| `-raceStats` | 统计比赛中多少秒的帧时间，写到 App 的 `Documents/race-stats.json`，可单独用 |
| `-raceAutopilot 0.88` | 正常进入比赛但由电脑驾驶，单独用 |
| `-unlockAllTracks` | 跳过赛道星数解锁，单独用 |

Debug 版在首页标题上连点五下，会解锁全部车辆并加 5,000 金币。

## 存档、语言和边界

旧金币、车辆、改装沿用原本地存档；旧版的最高分和最佳距离仍保留在存档里，但游戏不再显示。赛事纪录和车漆独立保存。损坏原文保留在 UserDefaults 的 `.corrupt-backup` 键及历史后缀中，便于人工恢复。

不包含账号/网络、微信 SDK、广告、内购、追踪或跨进程保存未完成的一局赛道。

应用跟随系统首选语言，提供英文和简体中文；未匹配支持语言时使用英文。界面、车辆名、帮助、隐私政策、无障碍标签与分享文案统一本地化，支持邮箱为 `yunxinzc@gmail.com`。翻译位于 `iOS/Resources/en.lproj` 和 `zh-Hans.lproj`，不改变存档格式。
