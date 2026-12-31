import SwiftUI

public struct MedEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    public let existingMed: Med?
    public let onSave: (Med) -> Void
    public let onDelete: (() -> Void)?

    @State private var name: String
    @State private var dose: String
    @State private var slot: DoseSlot
    @State private var row: Int
    @State private var shape: PillShape
    @State private var paletteIndex: Int
    @State private var bottleCount: Int
    @State private var fullBottle: Int

    public init(existingMed: Med?, onSave: @escaping (Med) -> Void, onDelete: (() -> Void)? = nil) {
        self.existingMed = existingMed
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: existingMed?.name ?? "")
        _dose = State(initialValue: existingMed?.dose ?? "")
        _slot = State(initialValue: existingMed?.slot ?? .wake)
        _row = State(initialValue: existingMed?.row ?? 0)
        _shape = State(initialValue: existingMed?.shape ?? .capsule)
        _paletteIndex = State(initialValue: existingMed?.paletteIndex ?? 0)
        _bottleCount = State(initialValue: existingMed?.bottleCount ?? 30)
        _fullBottle = State(initialValue: existingMed?.fullBottle ?? 30)
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section("Medication") {
                    TextField("Name (e.g. Magnesium)", text: $name)
                    TextField("Dose (e.g. 400 mg)", text: $dose)
                    Picker("Case row", selection: $row) {
                        Text("AM row").tag(0)
                        Text("PM row").tag(1)
                    }
                    .pickerStyle(.segmented)
                    Picker("Shift slot", selection: $slot) {
                        ForEach(DoseSlot.allCases) { s in
                            Text(s.label).tag(s)
                        }
                    }
                }

                Section("Pill appearance") {
                    HStack {
                        Spacer()
                        PillSwatchView(shape: shape, palette: PillPalette.palette(at: paletteIndex), size: 54)
                        Spacer()
                    }
                    Picker("Shape", selection: $shape) {
                        ForEach(PillShape.allCases) { sh in
                            Text(sh.label).tag(sh)
                        }
                    }
                    .pickerStyle(.segmented)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 10) {
                        ForEach(Array(PillPalette.all.enumerated()), id: \.offset) { idx, pal in
                            Button {
                                paletteIndex = idx
                            } label: {
                                VStack(spacing: 4) {
                                    Circle()
                                        .fill(LinearGradient(colors: [pal.colorA, pal.colorB], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 28, height: 28)
                                        .overlay(
                                            Circle().stroke(paletteIndex == idx ? Color.white : Color.clear, lineWidth: 2.5)
                                        )
                                    Text(pal.label)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(.white.opacity(0.8))
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }

                Section("Refill countdown") {
                    Stepper("Pills left in bottle: \(bottleCount)", value: $bottleCount, in: 0...365)
                    Stepper("Full bottle size: \(fullBottle)", value: $fullBottle, in: 1...365)
                }

                if let onDelete {
                    Section {
                        Button("Delete medication", role: .destructive) {
                            onDelete()
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(existingMed == nil ? "Add Medication" : "Edit Medication")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanName.isEmpty else { return }
                        let med = Med(
                            id: existingMed?.id ?? UUID(),
                            name: cleanName,
                            dose: dose.trimmingCharacters(in: .whitespacesAndNewlines),
                            slot: slot,
                            row: row,
                            shape: shape,
                            paletteIndex: paletteIndex,
                            bottleCount: bottleCount,
                            fullBottle: max(bottleCount, fullBottle),
                            isExample: false
                        )
                        onSave(med)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

public struct ProfileManagerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject public var store: PillCaseStore

    @State private var newName: String = ""
    @State private var newAccentHex: String = FamilyProfile.presetAccents[0].hex

    public var body: some View {
        NavigationStack {
            Form {
                Section("Family cases") {
                    ForEach(store.state.profiles) { prof in
                        HStack(spacing: 10) {
                            Circle()
                                .fill(prof.accentColor)
                                .frame(width: 14, height: 14)
                            Text(prof.name)
                                .font(.system(size: 15, weight: .semibold))
                            Spacer()
                            Text("\(prof.meds.count) meds")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                        }
                        .swipeActions(edge: .trailing) {
                            if store.state.profiles.count > 1 {
                                Button("Remove", role: .destructive) {
                                    store.deleteProfile(prof.id)
                                }
                            }
                        }
                    }
                }

                Section("Add family member") {
                    TextField("Name", text: $newName)
                    HStack(spacing: 12) {
                        ForEach(FamilyProfile.presetAccents, id: \.hex) { item in
                            Button {
                                newAccentHex = item.hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: item.hex))
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle().stroke(newAccentHex == item.hex ? Color.white : Color.clear, lineWidth: 2.5)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    Button("Add profile") {
                        store.addProfile(name: newName, accentHex: newAccentHex)
                        newName = ""
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .navigationTitle("Family Profiles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

public struct ShiftScheduleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject public var store: PillCaseStore

    public var body: some View {
        NavigationStack {
            Form {
                ForEach(ShiftMode.allCases) { mode in
                    Section(mode.label) {
                        ForEach(DoseSlot.allCases) { slot in
                            DatePicker(
                                slot.label,
                                selection: Binding(
                                    get: { store.state.schedule.time(for: mode, slot: slot).asDateToday },
                                    set: { store.setSlotTime(SlotTime.from(date: $0), mode: mode, slot: slot) }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                        }
                    }
                }
            }
            .navigationTitle("Shift Times")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
