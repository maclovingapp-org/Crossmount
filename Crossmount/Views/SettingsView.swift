import CrossmountCore
import ServiceManagement
import SwiftUI

/// Settings in the Macloving Settings layout: a compact category sidebar with search on the
/// left, a leading page title and grouped native controls on the right.
struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general, disks, fileSystem
        var id: Self { self }

        var title: String {
            switch self {
            case .general: "General"
            case .disks: "Disks"
            case .fileSystem: "Extension"
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .disks: "externaldrive"
            case .fileSystem: "puzzlepiece.extension"
            }
        }
    }

    @State private var page: Page
    @State private var query = ""
    @FocusState private var searchFocused: Bool

    init(tab: Page = .general) {
        _page = State(initialValue: tab)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 200)
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Roles.window)
        }
        .frame(width: 720, height: 500)
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            SettingsSearchField(text: $query, focus: $searchFocused) { openFirstResult() }
                .padding(.horizontal, Metrics.sidebarInset)
                .padding(.top, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        ForEach(Page.allCases) { item in
                            SidebarRow(title: item.title, symbol: item.symbol, selected: page == item) { page = item }
                        }
                    } else if results.isEmpty {
                        Text("No settings match “\(query)”")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.top, 4)
                    } else {
                        ForEach(results) { entry in
                            SidebarRow(title: entry.title, symbol: entry.page.symbol, selected: false,
                                       detail: entry.page.title) {
                                page = entry.page
                                query = ""
                            }
                        }
                    }
                }
                .padding(.horizontal, Metrics.sidebarInset - 4)
                .padding(.bottom, 12)
            }
        }
        .background(WindowMaterial().ignoresSafeArea())
    }

    private var results: [SettingsIndex.Entry] { SettingsIndex.search(query) }

    private func openFirstResult() {
        guard let first = results.first else { return }
        page = first.page
        query = ""
    }

    // MARK: Content

    private var content: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(page.title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 20)
                .padding(.top, 16)
            Group {
                switch page {
                case .general: GeneralSettings()
                case .disks: RememberedDisksSettings()
                case .fileSystem: ExtensionSettings()
                }
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .frame(maxWidth: 560, alignment: .topLeading)
        }
    }
}

/// Every setting that search can find, with words people might type for it.
enum SettingsIndex {
    struct Entry: Identifiable {
        let title: String
        let page: SettingsView.Page
        let keywords: String
        var id: String { title }
    }

    static let entries: [Entry] = [
        Entry(title: "Mount chosen disks read-write", page: .general, keywords: "automatic auto plug plugged in write"),
        Entry(title: "Open at login", page: .general, keywords: "startup start launch menu bar"),
        Entry(title: "Show the Disks window at launch", page: .general, keywords: "window open start"),
        Entry(title: "Show Welcome Again", page: .general, keywords: "onboarding welcome guide help"),
        Entry(title: "Remembered disks", page: .disks, keywords: "forget next time ask read-only read-write choice"),
        Entry(title: "File system extension", page: .fileSystem, keywords: "fskit turn on system settings status"),
        Entry(title: "Source code", page: .fileSystem, keywords: "gpl license licence ntfs-3g lwext4 github"),
        Entry(title: "Limits", page: .fileSystem, keywords: "bitlocker luks encrypted compressed repair format"),
    ]

    static func search(_ query: String) -> [Entry] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        return entries.filter { entry in
            let haystack = "\(entry.title) \(entry.page.title) \(entry.keywords)".lowercased()
            return words.allSatisfy { haystack.contains($0) }
        }
    }
}

/// One compact sidebar row: 13 pt label, 14 pt symbol in an 18 pt column, 28 pt tall.
struct SidebarRow: View {
    let title: String
    let symbol: String
    let selected: Bool
    var detail: String? = nil
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: Metrics.sidebarIconGap) {
                Image(systemName: symbol)
                    .font(.system(size: 14))
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
                    .frame(width: Metrics.sidebarIconColumn)
                Text(title)
                    .font(.body.weight(selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let detail {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 8)
            .frame(height: Metrics.sidebarRowHeight)
            .background(background, in: RoundedRectangle(cornerRadius: Metrics.sidebarSelectionRadius, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: Metrics.sidebarSelectionRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var background: Color {
        if selected { return Roles.hoverFill }
        return hovered ? Roles.hoverFill.opacity(0.5) : .clear
    }
}

struct SettingsSearchField: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    var onSubmit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField("Search", text: $text)
                .textFieldStyle(.plain)
                .focused(focus)
                .onSubmit(onSubmit)
                .onExitCommand { text = "" }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(Roles.hoverFill.opacity(0.5), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

// MARK: - Pages

struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage("showDisksAtLaunch") private var showDisksAtLaunch = true
    @State private var autoMount = false
    @State private var openAtLogin = false
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $autoMount) {
                    Text("Mount disks I chose read-write as soon as they're plugged in")
                    Text("Only disks set to Read-write under Next time, and only when they are safe to write.")
                }
                .onChange(of: autoMount) { _, value in model.preferences.autoMountKnownReadWrite = value }
            } header: {
                Text("When a Disk Is Plugged In")
            }
            Section {
                Toggle(isOn: $openAtLogin) {
                    Text("Open Crossmount at login")
                    if let loginError {
                        Text(loginError).foregroundStyle(Roles.stop)
                    } else {
                        Text("It sits in the menu bar and notices disks as you plug them in.")
                    }
                }
                .onChange(of: openAtLogin) { _, value in setLoginItem(value) }
                Toggle("Show the Disks window when Crossmount opens", isOn: $showDisksAtLaunch)
                LabeledContent("Welcome") {
                    Button("Show Welcome Again") { Onboarding.show(model: model) }
                }
            } header: {
                Text("Crossmount")
            }
        }
        .onAppear {
            autoMount = model.preferences.autoMountKnownReadWrite
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }

    private func setLoginItem(_ on: Bool) {
        guard !model.isFixtureMode else { return }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "macOS did not change the login item: \(error.localizedDescription)"
            openAtLogin = SMAppService.mainApp.status == .enabled
        }
    }
}

struct RememberedDisksSettings: View {
    @Environment(AppModel.self) private var model
    @State private var revision = 0

    var body: some View {
        let disks = model.preferences.all.sorted { $0.value.lastSeen > $1.value.lastSeen }
        Form {
            Section {
                if disks.isEmpty {
                    Text("None yet. When you mount a disk, Crossmount remembers how you mounted it and does the same next time.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(disks, id: \.key) { key, disk in
                        HStack(spacing: 10) {
                            Image(systemName: "externaldrive.fill").foregroundStyle(.secondary).frame(width: 18)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(disk.name).lineLimit(1).truncationMode(.middle)
                                Text(disk.format.displayName).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Picker("\(disk.name): when plugged in",
                                   selection: Binding(get: { disk.choice }, set: { choice in
                                       model.preferences.remember(DiskVolume(bsdName: "", name: disk.name, format: disk.format,
                                                                             sizeBytes: 0, state: .notMounted, key: key),
                                                                  choice: choice, moduleKey: disk.moduleKey)
                                       revision += 1
                                   })) {
                                Text("Ask").tag(DiskChoice.ask)
                                Text("Read-write").tag(DiskChoice.readWrite)
                                Text("Read-only").tag(DiskChoice.readOnly)
                            }
                            .labelsHidden()
                            .fixedSize()
                            Button("Forget") {
                                model.preferences.forget(key)
                                revision += 1
                            }
                            .accessibilityLabel("Forget \(disk.name)")
                        }
                    }
                }
            } header: {
                Text("Disks Crossmount Remembers")
            } footer: {
                Text("Crossmount does this the next time each disk is plugged in.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .id(revision)
    }
}

struct ExtensionSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            Section {
                LabeledContent("Status") {
                    HStack(spacing: 10) {
                        Label(statusText, systemImage: model.extensionState == .enabled ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .foregroundStyle(model.extensionState == .enabled ? Roles.go : Roles.caution)
                        Button("Open System Settings") { FileSystemExtension.openSettings() }
                    }
                }
                LabeledContent("Source code") {
                    Button("View Source Code") { NSWorkspace.shared.open(FileSystemExtension.sourceURL) }
                }
            } header: {
                Text("File System Extension")
            } footer: {
                Text("Free software under the GNU General Public License, version 2 or later. It uses ntfs-3g for NTFS and lwext4 for ext2, ext3 and ext4. Its source code is at github.com/maclovingapp-org/crossmount-fsmodule.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Section("Limits") {
                ForEach(KnownLimits.lines, id: \.self) { line in
                    Text(line).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .task { await model.refreshExtensionState() }
    }

    private var statusText: String {
        switch model.extensionState {
        case .enabled: "On"
        case .disabled: "Off"
        case .notInstalled: "Not found: open Crossmount from Applications"
        case .unknown: "Checking…"
        }
    }
}
