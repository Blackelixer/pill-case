import SwiftUI

public struct TodayCardView: View {
    @ObservedObject public var store: PillCaseStore
    public let onTakeMed: (Med) -> Void
    public let onEditMed: (Med) -> Void
    public let onAddMed: () -> Void
    public let onEditSchedule: () -> Void

    public var body: some View {
        let prof = store.activeProfile
        let accent = prof.accentColor
        let hasExamples = prof.meds.contains { $0.isExample }

        VStack(alignment: .leading, spacing: 12) {
            // Top bar: Today title + Shift toggle + Schedule edit
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today's doses")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .foregroundColor(.white)
                    Text("\(store.takenTodayCount(for: prof)) of \(prof.meds.count) taken")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(accent)
                }
                Spacer()
                Button(action: onAddMed) {
                    Label("Add", systemImage: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(hex: "#061D29"))
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(accent, in: Capsule())
                }
            }

            // Shift mode segmented toggle + edit times button
            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    ForEach(ShiftMode.allCases) { mode in
                        let selected = store.state.shiftMode == mode
                        Button {
                            store.setShiftMode(mode)
                        } label: {
                            Text(mode.label)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(selected ? Color(hex: "#061D29") : .white.opacity(0.78))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .background(selected ? accent : Color.clear, in: Capsule())
                        }
                    }
                }
                .padding(3)
                .background(Color.white.opacity(0.08), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))

                Button(action: onEditSchedule) {
                    Image(systemName: "clock")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.88))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.09), in: Circle())
                        .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 1))
                }
                .accessibilityLabel("Edit shift times")
            }

            // Example meds notice
            if hasExamples {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12))
                        .foregroundColor(accent)
                    Text("Showing example meds. Tap any med to edit or clear them.")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(2)
                    Spacer()
                    Button("Clear") {
                        store.clearExampleMeds(in: prof.id)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(accent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(accent.opacity(0.16), in: Capsule())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(accent.opacity(0.25), lineWidth: 1))
            }

            // Med rows
            if prof.meds.isEmpty {
                VStack(spacing: 8) {
                    Text("No meds in \(prof.name)'s case yet")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(.white.opacity(0.72))
                    Button(action: onAddMed) {
                        Text("Add first medication")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Color(hex: "#061D29"))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(accent, in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                VStack(spacing: 10) {
                    ForEach(prof.meds) { med in
                        medRow(med: med, profile: prof, accent: accent)
                    }
                }
            }
        }
        .padding(14)
        .glassCard()
    }

    @ViewBuilder
    private func medRow(med: Med, profile: FamilyProfile, accent: Color) -> some View {
        let taken = store.isMedTakenToday(profileId: profile.id, med: med)
        let timeStr = store.state.schedule.time(for: store.state.shiftMode, slot: med.slot).formatted

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                PillSwatchView(shape: med.shape, palette: med.palette, size: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(med.name)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if !med.dose.isEmpty {
                            Text(med.dose)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.62))
                                .lineLimit(1)
                        }
                        if med.isExample {
                            Text("Example")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(accent)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(accent.opacity(0.16), in: Capsule())
                        }
                    }
                    Text("\(med.rowLabel) · \(med.slot.label) · \(timeStr)")
                        .font(.system(size: 12))
                        .foregroundColor(.white.opacity(0.66))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if taken {
                    Text("Taken ✓")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(Color(hex: "#7CF0BC"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(hex: "#7CF0BC").opacity(0.16), in: Capsule())
                } else {
                    Button {
                        onTakeMed(med)
                    } label: {
                        Text("Due")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(Color(hex: "#061D29"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(accent, in: Capsule())
                    }
                }
            }

            // Bottom utility bar: Shape, Color, Bottle countdown, Refill, Edit
            HStack(spacing: 6) {
                miniChip("Shape: \(med.shape.label)") {
                    store.cycleShape(medId: med.id, in: profile.id)
                }
                miniChip("Color") {
                    store.cycleColor(medId: med.id, in: profile.id)
                }
                Spacer(minLength: 2)

                HStack(spacing: 4) {
                    if med.isLowBottle {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: "#FFB347"))
                    }
                    Text("\(med.bottleCount) left")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(med.isLowBottle ? Color(hex: "#FFB347") : .white.opacity(0.65))
                }

                if med.bottleCount < med.fullBottle {
                    miniChip("Refill") {
                        store.refillBottle(medId: med.id, in: profile.id)
                    }
                }

                Button {
                    onEditMed(med)
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                        .padding(6)
                        .background(Color.white.opacity(0.08), in: Circle())
                }
                .accessibilityLabel("Edit \(med.name)")
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(med.isLowBottle ? Color(hex: "#FFB347").opacity(0.35) : Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    private func miniChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(.white.opacity(0.88))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.09), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.16), lineWidth: 1))
        }
    }
}
