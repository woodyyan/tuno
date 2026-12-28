# 音芽 Nootie · iOS

帮唱歌跑调的人把音准练回来。每天 5 分钟，用即时音高反馈做「听 → 静默 → 独立唱 → 回放对比」的闭环训练。

网页版 [Intune](../intune) 的原生 SwiftUI 版本。训练方法和评分算法跟网页版 1:1 对应，界面按 iOS 重新设计（原型：intune/design/ios-prototype-v1.html）。

纯本地应用：不注册、不联网，练习数据和录音只留在这台手机上。

**品牌**：中文名「音芽」，英文名「Nootie」。标识是一把分叉的调音叉，中间一颗暖橙圆点（图标原图：暖米白纸底 + 炭黑叉身 + 橙点）。旧英文名 Tuno 只保留在仓库 / 工程 / Bundle ID（`com.woodystudio.tuno`）里，用户可见的文字全部已改为 Nootie。

## 环境要求

| 项 | 要求 |
| --- | --- |
| 系统 | iOS 18.0+，仅 iPhone（含 iPhone Duo 折叠屏） |
| 开发 | Xcode 16+（工程格式 objectVersion 77，文件夹自动同步） |
| 语言 | Swift 5 语言模式 · SwiftUI · Swift Charts · AVFoundation |
| 第三方依赖 | 无 |

## 快速开始

~~~bash
open Tuno.xcodeproj                      # Signing & Capabilities 里选自己的 Team
# 选真机运行（模拟器没有真实麦克风，只能看界面）

cd Packages/TunoKit && swift test        # 算法回归测试，macOS 上直接跑，约 1 秒
~~~

命令行编译检查（不签名）：

~~~bash
xcodebuild -project Tuno.xcodeproj -scheme Tuno -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
~~~

Bundle ID：`com.woodystudio.tuno`。

## 项目结构

~~~
Tuno.xcodeproj
Tuno/                         App（SwiftUI），文件夹与工程自动同步，新增文件不用改工程
  App/                        入口、AppModel（全局状态）、ProgressStore（JSON 持久化）
  Audio/                      AudioService（会话 + 双引擎）、ToneSynth（合成钢琴）、
                              CaptureProcessor（tap 线程切帧 + 录音）、PitchEngine（主线程侧）
  Design/                     色板 / 按钮、品牌标识（BrandMark）、音高泳道、节奏时间轴、迷你键盘
  Features/
    Onboarding/               欢迎页 → 麦克风授权 → 校准
    Calibration/              音域校准（引导 + 设置共用）
    Today/                    Tab 1 今日：音准分、今日目标环、一键继续、练习路径
    Practice/                 单关闭环：PracticeSession（流程状态机）+ 四个阶段页 + 结果页
    Discrimination/           听辨训练 5 题
    Unlock/                   解锁庆祝 Sheet
    Progress/                 Tab 2 进步：指标、14 天趋势、偏差分布、薄弱点加练、最近练习
    Settings/                 Tab 3 设置
  Services/                   触感反馈、每日提醒
  Assets.xcassets             App 图标（用户提供的原图，1024 PNG）、强调色
Packages/TunoKit/             纯 Swift 算法包，不依赖 UIKit，可在 macOS 上单测
  Sources/TunoKit/            Music · Yin · PitchStream · Scoring · Curriculum · Songs ·
                              ProgressLogic · Trend · Trail · Feedback · Models
  Tests/TunoKitTests/         39 个用例：网页版 verify.ts 全部算法用例 + iOS 新增逻辑（引导、琴键单位等）
scripts/make-icon.swift       同几何的纯矢量图标重绘（换配色 / 尺寸时用；线上一份是原图）
~~~

分层原则：**TunoKit 只放可测试的纯逻辑**（检测、评分、出题、进度规则），App 层只做音频 I/O 和界面。改算法先改 TunoKit 并补测试。

## 网页版 → iOS 对照

| 模块 | 网页版 | iOS |
| --- | --- | --- |
| 音高检测 | YIN，AnalyserNode，60 ms 一帧 | 同一 YIN（差分用 vDSP 加速），AVAudioEngine tap，**30 ms 一帧**，帧时间戳精确到采样点 |
| 评分 | 命中 60 + 稳定 20 + 起音 20 | 1:1 移植，连取整都按 JS `Math.round` 处理 |
| 出题 / 曲库 / 难度 / 解锁 | curriculum.ts / songs.ts / storage.ts | 1:1 移植（TunoKit） |
| 标准音 | Tone.js 三角波 | AVAudioSourceNode 加法合成钢琴音（不需要音色文件） |
| 录音回放 | MediaRecorder | tap 直接写 CAF 临时文件 |
| 存储 | localStorage | Application Support/Tuno/progress.json，**字段与网页版完全一致**，导出 JSON 两边通用 |
| 麦克风诊断 | HTTPS 红条、静音键提示、听筒降级规避 | 不需要：会话固定 playAndRecord + defaultToSpeaker，只保留「权限被拒 → 去设置」 |

### 有意改动的地方

1. **导航**：3 个 Tab（今日 / 进步 / 设置），练习全屏打开；首页「继续」一键直达听标准音，去掉介绍页。
2. **校准移出关卡路径**：放到首次引导和设置；首页路径只放 5 个训练阶段，解锁规则不变（上一阶 ≥ 4 次且近 3 次平均 ≥ 72 分）。
3. **竖向音高泳道**：横向标尺 + 轨迹合成一张图，中线 = 目标音，绿带 = 容差，高就是上。
4. **v1 新增 4 项**：每日提醒（本地通知）、触感反馈（倒数 / 进绿带 / 对错）、解锁庆祝 Sheet、薄弱音程专项加练。
5. **音程名改正**：网页版把半音数写成「5 度」，iOS 改成乐理音程名（例如 7 个半音 = 纯五度）。
6. **没听到声音不计成绩**：网页版会记一个 0 分，拖低难度和统计；iOS 跳过记录并提示重唱。
7. **听辨不计入偏差统计**：听辨没有音分偏差，网页版会把它算成「很准」，iOS 排除。
8. **今日关数 / 连续天数跨天归零**：网页版跨天后仍显示旧数字，直到下次练习。
9. **麦克风只在唱的时候开**：采集用独立引擎，唱完就拆，状态栏橙点只在录音时出现。
10. **引导从听辨开始**：首页「继续」= 路径上第一个已解锁、还没过关的阶段（过关 = 解锁标准：≥ 4 次且近 3 次平均 ≥ 72 分）。长音模唱一开始就开放，可以直接点进去。路径节点分 4 种：当前（紫）/ 已过关（✓ + 均分）/ 已解锁未过关（空心序号）/ 锁定（🔒 + 进度）。
11. **偏差默认用「琴键」**：钢琴上相邻两个键（含黑键）= 1 个键 = 100¢，按 ¼ 键取整，配「很准 / 有点飘 / 明显跑调」。音程也写成「往上跳 7 个琴键」。设置 → 显示 → 「显示专业单位（音分）」可切回音分和乐理音程名。只影响显示，存储、导出、评分仍然是音分（换算规则见 TunoKit/Units.swift）。

## iPhone Duo（折叠屏）适配

- 不依赖机型判断，按**可用宽度**切换布局：宽度 ≥ 640 pt（展开内屏、横屏、分屏较宽一侧）时，今日 / 进步 / 练习 / 结果页切成双栏，内容最大宽度 980 pt；折叠外屏和普通 iPhone 走单栏。
- TabView 用 `.sidebarAdaptable`，宽屏自动切成侧边栏样式。
- 支持竖屏 + 左右横屏，不声明 `UIRequiresFullScreen`，可以分屏并排。
- 练习状态由 `PracticeSession` 持有，展开或折叠导致的尺寸变化不打断正在进行的一关。

## 音频设计要点

- 会话固定为 `playAndRecord` + `defaultToSpeaker` + `allowBluetoothA2DP`：标准音走扬声器、不受静音键影响；蓝牙耳机走 A2DP 高音质，麦克风用机身麦。
- 播放引擎常驻；采集引擎只在「静默 → 唱」阶段建立，用完即拆。
- 所有 AVAudioSession / AVAudioEngine 调用都在 AudioService 的专用串行队列上执行，不占主线程（setCategory / setActive / engine.start 会同步等系统音频服务，放主线程会卡 UI）。
- 来电等中断结束、媒体服务重置、路由变化时自动恢复引擎；采集中切换耳机会按新格式重建 tap。
- 实时线程（合成器渲染）只用 `os_unfair_lock` 和预分配数组，不做内存分配和文件 I/O。

## 数据与隐私

- 练习进度：`Application Support/Tuno/progress.json`（文件保护级别 complete）。
- 录音：临时目录，下一次录音时覆盖，系统可随时清理。
- 设置：UserDefaults。
- 「进步」右上角的分享按钮把最近的数据报表渲染成一张图片（1125×1680 px PNG），走系统分享面板，可存相册；不含录音和个人信息。
- 「设置 → 导出练习数据」导出 JSON，格式与网页版一致。

## 品牌与图标

- 标识 `BrandMark`（`Tuno/Design/BrandMark.swift`）：分叉音叉 + 橙点，纯矢量绘制，按 425 × 562 外框等比缩放；色板里 `Palette.markInk / markDot / iconPaper` 对应炭黑 / 暖橙 / 暖米白。
- 设置里「重新设计图标」时，可直接替换 `Tuno/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`（1024 × 1024 PNG，无透明通道），或运行：

~~~bash
swift scripts/make-icon.swift Tuno/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
~~~

## 后续计划

- v1.1：主屏小组件（今日 2/3 + 连续天数）、深色模式、iCloud 同步
- 导入网页版 JSON
- 真钢琴采样音色（AVAudioUnitSampler + SoundFont）
- 自定义曲目：哼一句，自动提取音符作为练习目标