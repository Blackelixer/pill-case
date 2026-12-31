import SwiftUI
import UIKit

extension Notification.Name {
    static let deviceDidShake = Notification.Name("com.blackelixer.pillcase.deviceDidShake")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
    }
}

struct GlassCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: [Color.white.opacity(0.11), Color.white.opacity(0.04)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 20)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.white.opacity(0.16), lineWidth: 1)
            )
    }
}

extension View {
    func glassCard() -> some View {
        modifier(GlassCardModifier())
    }
}

/// Layout chosen purely from the available window size (no device-model checks).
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

public struct ContentView: View {
    @ObservedObject public var store: PillCaseStore
    @StateObject private var motionService = MotionService()

    @State private var engine = PillPhysicsEngine()
    @State private var anyLidOpen: Bool = false
    @State private var editingMed: Med? = nil
    @State private var showingAddMed: Bool = false
    @State private var showingProfiles: Bool = false
    @State private var showingSchedule: Bool = false
    @State private var compactRow: Int = 0
    @State private var detailTab: Int = 0

    /// Snapshot rendering: static canvas frame, and an optional forced compact row.
    public var snapshotMode: Bool = false
    public var snapshotOpenLids: Bool = false

    private let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    public init(store: PillCaseStore, snapshotMode: Bool = false, snapshotOpenLids: Bool = false, initialCompactRow: Int = 0) {
        self.store = store
        self.snapshotMode = snapshotMode
        self.snapshotOpenLids = snapshotOpenLids
        _compactRow = State(initialValue: initialCompactRow)
    }

    public var body: some View {
        let prof = store.activeProfile
        let accent = prof.accentColor
        let weekDone = store.isWeekComplete(for: prof)

        ZStack {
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
        .preferredColorScheme(.dark)
        .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
            performShake()
        }
        .sheet(isPresented: $showingAddMed) {
            MedEditorSheet(existingMed: nil) { newMed in
                store.addMed(newMed, to: store.activeProfile.id)
            }
        }
        .sheet(item: $editingMed) { med in
            MedEditorSheet(
                existingMed: med,
                onSave: { updated in
                    store.updateMed(updated, in: store.activeProfile.id)
                },
                onDelete: {
                    store.deleteMed(medId: med.id, from: store.activeProfile.id)
                }
            )
        }
        .sheet(isPresented: $showingProfiles) {
            ProfileManagerSheet(store: store)
        }
        .sheet(isPresented: $showingSchedule) {
            ShiftScheduleSheet(store: store)
        }
    }

    // MARK: - Adaptive layouts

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
        if size.height >= 700 && size.width >= 760 {
            // Tall and wide (inner foldable screen, iPad portrait): big case on top, Today | History side by side.
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    headerBar(profile: profile, accent: accent, compact: false)
                    profileSwitcher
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
        } else if size.height >= 700 {
            // Wide-ish portrait (inner foldable screen ~669 pt): big case on top, Today and History full width below.
            scrollingColumn(profile: profile, accent: accent, weekDone: weekDone, kind: .regular, size: size)
        } else {
            // Wide but short (landscape phones): case left, details right.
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

    private var ambientBackground: some View {
        ZStack {
            Color(hex: "#0B1020")
            RadialGradient(colors: [Color(hex: "#2B4C8C").opacity(0.65), .clear], center: .topLeading, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Color(hex: "#6A3A8F").opacity(0.55), .clear], center: .topTrailing, startRadius: 10, endRadius: 380)
            RadialGradient(colors: [Color(hex: "#0F5E6B").opacity(0.55), .clear], center: .bottomLeading, startRadius: 10, endRadius: 420)
        }
    }

    private func headerBar(profile: FamilyProfile, accent: Color, compact: Bool = false) -> some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(profile.name)'s pills")
                    .font(.system(size: compact ? 21 : 24, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                Text("\(dayNames[store.todayWeekday]) · \(store.takenTodayCount(for: profile))/\(profile.meds.count) taken")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(accent)
            }
            Spacer()
            Button {
                showingProfiles = true
            } label: {
                Image(systemName: "person.2.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white.opacity(0.9))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.10), in: Circle())
                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
            }
            .accessibilityLabel("Manage family profiles")
        }
        .padding(.horizontal, 6)
    }

    private var profileSwitcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(store.state.profiles) { p in
                    let isOn = p.id == store.activeProfile.id
                    Button {
                        store.selectProfile(p.id)
                        engine.pops.removeAll()
                        engine.sparks.removeAll()
                        anyLidOpen = engine.anyOpen
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(isOn ? Color(hex: "#071824") : p.accentColor)
                                .frame(width: 7, height: 7)
                            Text(p.name)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundColor(isOn ? Color(hex: "#071824") : .white.opacity(0.84))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(isOn ? p.accentColor : Color.clear, in: Capsule())
                    }
                }
            }
            .padding(4)
            .background(Color.white.opacity(0.07), in: Capsule())
            .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
        }
    }

    private func caseSection(profile: FamilyProfile, accent: Color, weekDone: Bool, kind: PillLayoutKind, size: CGSize) -> some View {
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

            Text(weekDone
                 ? "All doses taken for the week!"
                 : (anyLidOpen
                    ? "Tap a pill to take it. Tap the lid or empty well to close."
                    : "Tap any AM or PM lid to open. Drag or shake to rattle."))
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(weekDone ? Color(hex: "#7CF0BC") : .white.opacity(0.68))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 10)
        }
    }

    private func actionButtons(accent: Color, compact: Bool = false) -> some View {
        VStack(spacing: compact ? 6 : 8) {
            HStack(spacing: 8) {
                Button(action: performShake) {
                    Text("Shake")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color(hex: "#061D29"))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(colors: [Color(hex: "#E2F8FF"), accent], startPoint: .top, endPoint: .bottom),
                            in: Capsule()
                        )
                        .overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 1))
                }

                pillButton("Take all today") {
                    let prof = store.activeProfile
                    engine.openLid(day: store.todayWeekday, row: 0)
                    engine.openLid(day: store.todayWeekday, row: 1)
                    let justCompleted = store.takeAllToday()
                    FeedbackService.shared.playTakePill(soundEnabled: store.state.soundEnabled)
                    if justCompleted {
                        engine.spawnSparkles()
                        FeedbackService.shared.playWeekComplete()
                    }
                    anyLidOpen = engine.anyOpen
                }

                pillButton("Refill") {
                    store.refillWeekCase()
                    engine.updateLayout(
                        width: engine.width,
                        meds: store.activeProfile.meds,
                        isTaken: { d, r, id in store.isTaken(profileId: store.activeProfile.id, day: d, row: r, medId: id) },
                        resetPills: true
                    )
                    FeedbackService.shared.playLidSnap(open: true, soundEnabled: store.state.soundEnabled)
                }
            }

            HStack(spacing: 8) {
                toggleChip(
                    title: store.state.soundEnabled ? "Sound on" : "Sound off",
                    systemImage: store.state.soundEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                    active: store.state.soundEnabled,
                    accent: accent
                ) {
                    store.toggleSound()
                    if store.state.soundEnabled {
                        FeedbackService.shared.playLidSnap(open: true, soundEnabled: true)
                    }
                }

                if motionService.isAvailable {
                    toggleChip(
                        title: store.state.motionEnabled ? "Motion on" : "Motion off",
                        systemImage: "gyroscope",
                        active: store.state.motionEnabled,
                        accent: accent
                    ) {
                        store.toggleMotion()
                        if store.state.motionEnabled {
                            motionService.start()
                        } else {
                            motionService.stop()
                        }
                    }
                }

                toggleChip(
                    title: store.state.remindersEnabled ? "Reminders on" : "Reminders",
                    systemImage: store.state.remindersEnabled ? "bell.badge.fill" : "bell",
                    active: store.state.remindersEnabled,
                    accent: accent
                ) {
                    if store.state.remindersEnabled {
                        store.setRemindersEnabled(false)
                    } else {
                        Task {
                            let granted = await NotificationService.shared.requestAuthorization()
                            store.setRemindersEnabled(granted)
                        }
                    }
                }
            }
        }
    }

    private func pillButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white.opacity(0.94))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.white.opacity(0.09), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.20), lineWidth: 1))
        }
    }

    private func toggleChip(title: String, systemImage: String, active: Bool, accent: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(active ? accent : .white.opacity(0.72))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(active ? accent.opacity(0.14) : Color.white.opacity(0.06), in: Capsule())
                .overlay(Capsule().stroke(active ? accent.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 1))
        }
    }

    private func performShake() {
        engine.triggerShake()
        FeedbackService.shared.playShake()
    }

    private func takeMedFromList(_ med: Med) {
        let prof = store.activeProfile
        engine.openLid(day: store.todayWeekday, row: med.row)
        if compactRow != med.row { compactRow = med.row }
        anyLidOpen = engine.anyOpen
        let cellIdx = med.row * 7 + store.todayWeekday
        if cellIdx < engine.cells.count,
           let pIdx = engine.cells[cellIdx].pills.firstIndex(where: { $0.medId == med.id }) {
            let pill = engine.cells[cellIdx].pills.remove(at: pIdx)
            engine.spawnPop(for: pill, in: engine.cells[cellIdx])
        }
        FeedbackService.shared.playTakePill(soundEnabled: store.state.soundEnabled)
        let justCompleted = store.markDoseTaken(profileId: prof.id, day: store.todayWeekday, row: med.row, medId: med.id)
        if justCompleted {
            engine.spawnSparkles()
            FeedbackService.shared.playWeekComplete()
        }
    }

    private func configureEngineCallbacks() {
        engine.onLidSnap = { isOpen in
            FeedbackService.shared.playLidSnap(open: isOpen, soundEnabled: store.state.soundEnabled)
        }
        engine.onRattle = { strength in
            FeedbackService.shared.playRattle(strength: strength, soundEnabled: store.state.soundEnabled)
        }
    }

    private func handleScreenshotLaunchArgs(proxy: ScrollViewProxy) {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--screenshot-open-lid") {
            engine.openLidInstantly(day: store.todayWeekday, row: 0)
            engine.openLidInstantly(day: store.todayWeekday, row: 1)
            anyLidOpen = true
        }
        if args.contains("--screenshot-pm") {
            compactRow = 1
        }
        if args.contains("--screenshot-calendar") {
            _ = store.takeAllToday()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                proxy.scrollTo("historySection", anchor: .bottom)
            }
        }
    }
}
