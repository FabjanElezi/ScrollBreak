import ScrollBreakCore
import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var store: ScrollBreakStore

    @State private var exportDocument: ScrollBreakBackupDocument?
    @State private var showExporter = false
    @State private var showImporter = false
    @State private var backupMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Study Goals & Sessions") {
                    Stepper(
                        "Daily Goal: \(store.snapshot.preferences.dailyFocusGoalMinutes) min",
                        value: Binding(
                            get: { store.snapshot.preferences.dailyFocusGoalMinutes },
                            set: { newValue in
                                store.updatePreferences { $0.dailyFocusGoalMinutes = newValue }
                            }
                        ),
                        in: 30...480,
                        step: 15
                    )

                    Picker(
                        "Default Duration",
                        selection: Binding(
                            get: { store.snapshot.preferences.defaultSessionPreset },
                            set: { preset in
                                store.updatePreferences { $0.defaultSessionPreset = preset }
                            }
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
                            set: { enabled in
                                store.updatePreferences { $0.cooldownEnabled = enabled }
                            }
                        )
                    )

                    Toggle(
                        "Strict Mode by Default",
                        isOn: Binding(
                            get: { store.snapshot.preferences.strictModeDefault },
                            set: { enabled in
                                store.updatePreferences { $0.strictModeDefault = enabled }
                            }
                        )
                    )

                    Stepper(
                        "Strict Lock: \(store.snapshot.preferences.strictModeCommitmentMinutes) min",
                        value: Binding(
                            get: { store.snapshot.preferences.strictModeCommitmentMinutes },
                            set: { mins in
                                store.updatePreferences { $0.strictModeCommitmentMinutes = mins }
                            }
                        ),
                        in: 5...90,
                        step: 5
                    )
                }

                Section("Appearance & Notifications") {
                    Picker(
                        "Theme",
                        selection: Binding(
                            get: { store.snapshot.preferences.appearance },
                            set: { appearance in
                                store.updatePreferences { $0.appearance = appearance }
                            }
                        )
                    ) {
                        ForEach(AppearancePreference.allCases) { option in
                            Text(option.displayName).tag(option)
                        }
                    }

                    Toggle(
                        "Completion Notifications",
                        isOn: Binding(
                            get: { store.snapshot.preferences.notificationsEnabled },
                            set: { enabled in
                                store.updatePreferences { $0.notificationsEnabled = enabled }
                            }
                        )
                    )
                }

                Section {
                    Toggle(
                        "Sync Nearby iPhone & Mac",
                        isOn: Binding(
                            get: { store.snapshot.preferences.nearbySyncEnabled },
                            set: { enabled in
                                store.updatePreferences { $0.nearbySyncEnabled = enabled }
                            }
                        )
                    )

                    HStack {
                        Text("Nearby Device")
                        Spacer()
                        Text(store.nearbySync.statusDescription)
                            .font(.caption)
                            .foregroundStyle(store.nearbySync.connectedPeerNames.isEmpty ? Color.secondary : ScrollBreakTheme.activeGreen)
                            .lineLimit(1)
                    }

                    if ScreenTimeManager.isFreePersonalSigningBuild {
                        HStack {
                            Text("Status")
                            Spacer()
                            Text("Local-only (Personal Team)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("iCloud CloudKit requires an enrolled Apple Developer Program account. Use JSON Backup below to transfer tasks and schedules between Mac and iPhone.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Toggle(
                            "Sync Schedules & Stats via iCloud",
                            isOn: Binding(
                                get: { store.snapshot.preferences.iCloudSyncEnabled },
                                set: { enabled in
                                    store.updatePreferences { $0.iCloudSyncEnabled = enabled }
                                }
                            )
                        )

                        HStack {
                            Text("Status")
                            Spacer()
                            Text(store.syncState.summaryText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        Button("Sync Now") {
                            Task { await store.syncWithCloudKit() }
                        }
                    }
                } header: {
                    Text("iCloud Synchronization")
                } footer: {
                    if ScreenTimeManager.isFreePersonalSigningBuild {
                        Text("Personal Team installs from Xcode remain valid for 7 days; press Run (⌘R) in Xcode to refresh.")
                    }
                }

                Section {
                    Button {
                        do {
                            let data = try store.exportBackupData()
                            exportDocument = ScrollBreakBackupDocument(data: data)
                            showExporter = true
                            backupMessage = nil
                        } catch {
                            backupMessage = "Export failed: \(error.localizedDescription)"
                        }
                    } label: {
                        Label("Export Backup (.json)", systemImage: "square.and.arrow.up")
                    }

                    Button {
                        showImporter = true
                    } label: {
                        Label("Import & Merge Backup (.json)", systemImage: "square.and.arrow.down")
                    }

                    if let backupMessage {
                        Text(backupMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Local Backup & Device Transfer")
                } footer: {
                    Text("Exports schedules, study tasks, missions, and statistics as portable JSON so you can sync via AirDrop or Files.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileExporter(
                isPresented: $showExporter,
                document: exportDocument,
                contentType: .json,
                defaultFilename: "ScrollBreak-Backup.json"
            ) { result in
                switch result {
                case .success:
                    backupMessage = "Backup exported successfully."
                case .failure(let error):
                    backupMessage = "Export failed: \(error.localizedDescription)"
                }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer {
                        if accessed { url.stopAccessingSecurityScopedResource() }
                    }
                    do {
                        let data = try Data(contentsOf: url)
                        try store.importBackupData(data)
                        backupMessage = "Backup merged with local tasks, schedules, and stats."
                    } catch {
                        backupMessage = "Import failed: \(error.localizedDescription)"
                    }
                case .failure(let error):
                    backupMessage = "Import failed: \(error.localizedDescription)"
                }
            }
        }
    }
}
