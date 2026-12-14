import ScrollBreakCore
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Allows uploading a `.md` / `.txt` file or pasting a Markdown study plan
/// to automatically create ScrollBreak Study Tasks (with durations) and optional Daily Missions.
public struct ImportMarkdownTasksSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    public let onImport: (_ items: [ParsedStudyTaskItem], _ alsoCreateMissions: Bool) -> Void

    @State private var rawText: String = ""
    @State private var parsedItems: [ParsedStudyTaskItem] = []
    @State private var alsoCreateMissions: Bool = true
    @State private var showFileImporter: Bool = false
    @State private var fileError: String?
    @State private var copiedTemplate: Bool = false

    private let importer = MarkdownTaskImporter()

    public init(onImport: @escaping (_ items: [ParsedStudyTaskItem], _ alsoCreateMissions: Bool) -> Void) {
        self.onImport = onImport
    }

    private var markdownTypes: [UTType] {
        var types: [UTType] = [.plainText, .text]
        if let mdType = UTType(filenameExtension: "md") {
            types.insert(mdType, at: 0)
        }
        return types
    }

    private var selectedCount: Int {
        parsedItems.filter(\.isSelected).count
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    sourceActionsCard
                    textEditorCard
                    if let fileError {
                        Text(fileError)
                            .font(.caption)
                            .foregroundStyle(ScrollBreakTheme.dangerCoral)
                            .scrollBreakCard(padding: 12)
                    }
                    if !parsedItems.isEmpty {
                        previewCard
                    }
                }
                .padding(20)
            }
            .background {
                ScrollBreakBackdropView(isBlockingActive: false)
            }
            .navigationTitle("Import Tasks")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import (\(selectedCount))") {
                        let chosen = parsedItems.filter(\.isSelected)
                        onImport(chosen, alsoCreateMissions)
                        dismiss()
                    }
                    .disabled(selectedCount == 0)
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: markdownTypes,
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
        }
        #if os(macOS)
        .frame(minWidth: 540, minHeight: 580)
        #endif
    }

    private var sourceActionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Upload a `.md` file or paste a study plan")
                .font(.subheadline.weight(.semibold))
            Text("Example: `- [ ] Organic Chemistry (50m) - Finish Chapter 4`")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("Upload .md File", systemImage: "doc.badge.plus")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassProminentButton(tint: ScrollBreakTheme.accent)

                Button {
                    pasteFromClipboard()
                } label: {
                    Label("Paste Text", systemImage: "doc.on.clipboard")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .liquidGlassSecondaryButton()

                Button {
                    copyTemplate()
                } label: {
                    Label(copiedTemplate ? "Template Copied" : "Template", systemImage: "text.badge.plus")
                        .font(.caption.weight(.semibold))
                        .padding(.vertical, 6)
                }
                .liquidGlassSecondaryButton()
            }
        }
        .scrollBreakCard(padding: 16)
    }

    private var textEditorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Markdown / Task List")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if !rawText.isEmpty {
                    Button("Clear") {
                        rawText = ""
                        parsedItems = []
                    }
                    .font(.caption2)
                }
            }

            TextEditor(text: $rawText)
                .font(.system(.callout, design: .monospaced))
                .frame(minHeight: 130)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(ScrollBreakTheme.elevatedSurface(for: colorScheme))
                )
                .onChange(of: rawText) { _, newValue in
                    parsedItems = importer.parse(newValue)
                }
        }
        .scrollBreakCard(padding: 16)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Detected Tasks (\(parsedItems.count))")
                        .font(.subheadline.weight(.semibold))
                    Text("Reference tables, times, placeholders, and notes are filtered out.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(selectedCount == parsedItems.count ? "Deselect All" : "Select All") {
                    let selectAll = selectedCount != parsedItems.count
                    for idx in parsedItems.indices {
                        parsedItems[idx].isSelected = selectAll
                    }
                }
                .font(.caption.weight(.medium))
            }

            Toggle("Add to Today's Missions", isOn: $alsoCreateMissions)
                .font(.caption)
                .toggleStyle(.switch)

            ForEach($parsedItems) { $item in
                HStack(spacing: 10) {
                    Button {
                        item.isSelected.toggle()
                    } label: {
                        Image(systemName: item.isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(item.isSelected ? ScrollBreakTheme.activeGreen : .secondary)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title)
                            .font(.subheadline.weight(.medium))
                        if !item.objective.isEmpty {
                            Text(item.objective)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }

                    Spacer()

                    Picker("", selection: $item.preset) {
                        ForEach(SessionPreset.allCases) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                }
                .padding(.vertical, 4)

                if item.id != parsedItems.last?.id {
                    Divider()
                }
            }
        }
        .scrollBreakCard(padding: 16)
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        fileError = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer {
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
            do {
                rawText = try String(contentsOf: url, encoding: .utf8)
                parsedItems = importer.parse(rawText)
                if parsedItems.isEmpty {
                    fileError = "No checklist items or tasks with durations were found in that file."
                }
            } catch {
                fileError = "Could not read file: \(error.localizedDescription)"
            }
        case .failure(let error):
            fileError = error.localizedDescription
        }
    }

    private func pasteFromClipboard() {
        #if os(iOS)
        if let str = UIPasteboard.general.string {
            rawText = str
            parsedItems = importer.parse(str)
        }
        #elseif os(macOS)
        if let str = NSPasteboard.general.string(forType: .string) {
            rawText = str
            parsedItems = importer.parse(str)
        }
        #endif
    }

    private func copyTemplate() {
        #if os(iOS)
        UIPasteboard.general.string = MarkdownTaskImporter.taskFormatTemplate
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(MarkdownTaskImporter.taskFormatTemplate, forType: .string)
        #endif
        copiedTemplate = true
    }
}

/// SwiftUI FileDocument wrapper for exporting and sharing portable JSON ScrollBreak backups.
public struct ScrollBreakBackupDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.json] }
    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
