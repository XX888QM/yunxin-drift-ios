# 云鑫漂移 · Yunxin Drift

[中文](#中文) | [English](#english)

![五条赛道和首页 / The five circuits and the home screen](docs/images/circuits.jpg)

![十五辆车 / The fifteen cars](docs/images/cars.jpg)

## 中文

云鑫漂移是一款横屏 3D 漂移赛车游戏，运行在 iPhone 和 iPad 上。界面用 UIKit，画面用 RealityKit，全部用 Swift 编写，没有第三方运行库，也不需要联网。

源代码公开，**禁止商用**。

### 游戏内容

- **五条赛道**：落日海岸、高山公路、午夜街区、沙漠峡谷、港口码头。拿星解锁。
- **四种玩法**：两圈四车竞速、90 秒漂移挑战、限时闯关、不计时的自由驾驶。
- **十五辆车**：轿车、跑车、SUV、性能车，都是原创设计，十六种车漆可以随时换。
- **成长**：跑比赛赚金币，买车、改装操控、引擎和车身。没有充值和广告。
- **驾驶**：按住漂移甩尾入弯，边漂边攒氮气，直道上放氮气。撞墙掉车况，撞坏了可以花金币修一次。
- **语言**：简体中文和英文，跟随系统。

### 操作

| 操作 | 触屏 | 键盘 |
| --- | --- | --- |
| 转向 | 左右按键或滑杆 | A / D 或左右方向键 |
| 油门 | 默认自动，可改手动踏板 | W 或上方向键 |
| 刹车、低速倒车 | 宽踏板 | S 或下方向键 |
| 漂移 | 漂移按钮 | 空格 |
| 氮气 | 氮气按钮 | N |
| 暂停 | 右上角按钮 | Esc |

设置里可以调转向灵敏度，也可以换成左手布局。

### 运行

需要 macOS、Xcode 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)，设备要求 iOS 18.0 或更高。

```sh
xcodegen generate
open YunxinDrift.xcodeproj
```

选一个 iPhone 模拟器直接运行。装到自己的手机上时，请在 Xcode 里换成你自己的开发团队和 Bundle ID。

背景音乐没有放进仓库，所以从源码编译出来的版本没有音乐，其他声音和玩法都不受影响。想加音乐，把自己的三个文件命名为 `music-menu.m4a`、`music-race-a.m4a`、`music-race-b.m4a`，放进 `iOS/Resources/Racing`，再运行一次 `xcodegen generate`。

### 目录

| 位置 | 内容 |
| --- | --- |
| `iOS/Sources` | 游戏源码 |
| `iOS/Resources` | 车辆模型、赛道贴图、音效、图标和中英文文案 |
| `iOS/Tests`、`iOS/UITests` | 单元测试和界面测试 |
| `tools` | 生成车辆、赛道、天空和音效的脚本，以及不开画面的比赛模拟 |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | 规则数值、画面、声音、素材生成和调试参数的详细说明 |

### 许可

Required Notice: Copyright (c) 2026 XX888QM (https://github.com/XX888QM/yunxin-drift-ios)

代码和原创素材按 [PolyForm Noncommercial License 1.0.0](LICENSE) 授权：可以在非商业用途下使用、修改和分享，分享时要带上许可证和上面这行声明。**不能**用来卖钱、放广告、接内购，也不能换个名字上架赚钱。

- 第三方图标、贴图和音效按各自的许可使用，清单见 [AssetCredits.txt](iOS/Resources/AssetCredits.txt)。
- “云鑫漂移”“Yunxin Drift”的名称和应用图标不在授权范围内。发布自己的版本请换名字、图标和 Bundle ID。

## English

Yunxin Drift is a landscape 3D drift racing game for iPhone and iPad. It is written entirely in Swift, with UIKit for the interface and RealityKit for the picture. It has no third-party runtime libraries and plays offline.

The source code is public. **Commercial use is not allowed.**

### What is in the game

- **Five circuits**: Sunset Coast, Alpine Pass, Midnight District, Desert Canyon and Harbor Docks. Earn stars to unlock them.
- **Four modes**: a two-lap race against three rivals, a 90-second drift challenge, a checkpoint rush, and untimed free drive.
- **Fifteen cars**: sedans, sports cars, SUVs and performance cars, all original designs, with sixteen paints you can change at any time.
- **Progress**: win coins in events, buy cars and upgrade handling, engine and armor. There are no purchases and no ads.
- **Driving**: hold drift to swing into a bend, fill the nitro while you slide, and spend it on the straights. Hitting the rail damages the car, and a wreck can be repaired once for coins.
- **Languages**: Simplified Chinese and English, following the system language.

### Controls

| Action | Touch | Keyboard |
| --- | --- | --- |
| Steer | Left and right buttons, or a slider | A / D or left and right arrows |
| Throttle | Automatic by default, or a manual pedal | W or up arrow |
| Brake, slow reverse | Wide pedal | S or down arrow |
| Drift | Drift button | Space |
| Nitro | Nitro button | N |
| Pause | Button at the top right | Esc |

Steering sensitivity and a left-handed layout are in Settings.

### Build and run

You need macOS, Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The game requires iOS 18.0 or later.

```sh
xcodegen generate
open YunxinDrift.xcodeproj
```

Choose an iPhone simulator and run. To install it on your own device, set your own development team and bundle ID in Xcode.

The background music is not in this repository, so a build from source plays without music. All other sounds and the gameplay are unaffected. To add your own, name three files `music-menu.m4a`, `music-race-a.m4a` and `music-race-b.m4a`, put them in `iOS/Resources/Racing`, and run `xcodegen generate` again.

### Layout

| Path | Contents |
| --- | --- |
| `iOS/Sources` | Game source |
| `iOS/Resources` | Car models, circuit textures, sound effects, icons and texts in both languages |
| `iOS/Tests`, `iOS/UITests` | Unit and interface tests |
| `tools` | Scripts that generate the cars, circuits, skies and sounds, and headless race simulations |
| [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) | Rules, rendering, sound, asset generation and debug options in detail (in Chinese) |

### License

Required Notice: Copyright (c) 2026 XX888QM (https://github.com/XX888QM/yunxin-drift-ios)

The code and original assets are licensed under the [PolyForm Noncommercial License 1.0.0](LICENSE). You may use, change and share them for noncommercial purposes, and copies must include the license and the notice above. You may **not** sell the game, run ads or in-app purchases in it, or publish a renamed version for profit.

- Third-party icons, textures and sounds keep their own licenses, listed in [AssetCredits.txt](iOS/Resources/AssetCredits.txt).
- The names "云鑫漂移" and "Yunxin Drift" and the app icon are not covered by the license. If you publish your own version, use your own name, icon and bundle ID.
