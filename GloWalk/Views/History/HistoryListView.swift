import SwiftUI

struct HistoryListView: View {
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \WalkSession.startTime, ascending: false)],
        predicate: NSPredicate(format: "endTime != nil AND endType != %@ AND (totalSteps > 0 OR totalDistance > 0 OR (endType == %@ AND activeDuration > 0))",
                               "abandoned", "completed"),
        animation: .default
    ) private var sessions: FetchedResults<WalkSession>
    /// True while a walk is in progress — shows the "Resume Walk" banner and
    /// hides "New Walk" so peeking at history keeps the current walk alive.
    let hasActiveWalk: Bool
    /// Return to the in-progress walk (HUD) without starting a new one.
    let onResume: () -> Void
    /// Start a fresh walk (fresh HUD view model) after the current one ends.
    let onNewWalk: () -> Void
    @State private var selectedSession: WalkSession?
    @State private var showSettings = false
    @State private var showNightMemories = false
    @State private var recordsToDelete: [WalkSession] = []
    @State private var showDeleteConfirmation = false
    @State private var showDeleteError = false
    @State private var isDeleting = false
    @AppStorage(NightMemoryDiscovery.unseenDefaultsKey) private var hasUnseenNightMemory = false

    var body: some View {
        ZStack {
            Color.gloBlackSurface.ignoresSafeArea()

            VStack(spacing: 0) {
                // While a walk is in progress, give a prominent way back to it.
                if hasActiveWalk {
                    resumeBanner
                }

                if sessions.isEmpty {
                    emptyState
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        // Header
                        ZStack {
                            Text(L10n.historyTitle)
                                .font(.gloHeadline(17))
                                .foregroundColor(.gloGold)

                            HStack {
                                HStack(spacing: 16) {
                                    Button(action: { showSettings = true }) {
                                        Image(systemName: "gearshape")
                                    }
                                    .accessibilityLabel(L10n.settingsTitle)
                                    Button(action: {
                                        hasUnseenNightMemory = false
                                        showNightMemories = true
                                    }) {
                                        Image(systemName: "rectangle.stack")
                                            .frame(width: 22, height: 22)
                                            .overlay(alignment: .topTrailing) {
                                                if hasUnseenNightMemory {
                                                    Circle()
                                                        .fill(Color.gloGold)
                                                        .frame(width: 7, height: 7)
                                                        .offset(x: 1, y: -1)
                                                        .accessibilityHidden(true)
                                                }
                                            }
                                    }
                                    .accessibilityLabel(Text(verbatim: hasUnseenNightMemory
                                        ? "\(NightMemoryCollectionView.localizedTitle), \(NightMemoryCollectionView.localizedNewImprint)"
                                        : NightMemoryCollectionView.localizedTitle))
                                }
                                .font(.system(size: 16))
                                .foregroundColor(.gloGold.opacity(0.5))

                                Spacer()
                                // "New Walk" only when no walk is in progress — while a
                                // walk is active the resume banner is the primary action.
                                if !hasActiveWalk {
                                    Button(L10n.historyNewWalk) { onNewWalk() }
                                        .font(.gloBody(14))
                                        .foregroundColor(.gloGold)
                                }
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 12)

                        // This week's totals — a lightweight motivation line
                        // and the seed of the planned weekly report posters.
                        if let week = weeklySummaryText {
                            Text(week)
                                .font(.gloBody(12))
                                .foregroundColor(.gloGold.opacity(0.6))
                                .frame(maxWidth: .infinity)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 10)
                        }

                        // List
                        List {
                            ForEach(sessions, id: \.objectID) { session in
                                Button(action: { selectedSession = session }) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            HStack(spacing: 6) {
                                                Text(session.wrappedStartTime, style: .date)
                                                    .font(.gloBody(14)).foregroundColor(.white)
                                                Text(session.wrappedStartTime, style: .time)
                                                    .font(.gloBody(13)).foregroundColor(.white.opacity(0.4))
                                            }
                                            HStack(spacing: 10) {
                                                if session.totalSteps > 0 {
                                                    Text("🦶\(session.totalSteps)\(L10n.historyUnitSteps)")
                                                }
                                                if session.totalDistance > 0 {
                                                    Text("📏\(String(format: "%.0f", session.totalDistance))\(L10n.historyUnitMeters)")
                                                }
                                                let seconds = Int(session.duration)
                                                Text("⏱\(String(format: "%d:%02d", seconds / 60, seconds % 60))")
                                            }
                                            .font(.footnote)
                                            .foregroundColor(.white.opacity(0.75))
                                            if session.endType == "interrupted" {
                                                Text("walk.interrupted").font(.caption).foregroundColor(.gloGold)
                                            }
                                        }
                                        Spacer()
                                        if session.healthSyncState == HealthSyncState.synced.rawValue {
                                            Image(systemName: "heart.fill")
                                                .font(.system(size: 10))
                                                .foregroundColor(.red)
                                        }
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 10)).foregroundColor(.white.opacity(0.2))
                                    }
                                    .padding(.vertical, 10)
                                    .padding(.horizontal, 20)
                                }
                                .listRowBackground(Color.gloBlackSurface)
                                .listRowInsets(EdgeInsets())
                            }
                            .onDelete { offsets in
                                guard !isDeleting else { return }
                                recordsToDelete = offsets.map { sessions[$0] }
                                showDeleteConfirmation = true
                            }
                        }
                        .listStyle(.plain)
                    }
                }
            }
        }
        .confirmationDialog("walk.deleteRecord", isPresented: $showDeleteConfirmation, titleVisibility: .visible) {
            Button("walk.deleteLocal", role: .destructive) { deleteSessions(includingHealth: false) }
            if recordsToDelete.contains(where: { record in
                record.healthSyncState == HealthSyncState.synced.rawValue
                    || record.healthSyncState == HealthSyncState.partial.rawValue
            }) {
                Button("walk.deleteWithHealth", role: .destructive) { deleteSessions(includingHealth: true) }
            }
        }
        .alert("walk.deleteFailed", isPresented: $showDeleteError) {
            Button(L10n.settingsDone, role: .cancel) {}
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: $showNightMemories) {
            NightMemoryCollectionView(sessions: Array(sessions))
        }
        .fullScreenCover(item: $selectedSession) { session in
            HistoryPosterView(
                sessions: Array(sessions),
                initialIndex: sessions.firstIndex(where: { $0.objectID == session.objectID }) ?? 0
            )
        }
    }

    /// Prominent entry back to the in-progress walk (torch stays on, recording
    /// continues) — this is the primary action while a walk is active.
    private var resumeBanner: some View {
        Button(action: onResume) {
            HStack(spacing: 8) {
                Image(systemName: "figure.walk")
                Text(L10n.historyResumeWalk)
                    .font(.gloBody(15))
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12))
            }
            .foregroundColor(.black)
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
            .background(Color.gloGold)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "moon.stars.fill")
                .font(.system(size: 48)).foregroundColor(.gloGold)
            Text(L10n.historyEmpty)
                .font(.gloHeadline(18)).foregroundColor(.white)
            VStack(spacing: 8) {
                Text(L10n.historyEmptyHint1)
                Text(L10n.historyEmptyHint3)
            }
            .font(.gloBody(14)).foregroundColor(.white.opacity(0.5))

            HStack(spacing: 24) {
                Button(action: { showSettings = true }) {
                    HStack(spacing: 4) {
                        Image(systemName: "gearshape")
                        Text(L10n.settingsTitle)
                    }
                    .font(.gloBody(14)).foregroundColor(.gloGold)
                }
                if !hasActiveWalk {
                    Button(L10n.historyStartWalk, action: onNewWalk)
                        .font(.gloHeadline(16)).foregroundColor(.black)
                        .padding(.horizontal, 28).padding(.vertical, 10)
                        .background(Color.gloGold).cornerRadius(20)
                }
            }
            .padding(.top, 8)
        }
    }

    private func deleteSessions(includingHealth: Bool) {
        let objectIDs = recordsToDelete.map(\.objectID)
        let healthIDs = recordsToDelete.compactMap { $0.id?.uuidString }
        recordsToDelete = []
        isDeleting = true
        Task {
            defer { isDeleting = false }
            do {
                let persistence = PersistenceController.shared
                if includingHealth {
                    let service = HealthSyncService(store: HealthKitStore(), context: persistence.container.viewContext)
                    guard await service.deleteWorkouts(sessionIDs: healthIDs) else {
                        showDeleteError = true
                        return
                    }
                }
                try await persistence.deleteHistory(objectIDs: objectIDs)
            } catch {
                showDeleteError = true
            }
        }
    }

    /// "This week · 3 walks · 2.4 km · 12,000 steps" for the current calendar
    /// week, or nil when there are no walks this week.
    private var weeklySummaryText: String? {
        guard let week = Calendar.current.dateInterval(of: .weekOfYear, for: Date())
        else { return nil }
        let weekSessions = sessions.filter { ($0.startTime ?? .distantPast) >= week.start }
        guard !weekSessions.isEmpty else { return nil }

        let count = weekSessions.count
        let distance = weekSessions.reduce(0.0) { $0 + $1.totalDistance }
        let steps = weekSessions.reduce(0) { $0 + $1.totalSteps }
        let distStr = distance < 1000
            ? String(format: "%.0f%@", distance, L10n.historyUnitMeters)
            : String(format: "%.1f%@", distance / 1000, L10n.posterKmUnit)
        return "\(L10n.historyWeekHeader) · "
            + String(format: L10n.historyWeekWalks, count) + " · "
            + distStr + " · "
            + String(format: L10n.historyWeekSteps, steps)
    }
}

// MARK: - History Poster

struct HistoryPosterView: View {
    /// All history records, newest first (same order as the list) — the poster
    /// drags left/right through them like a photo album.
    let sessions: [WalkSession]
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index: Int
    /// Generated posters for the current record and its neighbours — keyed by
    /// session index, capped to [index-1, index+1] so memory stays bounded.
    @State private var posters: [Int: UIImage] = [:]
    /// Follows the finger while dragging; springs back or slides the page out
    /// on release.
    @State private var dragOffset: CGFloat = 0
    /// True while the slide-out/slide-in animation is running.
    @State private var isSwitching = false

    private var screenWidth: CGFloat { UIScreen.main.bounds.width }
    /// Magnetic start: the first ~14pt of a drag move damped (×0.35), so the
    /// page feels "stuck" to the screen edge and only unsticks once the finger
    /// pulls past it.
    private let snapStartDistance: CGFloat = 14
    private let snapStartDamping: CGFloat = 0.35

    init(sessions: [WalkSession], initialIndex: Int) {
        self.sessions = sessions
        _index = State(initialValue: min(max(initialIndex, 0), max(sessions.count - 1, 0)))
    }

    var body: some View {
        VStack(spacing: 8) {
            if let current = posters[index] {
                ZStack {
                    // Previous page peeking in from the left while dragging.
                    if let prev = posters[index - 1] {
                        Image(uiImage: prev).resizable().scaledToFit()
                            .offset(x: dragOffset - screenWidth)
                    }
                    // Next page peeking in from the right.
                    if let next = posters[index + 1] {
                        Image(uiImage: next).resizable().scaledToFit()
                            .offset(x: dragOffset + screenWidth)
                    }
                    // The page being dragged.
                    Image(uiImage: current).resizable().scaledToFit()
                        .accessibilityLabel(Text("walk.posterPreview"))
                        .offset(x: dragOffset)
                }
                .frame(maxHeight: .infinity)
                .clipped()
                .gesture(
                    DragGesture(minimumDistance: 20)
                        .onChanged { v in
                            guard !isSwitching else { return }
                            let raw = v.translation.width
                            let sign: CGFloat = raw >= 0 ? 1 : -1
                            // Snap-start: damped until the unstick distance,
                            // then 1:1 tracking. Haptic when it unsticks.
                            if abs(raw) <= snapStartDistance {
                                dragOffset = raw * snapStartDamping
                            } else {
                                if abs(dragOffset) < snapStartDistance * snapStartDamping {
                                    Haptic.light()
                                }
                                dragOffset = snapStartDistance * snapStartDamping * sign
                                    + (raw - snapStartDistance * sign)
                            }
                        }
                        .onEnded(handleDrag)
                )

                PosterActions(session: sessions[index]) { dismiss() }
                    .id(sessions[index].objectID)
            } else {
                ProgressView().tint(.gloGold).frame(maxHeight: .infinity)
                Button(L10n.posterDone) { dismiss() }.frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .tint(.gloGold)
        .background(Color.gloBlack.ignoresSafeArea())
        .task(id: index) {
            await loadPoster(for: index)
            if index > 0 { await loadPoster(for: index - 1) }
            if index + 1 < sessions.count { await loadPoster(for: index + 1) }
        }
    }

    /// Generate (or reuse) the poster for the session at `i`.
    private func loadPoster(for i: Int) async {
        guard posters[i] == nil else { return }
        let image = await PosterGenerator.generate(session: sessions[i])
        if !Task.isCancelled, abs(i - index) <= 1 { posters[i] = image }
    }

    /// Decide where the finger-release should land: down dismisses, a big
    /// horizontal swipe slides to the next/previous record, anything else
    /// springs the page back.
    private func handleDrag(_ v: DragGesture.Value) {
        let w = v.translation.width
        if v.translation.height > 60 {
            dismiss()
            return
        }
        if w < -80, index + 1 < sessions.count {
            slide(to: index + 1)
        } else if w > 80, index > 0 {
            slide(to: index - 1)
        } else {
            withAnimation(reduceMotion ? nil : .interactiveSpring(response: 0.35, dampingFraction: 0.86)) {
                dragOffset = 0
            }
            Haptic.selection()
        }
    }

    /// Slide the current page out in the drag direction and swap the index.
    /// The new page has already slid in to its resting position during the
    /// drag/slide-out, so we land it exactly at 0 — no re-slide, no reload.
    private func slide(to newIndex: Int) {
        if reduceMotion {
            index = newIndex
            dragOffset = 0
            posters = posters.filter { abs($0.key - newIndex) <= 1 }
            return
        }
        isSwitching = true
        let direction: CGFloat = newIndex > index ? -1 : 1
        withAnimation(.easeOut(duration: 0.18)) {
            dragOffset = direction * screenWidth
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            index = newIndex
            // Keep only the pages we can still reach, so memory stays bounded.
            posters = posters.filter { abs($0.key - newIndex) <= 1 }
            dragOffset = 0
            isSwitching = false
            Haptic.medium()
        }
    }
}
