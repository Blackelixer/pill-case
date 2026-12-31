
import pathlib
p = pathlib.Path("/workspace/pill-case/PillCase/Views/ContentView.swift")
s = p.read_text()

s = s.replace("""public struct ContentView: View {""", """/// Layout chosen purely from the available window size (no device-model checks).
public enum PillLayoutKind: Equatable {
    /// Narrow (< 420 pt) or short (< 640 pt tall and < 600 wide): one case row at a time with an AM/PM toggle.
    case compact
    /// Standard phones in portrait (420–599 pt wide): single column, both rows.
    case medium
    /// Wide (>= 600 pt): inner foldable screen, iPad, landscape phones.
    case regular

    public static func classify(width: CGFloat, height: CGFloat) -> PillLayoutKind {
        if width >= 600 { return .regular }
        if width < 420 || height < 640 { return .compact }
        return .medium
    }
}

public struct ContentView: View {""", 1)

s = s.replace("""    @State private var showingSchedule: Bool = false
""", """    @State private var showingSchedule: Bool = false
    @State private var compactRow: Int = 0
    @State private var detailTab: Int = 0

    /// Snapshot rendering: static canvas frame, and an optional forced compact row.
    public var snapshotMode: Bool = false
    public var snapshotOpenLids: Bool = false
""", 1)

s = s.replace("""    public init(store: PillCaseStore) {
        self.store = store
    }
""", """    public init(store: PillCaseStore, snapshotMode: Bool = false, snapshotOpenLids: Bool = false, initialCompactRow: Int = 0) {
        self.store = store
        self.snapshotMode = snapshotMode
        self.snapshotOpenLids = snapshotOpenLids
        _compactRow = State(initialValue: initialCompactRow)
    }
""", 1)

start = s.index("        ZStack {\n            ambientBackground.ignoresSafeArea()")
end = s.index("        .preferredColorScheme(.dark)")
new = r'''        ZStack {
            ambientBackground.ignoresSafeArea()

            GeometryReader { geo in
                let kind = PillLayoutKind.classify(width: geo.size.width, height: geo.size.height)
                ScrollViewReader { proxy in
                    Group {
                        switch kind {
                        case .compact:
                            compactLayout(profile: prof, accent: accent, weekDone: weekDone, size: geo.size)
                        case .medium:
                            scrollingColumn(profile: prof, accent: accent, weekDone: weekDone, kind: kind, size: geo.size)
                        case .regular:
                            regularLayout(profile: prof, accent: accent, weekDone: weekDone, size: geo.size)
                        }
                    }
                    .onAppear {
                        configureEngineCallbacks()
                        if snapshotMode || snapshotOpenLids {
                            engine.openLidInstantly(day: store.todayWeekday, row: 0)
                            engine.openLidInstantly(day: store.todayWeekday, row: 1)
                            anyLidOpen = true
                        }
                        if !snapshotMode && store.state.motionEnabled && motionService.isAvailable {
                            motionService.start()
                        }
                        handleScreenshotLaunchArgs(proxy: proxy)
                    }
                }
            }
        }
'''
s = s[:start] + new + s[end:]

# insert layout builders before ambientBackground
marker = "    private var ambientBackground: some View {"
layouts = r'''    // MARK: - Adaptive layouts

    private func rowMode(for kind: PillLayoutKind) -> CaseRowMode {
        kind == .compact ? .single(compactRow) : .both
    }

    /// Height budget for the case on short screens so the actions stay visible.
    private func caseBudget(kind: PillLayoutKind, size: CGSize) -> Double {
        guard size.height < 640 else { return 0 }
        // header ~46, profiles ~40, toggle ~40, hint ~18, actions ~90, paddings ~40
        let reserved: Double = kind == .compact ? 290 : 250
        return max(150, Double(size.height) - reserved)
    }

    private func compactLayout(profile: FamilyProfile, accent: Color, weekDone: Bool, size: CGSize) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 8) {
                headerBar(profile: profile, accent: accent, compact: true)
                profileSwitcher
                ampmToggle(accent: accent)
                caseSection(profile: profile, accent: accent, weekDone: weekDone, kind: .compact, size: size)
                actionButtons(accent: accent, compact: true)
                detailTabs(accent: accent)
                if detailTab == 0 {
                    todayCard.id("todaySection")
                } else {
                    HistoryCalendarView(store: store).id("historySection")
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
    }

    private func scrollingColumn(profile: FamilyProfile, accent: Color, weekDone: Bool, kind: PillLayoutKind, size: CGSize) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                headerBar(profile: profile, accent: accent, compact: false)
                profileSwitcher
                caseSection(profile: profile, accent: accent, weekDone: weekDone, kind: kind, size: size)
                actionButtons(accent: accent, compact: false)
                todayCard.id("todaySection")
                HistoryCalendarView(store: store).id("historySection")
            }
            .frame(maxWidth: 820)
            .padding(.horizontal, 10)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
    }

    @ViewBuilder
    private func regularLayout(profile: FamilyProfile, accent: Color, weekDone: Bool, size: CGSize) -> some View {
        if size.height >= 700 && size.width >= 640 {
            // Tall and wide (inner foldable screen, iPad portrait): big case on top, Today | History side by side.
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    HStack(alignment: .center, spacing: 16) {
                        headerBar(profile: profile, accent: accent, compact: false)
                        profileSwitcher.frame(maxWidth: 420)
                    }
                    caseSection(profile: profile, accent: accent, weekDone: weekDone, kind: .regular, size: size)
                    actionButtons(accent: accent, compact: false)
                    HStack(alignment: .top, spacing: 14) {
                        todayCard.id("todaySection").frame(maxWidth: .infinity)
                        HistoryCalendarView(store: store).id("historySection").frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: 1100)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        } else {
            // Wide but short (landscape phones) or moderately wide: case left, details right.
            HStack(alignment: .top, spacing: 12) {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        headerBar(profile: profile, accent: accent, compact: size.height < 640)
                        profileSwitcher
                        caseSection(profile: profile, accent: accent, weekDone: weekDone, kind: .regular, size: size)
                        actionButtons(accent: accent, compact: size.height < 640)
                    }
                    .padding(.bottom, 16)
                }
                .frame(maxWidth: .infinity)
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        todayCard.id("todaySection")
                        HistoryCalendarView(store: store).id("historySection")
                    }
                    .padding(.bottom, 16)
                }
                .frame(width: max(280, min(400, size.width * 0.42)))
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)
        }
    }

    private var todayCard: some View {
        TodayCardView(
            store: store,
            onTakeMed: { med in takeMedFromList(med) },
            onEditMed: { med in editingMed = med },
            onAddMed: { showingAddMed = true },
            onEditSchedule: { showingSchedule = true }
        )
    }

    private func ampmToggle(accent: Color) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { row in
                let on = compactRow == row
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { compactRow = row }
                } label: {
                    Text(row == 0 ? "AM" : "PM")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(on ? Color(hex: "#061D29") : .white.opacity(0.8))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(on ? accent : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .accessibilityLabel(row == 0 ? "Show AM row" : "Show PM row")
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.08), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
    }

    private func detailTabs(accent: Color) -> some View {
        HStack(spacing: 3) {
            ForEach(0..<2, id: \.self) { tab in
                let on = detailTab == tab
                Button {
                    detailTab = tab
                } label: {
                    Text(tab == 0 ? "Today" : "History")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(on ? .white : .white.opacity(0.7))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(on ? accent.opacity(0.28) : Color.clear, in: Capsule())
                        .contentShape(Capsule())
                }
            }
        }
        .padding(3)
        .background(Color.white.opacity(0.06), in: Capsule())
        .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
        .padding(.top, 4)
    }

'''
s = s.replace(marker, layouts + marker, 1)

s = s.replace("""    private func headerBar(profile: FamilyProfile, accent: Color) -> some View {""", """    private func headerBar(profile: FamilyProfile, accent: Color, compact: Bool = false) -> some View {""", 1)
s = s.replace(""".font(.system(size: 24, weight: .bold, design: .rounded))""", """.font(.system(size: compact ? 21 : 24, weight: .bold, design: .rounded))""", 1)

s = s.replace("""    private func caseSection(profile: FamilyProfile, accent: Color, weekDone: Bool) -> some View {
        VStack(spacing: 4) {
            PillCaseCanvasView(
                profile: profile,
                todayWeekday: store.todayWeekday,
                engine: engine,
                motionService: motionService,
                motionEnabled: store.state.motionEnabled,
                isTaken: { day, row, medId in
                    store.isTaken(profileId: profile.id, day: day, row: row, medId: medId)
                },
                onTapCellPill: { day, row, medId in
                    FeedbackService.shared.playTakePill(soundEnabled: store.state.soundEnabled)
                    let justCompleted = store.markDoseTaken(profileId: profile.id, day: day, row: row, medId: medId)
                    if justCompleted {
                        engine.spawnSparkles()
                        FeedbackService.shared.playWeekComplete()
                    }
                },
                onLidStateChanged: { isOpen in
                    anyLidOpen = isOpen
                }
            )
""", """    private func caseSection(profile: FamilyProfile, accent: Color, weekDone: Bool, kind: PillLayoutKind, size: CGSize) -> some View {
        VStack(spacing: 4) {
            PillCaseCanvasView(
                profile: profile,
                todayWeekday: store.todayWeekday,
                engine: engine,
                motionService: motionService,
                motionEnabled: store.state.motionEnabled && !snapshotMode,
                isTaken: { day, row, medId in
                    store.isTaken(profileId: profile.id, day: day, row: row, medId: medId)
                },
                onTapCellPill: { day, row, medId in
                    FeedbackService.shared.playTakePill(soundEnabled: store.state.soundEnabled)
                    let justCompleted = store.markDoseTaken(profileId: profile.id, day: day, row: row, medId: medId)
                    if justCompleted {
                        engine.spawnSparkles()
                        FeedbackService.shared.playWeekComplete()
                    }
                },
                onLidStateChanged: { isOpen in
                    anyLidOpen = isOpen
                },
                rowMode: rowMode(for: kind),
                maxCaseHeight: caseBudget(kind: kind, size: size),
                staticRender: snapshotMode
            )
""", 1)

s = s.replace("""    private func actionButtons(accent: Color) -> some View {""", """    private func actionButtons(accent: Color, compact: Bool = false) -> some View {""", 1)
s = s.replace("""        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button(action: performShake) {""", """        VStack(spacing: compact ? 6 : 8) {
            HStack(spacing: 8) {
                Button(action: performShake) {""", 1)

# take med from list: reveal its row on compact
s = s.replace("""        engine.openLid(day: store.todayWeekday, row: med.row)
        anyLidOpen = engine.anyOpen""", """        engine.openLid(day: store.todayWeekday, row: med.row)
        if compactRow != med.row { compactRow = med.row }
        anyLidOpen = engine.anyOpen""", 1)

s = s.replace("""        if args.contains("--screenshot-open-lid") {
            engine.openLid(day: store.todayWeekday, row: 0)
            engine.openLid(day: store.todayWeekday, row: 1)
            anyLidOpen = true
        }""", """        if args.contains("--screenshot-open-lid") {
            engine.openLidInstantly(day: store.todayWeekday, row: 0)
            engine.openLidInstantly(day: store.todayWeekday, row: 1)
            anyLidOpen = true
        }
        if args.contains("--screenshot-pm") {
            compactRow = 1
        }""", 1)
p.write_text(s)
print("patched content")
