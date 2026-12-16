import SwiftUI
import Combine
import CoreMotion

/// 手动亮度拖动的纯逻辑：拖动位置从屏幕顶部（10 格 = 全亮）线性映射到
/// 下方亮度进度条位置（0 格 = 关闭闪光灯），一格一档。
enum BrightnessDrag {
    static func segment(brightness: Double) -> Int {
        min(max(Int((brightness * 10).rounded()), 0), 10)
    }

    static func level(segment: Int) -> Double {
        Double(min(max(segment, 0), 10)) / 10
    }

    /// 图标偏移量 → 档位（0–10），超出范围钳制。
    static func segment(forOffset offset: CGFloat,
                        topOffset: CGFloat, bottomOffset: CGFloat) -> Int {
        let span = max(bottomOffset - topOffset, 1)
        let t = min(max((bottomOffset - offset) / span, 0), 1)
        return Int((t * 10).rounded())
    }

    /// 档位对应的图标停靠位置（顶部=全亮，底部=关闭）。
    static func slotY(segment: Int, topY: CGFloat, bottomY: CGFloat) -> CGFloat {
        let s = min(max(segment, 0), 10)
        return topY + (CGFloat(10 - s) / 10.0) * (bottomY - topY)
    }
}

/// 中央图标槽位（静止位置）的全局 frame。
private struct GlowSlotFrameKey: PreferenceKey {
    static var defaultValue: CGRect? = nil
    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        if let next = nextValue() { value = next }
    }
}

/// 右上角控制按钮行的全局下缘 y（拖动上界）。
private struct TopControlsMaxYKey: PreferenceKey {
    static var defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        if let next = nextValue() { value = next }
    }
}

/// 下方亮度进度条的全局 y（拖动区间下界，拖到这里 = 关闭闪光灯）。
private struct BarsMinYKey: PreferenceKey {
    static var defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
        if let next = nextValue() { value = next }
    }
}

struct HUDView: View {
    /// Owned by ContentView so the walk survives navigating to History.
    @ObservedObject var viewModel: HUDViewModel
    let goToHistory: () -> Void

    /// Moon phase decoration only appears at night (18:00–05:59).
    private var isNightTime: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 18 || hour < 6
    }

    @ViewBuilder
    private var topNoticeBar: some View {
        if viewModel.occlusionNoticeVisible {
            noticeRow(icon: "exclamationmark.triangle.fill", text: L10n.hudOccluded)
        } else if viewModel.isThermalNoticeVisible {
            noticeRow(icon: "thermometer.medium", text: L10n.hudThermalNotice)
        } else if viewModel.isDaylight {
            noticeRow(icon: "sun.max.fill", text: L10n.hudDaylight)
        }
    }

    private func noticeRow(icon: String, text: LocalizedStringKey) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.gloBody(11))
            Text(text).font(.gloBody(11))
        }
        .foregroundColor(.gloGold)
        .padding(.vertical, 5).padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.gloGold.opacity(0.1)))
    }

    /// Poster-style celestial backdrop: the same giant moon/sun disc peeking
    /// into the top-left corner (radius 0.8× the HUD width, only the lower-right
    /// arc visible), so the HUD matches the poster's proportions. No weather
    /// badge — the bottom factor row already shows the weather condition and
    /// the bottom bar shows the provider.
    private var celestialBackdrop: some View {
        GeometryReader { geo in
            let radius = geo.size.width * CelestialGeometry.radiusFactor
            let center = CGPoint(
                x: radius * CelestialGeometry.centerXFactor,
                y: radius * CelestialGeometry.centerYFactor)
            Group {
                if isNightTime {
                    if let moonImg = UIImage(named: "\(viewModel.currentMoonPhaseName).jpg") {
                        Image(uiImage: moonImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: radius * 2, height: radius * 2)
                            .clipShape(Circle())
                            .opacity(0.45)
                    } else {
                        Image(systemName: "moon.fill")
                            .font(.system(size: radius * 0.55))
                            .foregroundColor(.gloGold.opacity(0.4))
                    }
                } else {
                    if let sunImg = UIImage(named: "sun.jpg") {
                        Image(uiImage: sunImg)
                            .resizable()
                            .scaledToFill()
                            .frame(width: radius * 2, height: radius * 2)
                            .clipShape(Circle())
                            .opacity(0.45)
                    } else {
                        Image(systemName: "sun.max.fill")
                            .font(.system(size: radius * 0.55))
                            .foregroundColor(.gloGold.opacity(0.4))
                    }
                }
            }
            .position(center)
        }
        .allowsHitTesting(false)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var showEndConfirmation = false
    @State private var lastInteraction = Date()
    @State private var isQuiet = false
    @State private var holdStartedAt: Date?
    private let pauseHoldDuration = 0.6
    private let pauseProgressDelay = 0.15
    private let glowDragThreshold: CGFloat = 8
    private let idleTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private func wakeControls() {
        lastInteraction = Date()
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isQuiet = false }
    }

    private func confirmEnd() {
        wakeControls()
        showEndConfirmation = true
    }

    private func finishWalk(save: Bool) {
        if save {
            showSaveError = !viewModel.endWalkAndNotify()
        } else if viewModel.discardWalk() {
            goToHistory()
        } else {
            showSaveError = true
        }
    }

    private var isManual: Bool { viewModel.lightEngine.isManual }
    /// 状态感知手势提示：暂停 → 轻点继续；手动亮度 → 轻点恢复自动；
    /// 自动亮度 → 拖动调亮。每个状态只列出当下真正可用的手势，
    /// 与光晕上的继续图标职责互补（图标给状态，这行给下一步操作）。
    private var walkHintKey: LocalizedStringKey {
        if viewModel.isPaused { return LocalizedStringKey("walk.paused") }
        return LocalizedStringKey(isManual ? "walk.holdHintManual" : "walk.holdHint")
    }
    @State private var showSettings = false
    @State private var showDetails = false
    @State private var showSaveError = false
    @State private var sliderBrightness = 0.0
    /// 拖动时中心图标的垂直跟随偏移；松手后停留在所选亮度档位。
    @State private var dragOffset: CGFloat = 0
    /// 当前是否正在拖动（用于在开始瞬间锚定图标的起始中心）。
    @State private var isDragging = false
    /// 本次拖动开始时图标中心的全局 y。
    @State private var dragStartCenterY: CGFloat = 0
    /// 中央图标槽位（静止位置）的全局 frame。
    @State private var glowSlotFrame: CGRect?
    /// 右上角控制按钮行的全局下缘 y（拖动上界）。
    @State private var topControlsMaxY: CGFloat?
    /// 下方亮度进度条位置的全局 y（拖到这里 = 关闭闪光灯）。
    @State private var barsY: CGFloat?
    /// 图标半径的一半（90pt 图标 → 45pt），把"边缘不越界"换算成"中心限制"。
    private let iconHalfHeight: CGFloat = 45

    var body: some View {
        ZStack {
            Color.gloBlack.ignoresSafeArea()
            celestialBackdrop

            VStack(spacing: 8) {
                VStack(spacing: 4) {
                    controls
                    VStack(spacing: 3) {
                        Text(LocalizedStringKey(viewModel.isPaused ? "walk.statePaused" : "walk.recording"))
                        Text(torchStatus)
                    }
                    .font(.footnote)
                    .foregroundColor(.gloGold)
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .combine)
                    topNoticeBar
                }
                .padding(.horizontal, 16)
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: TopControlsMaxYKey.self,
                                               value: geo.frame(in: .global).maxY)
                    }
                }

                Spacer(minLength: 0)
                centralGlow
                if !textSize.isAccessibilitySize {
                    Text(walkHintKey)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .foregroundColor(.gloGold.opacity(0.9))
                        .padding(.horizontal, 16)
                        .opacity(isQuiet ? 0 : 1)
                        .accessibilityHidden(isQuiet)
                    if viewModel.pathPoints.count >= 2 {
                        ConstellationPathView(
                            points: viewModel.pathPoints,
                            isActive: viewModel.isActive && !viewModel.isPaused && !isQuiet,
                            stepCount: viewModel.stepCount
                        )
                        .frame(height: 105)
                        .padding(.horizontal, 32)
                        .opacity(isQuiet ? 0 : 0.7)
                    }
                }
                Spacer(minLength: 0)

                brightnessProgressLines
                    .opacity(isQuiet ? 0 : 1)
                    .accessibilityHidden(true)

                Button {
                    wakeControls()
                    sliderBrightness = viewModel.lightEngine.targetBrightness
                    showDetails = true
                } label: {
                    Label("walk.details", systemImage: "slider.horizontal.3")
                        .frame(minHeight: 44)
                }
                .foregroundColor(.gloGold)
            }
        }
        .gloWalkHUD()
        .onPreferenceChange(GlowSlotFrameKey.self) { glowSlotFrame = $0 }
        .onPreferenceChange(TopControlsMaxYKey.self) { topControlsMaxY = $0 }
        .onPreferenceChange(BarsMinYKey.self) { barsY = $0 }
        .onAppear { viewModel.startWalk() }
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in wakeControls() })
        .onReceive(idleTimer) { now in
            let quiet = !voiceOverEnabled && !viewModel.isPaused
                && !isDragging && holdStartedAt == nil && !showSettings && !showDetails && !showEndConfirmation
                && now.timeIntervalSince(lastInteraction) >= 12
            if quiet != isQuiet {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.8)) { isQuiet = quiet }
            }
        }
        .onChange(of: viewModel.isPaused) { _ in wakeControls() }
        .confirmationDialog("walk.endTitle", isPresented: $showEndConfirmation, titleVisibility: .visible) {
            if viewModel.canSaveWalk {
                Button("walk.endSave") { finishWalk(save: true) }
            } else {
                if viewModel.canSaveDuration {
                    Button("walk.saveDuration") { finishWalk(save: true) }
                }
                Button("walk.endDiscard", role: .destructive) { finishWalk(save: false) }
            }
            Button("walk.keepWalking", role: .cancel) { wakeControls() }
        } message: {
            if viewModel.hasRoute && viewModel.canSaveWalk {
                Text("walk.endMessage")
            } else {
                Text("walk.statsOnly")
            }
        }
        .alert("walk.saveFailed", isPresented: $showSaveError) {
            Button(L10n.settingsDone, role: .cancel) {}
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showDetails) { walkDetails }
        .fullScreenCover(isPresented: $viewModel.showArrivalSummary) {
            ArrivalSummaryView(viewModel: viewModel, onComplete: goToHistory)
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            Button {
                wakeControls()
                if viewModel.isPaused { viewModel.resumeWalk() } else { viewModel.pauseWalk() }
            } label: {
                Image(systemName: viewModel.isPaused ? "play.fill" : "pause.fill")
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(LocalizedStringKey(viewModel.isPaused ? "walk.resume" : "walk.pause")))
            Button(action: confirmEnd) {
                Image(systemName: "stop.fill").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text("walk.end"))
            Button(action: goToHistory) {
                Image(systemName: "clock.arrow.circlepath").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(L10n.historyTitle))
            Button { showSettings = true } label: {
                Image(systemName: "gearshape").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(Text(L10n.settingsTitle))
        }
        .font(.system(size: 18))
        .foregroundColor(.gloGold)
    }

    private var torchStatus: LocalizedStringKey {
        guard let level = viewModel.torchLevel else { return LocalizedStringKey("walk.lightUnavailable") }
        return LocalizedStringKey(level > 0 ? "walk.lightOn" : "walk.lightOff")
    }

    private var walkDetails: some View {
        NavigationView {
            Form {
                Section {
                    Slider(value: $sliderBrightness, in: 0...1, step: 0.1)
                        .accessibilityLabel(Text("walk.brightness"))
                        .accessibilityValue(Text(sliderBrightness, format: .percent))
                        .onChange(of: sliderBrightness) { level in
                            viewModel.setManualBrightness(level)
                            if let frame = glowSlotFrame, let top = topControlsMaxY, let bottom = barsY {
                                dragOffset = BrightnessDrag.slotY(
                                    segment: BrightnessDrag.segment(brightness: level),
                                    topY: top + iconHalfHeight, bottomY: bottom - iconHalfHeight
                                ) - frame.midY
                            }
                        }
                    if isManual {
                        Button("walk.restoreAuto") {
                            viewModel.resetToAutoBrightness()
                            dragOffset = 0
                        }
                    }
                } header: { Text("walk.brightness") }
                .disabled(viewModel.isPaused)

                Section {
                    let cameraStatus = viewModel.cameraAuthorization
                    if cameraStatus != .authorized {
                        Text(L10n.privacyItem1).font(.footnote)
                        Button("walk.enableAuto") {
                            if cameraStatus == .notDetermined {
                                Task { await viewModel.enableAutomaticLighting() }
                            } else { openAppSettings() }
                        }
                    }
                    let locationStatus = viewModel.locationManager.authorizationStatus
                    if !viewModel.locationManager.hasAuthorization {
                        if UserPreferences.shared.weatherEnabled { Text(L10n.privacyItem2).font(.footnote) }
                        Button("walk.enableRoute") {
                            if locationStatus == .notDetermined {
                                viewModel.locationManager.requestAuthorization()
                            } else { openAppSettings() }
                        }
                    } else if viewModel.isEstimatingDistance {
                        Text("walk.routeEstimated")
                    } else if let accuracy = viewModel.gpsAccuracyLabel {
                        Text(accuracy)
                    } else {
                        Text("walk.searchingLocation")
                    }
                    let motionStatus = viewModel.motionAuthorization
                    if CMPedometer.isStepCountingAvailable() && motionStatus != .authorized {
                        Button("walk.enableSteps") {
                            if motionStatus == .notDetermined { viewModel.enableSteps() }
                            else { openAppSettings() }
                        }
                        .disabled(viewModel.isPaused && motionStatus == .notDetermined)
                    }
                    Text("🦶 \(viewModel.stepCount)\(L10n.hudUnitSteps)")
                    Text(viewModel.elapsedDistance)
                    Text("⏱ \(viewModel.elapsedMinutes)\(L10n.hudUnitMinutes)")
                    if viewModel.batteryPercentage >= 0 {
                        Text("🔋 \(viewModel.batteryPercentage)%")
                    }
                }
                Section {
                    topStatusRow
                    weatherServiceLabel
                }
            }
            .navigationTitle("walk.details")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(L10n.settingsDone) { showDetails = false }
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(.gloGold)
    }

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }

    // MARK: - Status Row

    /// 中央光晕：拖动调亮度，长按暂停，单击继续或恢复自动，双击结束。
    private var centralGlow: some View {
        ZStack {
            GlowCircleView(brightness: viewModel.brightness,
                          cadence: viewModel.cadence,
                          isPaused: viewModel.isPaused,
                          isDragging: isDragging,
                          isResting: isQuiet)
                .frame(height: textSize.isAccessibilitySize ? 160 : 240)
                .overlay {
                    GlowPressArea(
                        holdDuration: pauseHoldDuration,
                        movementLimit: glowDragThreshold,
                        onPressingChanged: { pressing in
                            holdStartedAt = pressing ? Date() : nil
                        },
                        onHold: {
                            guard !viewModel.isPaused, !isDragging else { return }
                            viewModel.pauseWalk()
                            Haptic.light()
                        },
                        onSingleTap: {
                            wakeControls()
                            if viewModel.isPaused {
                                viewModel.resumeWalk()
                                Haptic.light()
                            } else if isManual {
                                viewModel.resetToAutoBrightness()
                                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { dragOffset = 0 }
                                Haptic.light()
                            }
                        },
                        onDoubleTap: confirmEnd
                    )
                    .accessibilityHidden(true)
                }
                .offset(y: dragOffset)
                .overlay {
                    if let holdStartedAt, !viewModel.isPaused, !isDragging {
                        TimelineView(.animation) { context in
                            let elapsed = context.date.timeIntervalSince(holdStartedAt)
                            let progress = (elapsed - pauseProgressDelay) / (pauseHoldDuration - pauseProgressDelay)
                            let trim = reduceMotion ? (progress > 0 ? 1.0 : 0.0) : min(max(progress, 0), 1)
                            Circle().trim(from: 0, to: trim)
                                .stroke(Color.gloGold.opacity(0.8), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .frame(width: 104, height: 104)
                                .rotationEffect(.degrees(-90))
                        }
                        .offset(y: dragOffset)
                        .allowsHitTesting(false)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("walk.light"))
                .accessibilityValue(Text(walkHintKey))
                .accessibilityAction(named: Text("walk.pause")) { viewModel.pauseWalk() }
                .accessibilityAction(named: Text("walk.resume")) { viewModel.resumeWalk() }
                .accessibilityAction(named: Text("walk.end")) { confirmEnd() }

        }
        .gesture(
            DragGesture(minimumDistance: glowDragThreshold)
                .onChanged { v in
                    guard !viewModel.isPaused else { return }
                    wakeControls()
                    let slotFrame = glowSlotFrame
                        ?? CGRect(x: 0, y: UIScreen.main.bounds.midY - 120,
                                  width: 240, height: 240)
                    let glowCenter = slotFrame.midY
                    let topBound = (topControlsMaxY ?? slotFrame.minY) + iconHalfHeight
                    let bottomBound = (barsY ?? UIScreen.main.bounds.height * 0.82) - iconHalfHeight
                    if !isDragging {
                        isDragging = true
                        dragStartCenterY = glowCenter + dragOffset
                        if !isManual { Haptic.light() }
                    }
                    // 手指全局 y = 拖动起点图标中心 + 手指位移
                    // （手势绑定在静止槽位上，坐标不会随图标移动而漂移）。
                    let fingerY = dragStartCenterY + v.translation.height
                    // 图标先跟随手指，再按 [按钮行下缘, 亮度条] 钳制：
                    // 上界 = 右上角按钮下缘 + 半图标，下界 = 亮度条 − 半图标。
                    dragOffset = min(max(fingerY - glowCenter,
                                         topBound - glowCenter),
                                     bottomBound - glowCenter)
                    // 亮度由图标当前位置决定，保证图标位置与亮度始终一致。
                    let segment = BrightnessDrag.segment(forOffset: dragOffset,
                                                         topOffset: topBound - glowCenter,
                                                         bottomOffset: bottomBound - glowCenter)
                    let newLevel = BrightnessDrag.level(segment: segment)
                    if !isManual || abs(newLevel - viewModel.lightEngine.targetBrightness) > 0.001 {
                        viewModel.setManualBrightness(newLevel)
                        Haptic.selection()
                    }
                }
                .onEnded { _ in
                    isDragging = false
                    guard !viewModel.isPaused else { return }
                    let slotFrame = glowSlotFrame
                        ?? CGRect(x: 0, y: UIScreen.main.bounds.midY - 120,
                                  width: 240, height: 240)
                    let glowCenter = slotFrame.midY
                    let topBound = (topControlsMaxY ?? slotFrame.minY) + iconHalfHeight
                    let bottomBound = (barsY ?? UIScreen.main.bounds.height * 0.82) - iconHalfHeight
                    let segment = BrightnessDrag.segment(brightness: viewModel.lightEngine.targetBrightness)
                    let slot = BrightnessDrag.slotY(segment: segment,
                                                    topY: topBound, bottomY: bottomBound)
                    // 松手停在所选档位，不再回弹。
                    withAnimation(.easeOut(duration: 0.12)) {
                        dragOffset = slot - glowCenter
                    }
                    Haptic.selection()
                }
        )
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: GlowSlotFrameKey.self,
                                       value: geo.frame(in: .global))
            }
        )
    }

    /// Two thin 10-segment progress lines: screen brightness fills left-to-right
    /// (white, ☀ at the start), torch brightness fills right-to-left (warm,
    /// 🔦 at the start). Coarse levels only — the factor row below explains the
    /// gap to 100%.
    private var brightnessProgressLines: some View {
        let manual = viewModel.lightEngine.isManual
        return VStack(spacing: 2) {
            // 屏幕亮度由环境光独立控制，手动模式不影响它，因此保持正常显示。
            progressLine(value: viewModel.screenBrightness,
                         fillColor: .white,
                         glyph: "sun.max.fill",
                         shares: viewModel.factorShares,
                         leadingToTrailing: true,
                         manual: false)
                .frame(height: 9, alignment: .bottom)
            // 手电亮度在手动模式下锁定为手动值，灰色标识手动状态。
            progressLine(value: viewModel.torchLevel ?? 0,
                         fillColor: Color.gloTorchCore,
                         glyph: "flashlight.on.fill",
                         shares: viewModel.factorShares,
                         leadingToTrailing: false,
                         manual: manual)
                .frame(height: 9, alignment: .bottom)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: BarsMinYKey.self,
                                       value: geo.frame(in: .global).minY)
            }
        )
    }

    private func progressLine(value: Double, fillColor: Color,
                              glyph: String, shares: [Double],
                              leadingToTrailing: Bool, manual: Bool) -> some View {
        let filled = min(max(Int((value * 10).rounded()), 0), 10)
        let reversed = !leadingToTrailing
        // Flowing "water" on the bar: a sine wave of brightness travels along
        // the lit segments (screen → right, torch → left) so the bar reads as a
        // living level. Deliberately no shadows — the flow comes from the
        // traveling brightness crest, keeping GPU cost low. 5 fps is enough for
        // the subtle crest motion and halves the render cost again vs 20 fps.
        return TimelineView(.animation(minimumInterval: 1.0 / 5.0, paused: isQuiet || viewModel.isPaused || reduceMotion)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate * 3.0
            HStack(spacing: 2) {
                // Same-width slots on both sides (a transparent placeholder
                // where there's no glyph) so the 10 middle segments align
                // across the two progress lines.
                glyphSlot(leadingToTrailing ? glyph : nil, color: fillColor)
                ForEach(0..<10, id: \.self) { i in
                    let lit = reversed ? i >= 10 - filled : i < filled
                    let position = reversed ? Double(9 - i) : Double(i)
                    let wave = 0.5 + 0.5 * sin(phase - position * 0.9)
                    let glow = lit ? wave : 0.0
                    Capsule()
                        .fill(segmentColor(index: i, filled: filled,
                                           fillColor: fillColor, shares: shares,
                                           reversed: reversed, manual: manual))
                        .frame(maxWidth: .infinity)
                        .frame(height: 2)
                        // The crest travels along the bar with clear contrast,
                        // so the flow reads without any glow/bloom.
                        .opacity(lit ? 0.55 + 0.45 * glow : 1.0)
                }
                glyphSlot(leadingToTrailing ? nil : glyph, color: fillColor)
            }
            .animation(.easeOut(duration: 0.25), value: filled)
        }
    }

    private func glyphSlot(_ systemName: String?, color: Color) -> some View {
        Group {
            if let systemName {
                Image(systemName: systemName)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundColor(color.opacity(0.9))
            } else {
                Color.clear
            }
        }
        .frame(width: 10)
    }

    /// Filled segments use the level color; the remaining segments are colored
    /// by whichever factor dominates their span of the deduction space (same
    /// semantics as the ring design), falling back to a dim placeholder.
    private func segmentColor(index: Int, filled: Int, fillColor: Color,
                              shares: [Double], reversed: Bool, manual: Bool) -> Color {
        if reversed ? index >= 10 - filled : index < filled {
            // 手动模式：填充段统一灰色，不显示因子配色。
            return manual ? Color.gray : fillColor
        }
        if manual {
            return Color.white.opacity(0.12)
        }
        return deductionColor(segmentIndex: index, filled: filled,
                              shares: shares, reversed: reversed)
            ?? Color.white.opacity(0.12)
    }

    private func deductionColor(segmentIndex i: Int, filled: Int,
                                shares: [Double], reversed: Bool) -> Color? {
        let total = shares.reduce(0, +)
        guard total > 0.0001, filled < 10 else { return nil }
        let dedCount = Double(10 - filled)
        // Deductions grow outward from the filled edge, in factor-share order.
        let pos: Double
        if reversed {
            pos = Double(9 - filled - i)   // right edge is the filled side
        } else {
            pos = Double(i - filled)       // left edge is the filled side
        }
        let segStart = pos / dedCount
        let segEnd = (pos + 1) / dedCount
        var acc = 0.0
        var bestIndex: Int?
        var bestOverlap = 0.0
        for (j, share) in shares.enumerated() {
            let span = share / total
            let overlap = max(0, min(segEnd, acc + span) - max(segStart, acc))
            if overlap > bestOverlap {
                bestOverlap = overlap
                bestIndex = j
            }
            acc += span
        }
        return bestIndex.map { Color.gloFactorPalette[$0] }
    }

    /// 5-factor row weighted by influence: ambient 40%, rest 15% each
    private var topStatusRow: some View {
        let cells = [
            FactorCell(icon: "eye.fill", label: ambientLabel, delta: ambDelta, active: ambActive, id: "ambient"),
            FactorCell(icon: "iphone", label: L10n.factorPosture, delta: posDelta, active: posActive, id: "posture"),
            FactorCell(icon: "moon.zzz.fill", label: L10n.factorDark, delta: darkDelta, active: darkActive, id: "dark"),
            FactorCell(icon: "moon.fill", label: moonLabel, delta: moonDelta, active: moonActive, id: "moon"),
            FactorCell(icon: "cloud.fill", label: weatherLabel, delta: weatherDelta, active: weatherActive, id: "weather")
        ]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: textSize.isAccessibilitySize ? 240 : 90))]) {
            ForEach(cells, id: \.id) { cell in
                factorCol(cell, manual: isManual)
            }
        }
    }

    private func factorCol(_ cell: FactorCell, manual: Bool) -> some View {
        let boost = viewModel.uiBrightnessBoost
        let informational = viewModel.usesClosedLoop
        return Button(action: { viewModel.toggleFactor(id: cell.id) }) {
            VStack(spacing: 1) {
                Text(cell.label)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundColor(manual ? .white.opacity(0.35)
                                            : (cell.active ? .white : .white.opacity(min(0.3 * boost, 0.7))))
                HStack(spacing: 2) {
                    // Color dot matches the factor's ring-segment color, so the
                    // deduction segments on the glow rings are traceable back to
                    // this row.
                    Circle()
                        .fill(manual ? Color.gray : factorColor(cell.id))
                        .frame(width: 4, height: 4)
                    Image(systemName: cell.icon)
                        .font(.system(size: 8))
                    Text(informational ? "—" : (cell.delta > 0 ? "+\(cell.delta)%" : "\(cell.delta)%"))
                        .font(.gloMono(10))
                }
                .foregroundColor(manual ? .white.opacity(0.30)
                                        : (cell.delta != 0 ? .gloAmber : .white.opacity(min(0.25 * boost, 0.6))))
            }
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(manual ? Color.gray.opacity(0.10)
                                 : (cell.active ? Color.gloAmber.opacity(min(0.08 * boost, 0.20))
                                                : Color.white.opacity(min(0.02 * boost, 0.06))))
            )
        }
        .buttonStyle(.plain)
        .disabled(manual || informational || viewModel.isPaused)
        .opacity(manual ? 0.55 : min(cell.active ? 0.85 : 0.4 * boost, 1.0))
    }

    private struct FactorCell {
        let icon: String; let label: String; let delta: Int
        let active: Bool; let id: String
    }

    private func factorColor(_ id: String) -> Color {
        switch id {
        case "posture": return Color.gloFactorPosture
        case "dark":    return Color.gloFactorDark
        case "moon":    return Color.gloFactorMoon
        case "weather": return Color.gloFactorWeather
        default:        return Color.gloFactorAmbient
        }
    }

    // Convenience accessors for factor card data
    /// Ambient factor label — the descriptor is gated on the debounced daylight
    /// state, so "明亮/Bright" only appears once the torch actually turns off
    /// (below that, the raw reading maps to fairly-bright / dim / dark). Without
    /// camera permission there is no reading, so the descriptor is omitted.
    private var ambientLabel: String {
        guard viewModel.cameraAuthorization == .authorized else { return L10n.factorAmbient }
        return "\(L10n.factorAmbient) · \(L10n.ambientBrightnessLabel(viewModel.sensorManager.ambientLightLevel, isDaylight: viewModel.isDaylight))"
    }

    private var ambDelta: Int { factorDelta("ambient") }
    private var posDelta: Int { factorDelta("posture") }
    private var darkDelta: Int { factorDelta("dark") }
    private var ambActive: Bool { factorActive("ambient") }
    private var posActive: Bool { factorActive("posture") }
    private var darkActive: Bool { factorActive("dark") }
    private var moonDelta: Int { viewModel.moonCard.brightnessDelta }
    private var moonActive: Bool { viewModel.moonCard.isActive }
    private var moonLabel: String { viewModel.moonCard.phaseName }
    private var weatherDelta: Int { viewModel.weatherCard.brightnessDelta }
    private var weatherActive: Bool { viewModel.weatherCard.isActive }
    private var weatherLabel: String { viewModel.weatherCard.condition }

    private func factorDelta(_ id: String) -> Int {
        viewModel.factorCards.first(where: { $0.id == id })?.brightnessDelta ?? 0
    }
    private func factorActive(_ id: String) -> Bool {
        viewModel.factorCards.first(where: { $0.id == id })?.isActive ?? true
    }

    // MARK: - Weather Provider Label

    /// Shows only the weather provider actually in use, rightmost in the bottom
    /// bar.  Weather links to Apple's legal attribution page; Open-Meteo links
    /// to their homepage. Nothing is shown when no weather data is available
    /// (flexible, not a reserved slot — reserving width caused layout issues).
    @ViewBuilder
    private var weatherServiceLabel: some View {
        switch viewModel.weatherCard.provider {
        case .apple:
            Button(action: {
                if let url = URL(string: "https://weatherkit.apple.com/legal-attribution.html") {
                    UIApplication.shared.open(url)
                }
            }) {
                // No font override — inherits the bottom bar's uniform size.
                Text("\u{F8FF} Weather")
                    .foregroundColor(.gloGold.opacity(min(0.6 * viewModel.uiBrightnessBoost, 1.0)))
            }
        case .openMeteo:
            Button(action: {
                if let url = URL(string: "https://open-meteo.com/") {
                    UIApplication.shared.open(url)
                }
            }) {
                Text("Open-Meteo")
                    .foregroundColor(.gloGold.opacity(min(0.6 * viewModel.uiBrightnessBoost, 1.0)))
            }
        case .none:
            // Placeholder keeps the cell at text height (Color.clear would expand
            // and make the cell tall) and signals weather is still loading.
            Text("···")
                .foregroundColor(.gloGold.opacity(min(0.25 * viewModel.uiBrightnessBoost, 0.5)))
        }
    }
}
