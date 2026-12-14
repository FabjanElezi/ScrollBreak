import ScrollBreakCore
import SwiftUI

struct MacSettingsView: View {
    @Bindable var store: MacScrollBreakStore

    var body: some View {
        Form {
            Section("Study Goals & Sessions") {
                Stepper(
                    "Daily Goal: \(store.snapshot.preferences.dailyFocusGoalMinutes) min",
                    value: Binding(
                        get: { store.snapshot.preferences.dailyFocusGoalMinutes },
                        set: { val in store.updatePreferences { $0.dailyFocusGoalMinutes = val } }
                    ),
                    in: 30...480,
                    step: 15
                )

                Picker(
                    "Default Duration",
                    selection: Binding(
                        get: { store.snapshot.preferences.defaultSessionPreset },
                        set: { preset in store.updatePreferences { $0.defaultSessionPreset = preset } }
                    )
                ) {
                    ForEach(SessionPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
            }

            Section("Anti-Impulse Controls") {
                Toggle(
                    "5-Minute Exit Cooldown",
                    isOn: Binding(
                        get: { store.snapshot.preferences.cooldownEnabled },
                        set: { enabled in store.updatePreferences { $0.cooldownEnabled = enabled } }
                    )
                )

                Toggle(
                    "Strict Mode by Default",
                    isOn: Binding(
                        get: { store.snapshot.preferences.strictModeDefault },
                        set: { enabled in store.updatePreferences { $0.strictModeDefault = enabled } }
                    )
                )

                Stepper(
                    "Strict Commitment: \(store.snapshot.preferences.strictModeCommitmentMinutes) min",
                    value: Binding(
                        get: { store.snapshot.preferences.strictModeCommitmentMinutes },
                        set: { mins in store.updatePreferences { $0.strictModeCommitmentMinutes = mins } }
                    ),
                    in: 5...90,
                    step: 5
                )
            }

            Section("Appearance & Sync") {
                Picker(
                    "Theme",
                    selection: Binding(
                        get: { store.snapshot.preferences.appearance },
                        set: { app in store.updatePreferences { $0.appearance = app } }
                    )
                ) {
                    ForEach(AppearancePreference.allCases) { opt in
                        Text(opt.displayName).tag(opt)
                    }
                }

                Toggle(
                    "Sync Schedules & Stats via iCloud",
                    isOn: Binding(
                        get: { store.snapshot.preferences.iCloudSyncEnabled },
                        set: { enabled in store.updatePreferences { $0.iCloudSyncEnabled = enabled } }
                    )
                )

                HStack {
                    Text("iCloud Status")
                    Spacer()
                    Text(store.syncState.summaryText)
                        .foregroundStyle(.secondary)
                    Button("Sync Now") {
                        Task { await store.syncWithCloudKit() }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .padding(20)
    }
}
