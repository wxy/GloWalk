<p align="center">
  <img src="assets/readme/hero.svg" alt="GloWalk — 随行路灯 · Path of Light" width="100%" />
</p>

<p align="center">
  <img src="assets/readme/icon-rounded.png" width="96" height="96" alt="GloWalk Icon">&nbsp;<a href="https://apps.apple.com/us/app/glowalk-path-of-light/id6794170791"><img src="assets/readme/download-button-appstore.svg" width="420" height="96" alt="Download on the App Store · 下载"></a>
</p>

<p align="center"><code>SWIFT · SWIFTUI · HEALTHKIT · CORE LOCATION · IOS 15.0+</code></p>

> A smart flashlight that reads the night.
> 会读懂夜晚的智能手电筒。

**GloWalk** is an iOS night-walking flashlight that adapts its brightness in real time to your surroundings — camera feedback, with a factor model as fallback. Record your path as a golden constellation trail and weave it into a shareable poster when you arrive.

> **随行路灯** 是一款为夜间步行设计的智能手电筒。它根据摄像头反馈实时调整亮度，并在反馈不可用时使用因素模型。把你的步行记录成一条金色星座轨迹，到达后生成一张可分享的夜路海报。

---

<p align="center">
  <img src="assets/readme/section-features.svg" alt="Features · 功能" width="100%" />
</p>

- **Adaptive Walking Light** — Rear-camera feedback controls the torch where available, with a factor model as fallback. Manual adjustments remain in your control.

    > **随行自适应照明** — 后摄反馈可用时由闭环控制，否则使用因素模型；手动调光由你掌握。
- **Apple Health Sync** — With your permission, completed walks are written to the Health app as full workout records: steps, distance, and active duration. GloWalk only looks up data it wrote when you ask to delete the matching Health records. Health data stays on your device.

    > **Apple 健康同步** — 经你授权后，完成的步行会以完整运动记录（步数、距离和有效时长）写入「健康」App；在你选择删除对应的健康记录时，应用只查询自身写入的数据。健康数据不出设备
- **Drag-to-Adjust Brightness** — Drag the glow circle up or down through ten discrete levels and release to keep it, or drag all the way down to the brightness bars to turn the torch fully off.

    > **拖动调光** — 拖动中央光晕在十档亮度间调节，松手停留在所选档位；拖到最下方亮度条可完全关闭手电
- **Constellation Path Recording** — GPS walking paths are rendered as golden bezier trails with footprint markers. Occasionally, a nocturnal animal silhouette appears.

    > **星座路径记录** — GPS 步行路径以金色贝塞尔曲线呈现，起终点有脚印标记，偶尔出现夜行动物剪影彩蛋
- **Night Walk Posters** — When your walk ends, GloWalk generates a poster with your path, the night's moon phase, and a poetic tagline. Share it or save it to your photo library.

    > **夜路海报** — 步行结束后自动生成海报，包含路径轨迹、当晚月相照片和诗意格言，可分享或保存
- **Night Imprints** — Revisit the walk-specific lines that have appeared on your posters, including when each was first found and how often it returned.

    > **夜行印记** — 回看曾在海报中出现的夜行纪念语，以及它们首次出现的时间和累计次数
- **Dark Interface** — Every pixel is designed for night use. Amber-on-black HUD, no white flashes.

    > **深色界面** — 每一像素都为夜间设计，琥珀金配色
- **11 Languages** — English, 简体中文, 繁體中文, 日本語, 한국어, Français, Deutsch, Español, Português, Italiano, Русский. Each language renders in its matching open-source handwriting font (LXGW WenKai, Klee One, LXGW WenKai KR — all SIL OFL). Switch languages at runtime.

    > **十一语言** — 中、英、繁、日、韩、法、德、西、葡、意、俄共 11 种语言，运行时即可切换；每种语言配对应的开源手写字体（霞鹜文楷、Klee One、霞鹜文楷韩文版，均为 SIL OFL 许可）
- **Thermal-Aware** — The rear camera runs only when the adaptive loop needs it, and the torch steps down gently under heat — cooler in hand, longer on the night.

    > **更凉爽** — 后置摄像头按需启停，手电在高热时平缓降档，减少发热
- **Privacy First** — Walk data stays on-device, no account, no analytics, no tracking. Health data is only written to Apple Health with your explicit permission and never leaves your device. Your location is sent to Apple WeatherKit and Open-Meteo only for current weather.

    > **隐私优先** — 步行数据仅存本机，无需账号，无分析，无追踪；健康数据仅在你授权后写入 Apple 健康，绝不出设备；仅位置信息会发送给 Apple WeatherKit 和 Open-Meteo 获取当前天气

<p align="center">
  <img src="assets/readme/section-screens.svg" alt="Screens · 界面" width="100%" />
</p>

| Walking<br>步行 | Walk Details<br>步行详情 | Poster<br>海报 |
|--------|---------|--------|
| Light status, walk controls, and constellation trail<br>灯光状态、步行控件与星座轨迹 | Brightness, sensors, and lighting factors<br>亮度、传感器与调光因素 | Route or statistics with moon-phase artwork<br>路线或统计与月相图 |

<p align="center">
  <img src="assets/readme/section-requirements.svg" alt="Requirements · 环境要求" width="100%" />
</p>

- **iOS** 15.0+
- **iPhone** — requires rear camera and LED flash

    > **iPhone** — 需要后置摄像头和 LED 闪光灯
- **Xcode** 26+

<p align="center">
  <img src="assets/readme/section-architecture.svg" alt="Architecture · 架构" width="100%" />
</p>

```
GloWalk/
├── Models/          # MoonPhase, PathProjector, WalkSession, Tagline
├── Services/        # LightEngine, LoopGate, TorchController, TorchThermalPolicy, SensorManager,
│                    # LocationManager, WeatherService, PosterGenerator, HealthKitStore,
│                    # HealthSyncService, HealthWorkoutFactory
├── ViewModels/      # HUDViewModel
├── Views/
│   ├── HUD/         # HUDView, GlowCircleView, ConstellationPathView, MoonWeatherCardView
│   ├── Launch/      # PrivacyInformationView
│   ├── History/     # HistoryListView, HistoryPosterView
│   ├── Poster/      # ArrivalSummaryView
│   ├── Settings/    # SettingsView, PermissionsView, HelpView
│   └── Components/  # HUDButton, ShareSheet
├── Extensions/      # Color, Font, Haptic, L10n, ViewModifiers
└── Resources/       # Fonts (LXGW WenKai · Klee One · LXGW WenKai KR), Licenses (OFL),
                     # MoonPhases, Taglines.json, Localizable.xcstrings
```

<p align="center">
  <img src="assets/readme/section-brightness-engine.svg" alt="Brightness Engine · 亮度引擎" width="100%" />
</p>

```
brightness = ambient(40%) + posture(15%) + darkAdapt(15%) + moon(15%) + weather(15%)
```

This formula describes the fallback model. During rear-camera closed-loop control, factor cards show context only (—); they do not claim to explain the actual LED output.

> 以上为备用因素模型。后摄闭环控制时，卡片仅提供环境信息（—），不将模型估算显示成实际 LED 贡献。

<p align="center">
  <img src="assets/readme/section-usage.svg" alt="Usage · 使用指南" width="100%" />
</p>

| Action<br>操作 | Gesture<br>手势 |
|--------|---------|
| **Auto brightness**<br>**自动调光** | Automatic — camera + posture + dark adaptation + moon + weather<br>全自动——摄像头 + 姿态 + 暗适应 + 月相 + 天气 |
| **Manual adjust**<br>**手动调光** | Drag the glow circle up/down — ten discrete levels, release to keep the position<br>在光晕区域上下滑动，十档亮度，松手停留 |
| **Restore auto**<br>**恢复自动** | Single-tap the glow circle<br>单击光晕 |
| **Torch fully off / on**<br>**完全关灯 / 重新开灯** | Drag the glow circle down to the brightness bars (off), or drag it up (on)<br>把光晕拖到下方亮度条位置（关灯）；上拖一点即恢复 |
| **Pause / resume**<br>**暂停／继续** | Hold the glow for 0.6s; tap to resume. Locking or leaving the app also pauses.<br>长按光晕 0.6 秒暂停，轻点继续；锁屏或离开应用也会暂停。 |
| **End walk**<br>**结束步行** | Tap Stop or double-tap the glow, then confirm. Walks without a route can be saved as a statistics card.<br>轻点停止或双击光晕并确认。没有路线时可以保存统计纪念卡。 |
| **Toggle a fallback factor**<br>**切换备用因素** | In fallback automatic mode, tap a factor card; cards are informational during camera closed-loop control<br>备用自动模型生效时可点击因素卡片；摄像头闭环控制期间卡片仅作信息展示 |
| **Dismiss poster**<br>**关闭海报** | Swipe down on the poster<br>向下滑动海报 |
| **View past posters**<br>**查看历史海报** | Tap any walk in history to see its poster again<br>步行历史中点击记录，重新查看海报 |

<p align="center">
  <img src="assets/readme/section-getting-started.svg" alt="Getting Started · 快速开始" width="100%" />
</p>

```bash
git clone https://github.com/wxy/GloWalk.git
cd GloWalk
open GloWalk.xcodeproj
```

Build with Xcode 26+ targeting iOS 15.0+. Run on a physical iPhone for full sensor and camera access.

> 使用 Xcode 26+ 构建，目标 iOS 15.0+。建议在真机上运行以体验完整的传感器和摄像头功能。

<p align="center">
  <img src="assets/readme/section-privacy.svg" alt="Privacy · 隐私" width="100%" />
</p>

GloWalk opens to one walking screen. Walk Details offers camera-based lighting, route recording, and step counting. The app asks for each permission when you enable the corresponding feature. You can enable Apple Health sync and local weather in Settings.

After 12 seconds without interaction, guidance and secondary visuals fade while the light status, pause, and stop controls stay accessible. Paused intervals are excluded from records.

> 打开后直接进入同一个步行界面。在「步行详情」启用自动调光、路线或步数时，应用才申请对应权限。Apple 健康同步和当地天气可在设置中启用。
>
> 12 秒未操作后，手势提示和次要图案淡出，灯光状态、暂停和结束控件仍可用。暂停区间不计入记录。

See [PRIVACY.md](PRIVACY.md) — all walk data stays on-device; health data is only written to Apple Health with your permission and never leaves your device.

> 详见 [PRIVACY.md](PRIVACY.md)——步行数据仅存本机；健康数据仅在你授权后写入 Apple 健康，绝不出设备。

<p align="center">
  <img src="assets/readme/section-contributing.svg" alt="Contributing · 贡献" width="100%" />
</p>

Code, ideas, and docs are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md). **Development**: build with Xcode 26+ targeting iOS 15.0+, then run the test suite:

> 欢迎提交代码、想法与文档——见 [CONTRIBUTING.md](CONTRIBUTING.md)。**开发**：使用 Xcode 26+ 构建，目标 iOS 15.0+，然后运行测试套件：

```bash
xcodebuild test -project GloWalk.xcodeproj -scheme GloWalk \
  -destination 'platform=iOS Simulator,name=iPhone 17'
```

<p align="center">
  <img src="assets/readme/section-license.svg" alt="License · 许可证" width="100%" />
</p>

Apache License 2.0 — see [LICENSE](LICENSE) for details.

> Apache License 2.0——详见 [LICENSE](LICENSE)。

<p align="center">
  <img src="assets/readme/section-links.svg" alt="Links · 相关链接" width="100%" />
</p>

| [Website](https://xingyu.wang/apps/glowalk)<br>[官网](https://xingyu.wang/apps/glowalk) | [App Store](https://apps.apple.com/us/app/glowalk-path-of-light/id6794170791)<br>[App Store](https://apps.apple.com/us/app/glowalk-path-of-light/id6794170791) | [Releases](https://github.com/wxy/GloWalk/releases)<br>[发布](https://github.com/wxy/GloWalk/releases) | [Issues](https://github.com/wxy/GloWalk/issues)<br>[问题反馈](https://github.com/wxy/GloWalk/issues) |
| :---: | :---: | :---: | :---: |
