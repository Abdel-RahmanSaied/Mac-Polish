import AppKit
import SwiftUI

extension SidebarDestination {
    var color: Color {
        switch self {
        case .overview, .cleanup, .optimize, .health: .teal
        case .largeFiles, .storage, .systemData, .memory: .blue
        case .duplicates, .applications, .orphanedData: .purple
        case .developer, .artifacts: .orange
        case .oldFiles: .pink
        case .startup: .mint
        }
    }
}

@MainActor
private final class ResultsPresentation: ObservableObject {
    @Published var search = ""
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        mainContent
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var mainContent: some View {
        HStack(spacing: 0) {
            SidebarView(selection: $model.destination)
                .frame(width: 240)
            Divider()
            VStack(spacing: 0) {
                UpdateBanner(updates: model.updates)
                ScanGateBanner()
                GeometryReader { viewport in
                    page
                        .frame(width: max(0, viewport.size.width), height: max(0, viewport.size.height), alignment: .topLeading)
                        .clipped()
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .background {
                LinearGradient(colors: [Color(nsColor: .windowBackgroundColor), Color.teal.opacity(0.055)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
            }
        }
        .modifier(AccessSetupPresenter(access: model.access))
        .sheet(isPresented: $model.showsCleanupHistory) {
            CleanupHistoryView(model: model.cleanupHistory)
        }
        .sheet(isPresented: $model.showsCleanupDetails) {
            if let outcome = model.cleanupOutcome {
                CleanupDetailsView(outcome: outcome, onPermissions: model.reviewCleanupPermissions,
                                   onClose: { model.showsCleanupDetails = false })
            }
        }
        .background(MainWindowRegistration())
        .tint(.cyan)
        .alert(model.operationIssues.contains(where: \.needsAccess) ? "File access required" : "Mac Polish", isPresented: Binding(
            get: { model.operationMessage != nil },
            set: { if !$0 { model.operationMessage = nil } }
        )) {
            if model.operationIssues.contains(where: \.needsAccess) {
                Button("Review Permissions…") { model.reviewCleanupPermissions() }
            }
            Button("View Details…") { model.reviewCleanupDetails() }
            Button("OK", role: .cancel) { model.operationMessage = nil }
        } message: {
            Text(model.operationMessage ?? "")
        }
    }

    @ViewBuilder private var page: some View {
                switch model.destination {
                case .overview:
                    OverviewView()
                case .health:
                    HealthView(model: model.health)
                case .optimize:
                    OptimizeView(optimizer: model.optimizer)
                case .memory:
                    MemoryView(monitor: model.memory)
                case .cleanup:
                    ResultsView(title: "Cleanup", items: model.cleanableItems)
                case .largeFiles:
                    ResultsView(title: "Large Files", items: model.largeFileItems)
                case .duplicates:
                    DuplicatesView()
                case .storage:
                    StorageMapView()
                case .systemData:
                    SystemDataView()
                case .developer:
                    ResultsView(title: "Developer Cleanup", items: model.developerItems)
                case .artifacts:
                    ProjectArtifactsView(model: model.artifacts, onReviewPermissions: { model.access.presented = true })
                case .oldFiles:
                    ResultsView(title: "Old Files", items: model.oldFileItems)
                case .applications:
                    ApplicationsView()
                case .startup:
                    StartupAuditView(model: model.startupAudit, onReviewPermissions: { model.access.presented = true })
                case .orphanedData:
                    OrphanedDataView(model: model.orphans, onReviewPermissions: { model.access.presented = true })
                }
    }
}

private struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openSettings) private var openSettings
    @Binding var selection: SidebarDestination

    var body: some View {
        VStack(spacing: 0) {
            brand
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        sidebarSection("WORKSPACE", items: [.overview, .health, .optimize, .memory, .storage, .systemData])
                        sidebarSection("FREE UP SPACE", items: [.cleanup, .largeFiles, .duplicates, .oldFiles, .artifacts])
                        sidebarSection("MANAGE", items: [.applications, .orphanedData, .developer, .startup])
                    }
                    .padding(.horizontal, 10).padding(.vertical, 12)
                }
                .onChange(of: selection) { _, destination in proxy.scrollTo(destination, anchor: .center) }
            }
            .frame(minHeight: 0, maxHeight: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                if model.cleanupOutcome != nil {
                    Button { model.reviewCleanupDetails() } label: {
                        Label("Last Cleanup", systemImage: "checklist").frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain).padding(.vertical, 5)
                }
                Button { model.showsCleanupHistory = true } label: {
                    Label("Cleanup History", systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain).padding(.vertical, 5)
                Button { openSettings() } label: {
                    Label("Settings", systemImage: "gearshape").frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 5)
                Divider()
                HStack(spacing: 9) {
                    Image(systemName: "externaldrive.badge.checkmark").foregroundStyle(.teal)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Your Mac. A little lighter.").font(.caption.weight(.medium))
                        Text("Mac Polish · Personal edition").font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }.padding(16)
        }
        .frame(maxHeight: .infinity)
        .background(.bar)
    }

    private var brand: some View {
            HStack(spacing: 10) {
                Image(nsImage: Self.appIcon)
                    .resizable().scaledToFit()
                    .scaleEffect(1.25)
                    .frame(width: 44, height: 44)
                    .clipped()

                VStack(alignment: .leading, spacing: 1) {
                    Text("Mac Polish")
                        .font(.headline)
                    Text("A little space. A fresh start.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 22)
    }

    /// Decoded once: the sidebar re-renders on every model change.
    private static let appIcon: NSImage = Bundle.main.url(forResource: "AppIcon", withExtension: "icns")
        .flatMap { NSImage(contentsOf: $0) } ?? NSApplication.shared.applicationIconImage

    private func sidebarSection(_ title: String, items: [SidebarDestination]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 10, weight: .semibold)).tracking(1.3)
                .foregroundStyle(.secondary).padding(.horizontal, 10).padding(.bottom, 5)
            ForEach(items) { item in
                Button { selection = item } label: {
                    HStack(spacing: 10) {
                        Image(systemName: item.icon).foregroundStyle(item.color).frame(width: 20)
                        Text(item.rawValue).font(.system(size: 13, weight: selection == item ? .semibold : .medium))
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 10)
                    .contentShape(Rectangle())
                    .background(selection == item ? Color.accentColor.opacity(0.18) : .clear,
                                in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == item ? .isSelected : [])
                .accessibilityIdentifier("sidebar.\(item.id)")
                .id(item)
            }
        }
    }
}

private struct OverviewView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                scanCard
                DeepScanCard(deepScan: model.deepScan)
                summaryCards
                tools
            }
            .padding(34)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 7) {
                Text("Good \(greeting)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                Text("More room for what matters.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Label("On-device scanning", systemImage: "desktopcomputer")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.quaternary.opacity(0.5), in: Capsule())
        }
    }

    private var scanCard: some View {
        HStack(spacing: 32) {
            VStack(alignment: .leading, spacing: 16) {
                Text("SMART SCAN").font(.system(size: 10, weight: .bold)).tracking(2).foregroundStyle(.teal)
                Text(model.state == .finished ? "A clearer view of your Mac." : "Make space for\nyour next big thing.")
                    .font(.system(size: 31, weight: .semibold, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
                Text(statusText)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 12) {
                    Button("Optimize") { model.destination = .optimize }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    if model.state == .scanning {
                        Button { model.cancelBasicScan() } label: {
                            Label("Cancel Scan", systemImage: "stop.circle").padding(.horizontal, 8)
                        }
                        .controlSize(.large)
                    } else {
                        Button(action: model.startScan) {
                            Label("Scan My Mac", systemImage: "sparkle.magnifyingglass").padding(.horizontal, 8)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(model.state == .cleaning)
                    }
                    if !model.items.isEmpty {
                        Button("Review results") { model.destination = .cleanup }
                            .buttonStyle(.bordered).controlSize(.large)
                    }
                }
                if case .failed = model.state {
                    Button("Review Scan Permissions…") { model.access.presented = true }
                        .buttonStyle(.bordered)
                } else if let warning = model.scanWarning, model.state == .finished {
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Review Scan Permissions…") { model.access.presented = true }
                        .buttonStyle(.bordered)
                }
                Text("Caches · Developer files · Large files")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                Circle()
                    .stroke(.cyan.opacity(0.08), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: model.state == .scanning ? 0.72 : (model.items.isEmpty ? 0.78 : 1))
                    .stroke(
                        AngularGradient(colors: [.mint, .cyan, .blue, .mint], center: .center),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.7), value: model.state)

                VStack(spacing: 8) {
                    if model.state == .scanning {
                        ProgressView()
                            .controlSize(.large)
                        Text("Scanning…")
                            .font(.headline)
                    } else if case .failed = model.state {
                        Image(systemName: "exclamationmark.triangle").font(.title2).foregroundStyle(.orange)
                        Text("Incomplete").font(.headline)
                        Text("Review access and retry").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Image(systemName: model.items.isEmpty ? "sparkles" : "externaldrive")
                            .font(.title2).foregroundStyle(.teal)
                        Text(model.items.isEmpty ? "Ready" : model.selectedSize.formattedBytes)
                            .font(.system(size: 27, weight: .bold, design: .rounded))
                        Text(model.items.isEmpty ? "for a fresh start" : "selected for review")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 200, height: 200)

        }
        .frame(maxWidth: .infinity)
        .padding(30)
        .background {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [.teal.opacity(0.12), .blue.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(.teal.opacity(0.16)))
    }

    private var summaryCards: some View {
        HStack(spacing: 16) {
            SummaryCard(title: "Cleanup", value: model.cleanableItems.reduce(0) { $0 + $1.size }.formattedBytes, icon: "wand.and.stars", tint: .cyan)
            SummaryCard(title: "Large files", value: "\(model.largeFileItems.count)", icon: "externaldrive", tint: .purple)
            SummaryCard(title: "Items found", value: "\(model.items.count)", icon: "doc.on.doc", tint: .orange)
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Text("A place for every task").font(.title3.weight(.semibold))
                Spacer()
                Text("EXPLORE YOUR TOOLS").font(.system(size: 9, weight: .semibold)).tracking(1.4).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                toolCard(.applications, subtitle: "Apps, versions & related files")
                toolCard(.developer, subtitle: "Xcode builds, archives & caches")
                toolCard(.duplicates, subtitle: "Find matching copies of your files")
                toolCard(.storage, subtitle: "See where your space goes")
            }
        }
    }

    private func toolCard(_ destination: SidebarDestination, subtitle: String) -> some View {
        Button { model.destination = destination } label: {
            HStack(spacing: 13) {
                Image(systemName: destination.icon)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(destination.color)
                    .frame(width: 42, height: 42)
                    .background(destination.color.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 5) {
                    Text(destination.rawValue).font(.system(size: 14, weight: .semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
            }
            .padding(17)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 17))
            .contentShape(RoundedRectangle(cornerRadius: 17))
        }
        .buttonStyle(.plain)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "morning" }
        if hour < 18 { return "afternoon" }
        return "evening"
    }

    private var statusText: String {
        switch model.state {
        case .idle: "A quick scan will find safe cleanup opportunities."
        case .scanning: "Looking through caches, logs, and large personal files."
        case .finished: model.items.isEmpty ? "Your Mac looks tidy." : "Review the results before cleaning."
        case .cleaning: "Moving selected items to Trash…"
        case .failed(let message): message
        case .cancelled: "Scan cancelled. Nothing was changed; results from an earlier scan, if any, are still shown."
        }
    }
}

private struct SummaryCard: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 13))
            VStack(alignment: .leading, spacing: 3) {
                Text(value)
                    .font(.headline)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct ResultsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var presentation = ResultsPresentation()
    let title: String
    let items: [ScanItem]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                    Text(items.isEmpty ? "Discover files you may no longer need." : "Review the paths and choose what to keep.")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.state == .scanning {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { model.cancelBasicScan() }.controlSize(.large).keyboardShortcut(.cancelAction)
                } else {
                    Button("Scan", action: model.startScan)
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(model.state == .cleaning)
                }
            }
            .padding(30)

            if let warning = model.scanWarning, model.state == .finished {
                ScanWarningBanner(message: warning) { model.access.presented = true }
            }

            let state = ModulePresentation.of(model.state, hasResults: !items.isEmpty)
            if case .failed(let message) = state {
                ContentUnavailableView("Scan incomplete", systemImage: "exclamationmark.triangle", description: Text(message))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                Button("Review Scan Permissions…") { model.access.presented = true }
                    .buttonStyle(.borderedProminent).padding(.bottom, 24)
            } else if state == .loading {
                VStack(spacing: 15) {
                    ProgressView().controlSize(.large)
                    Text("Finding files to review…").font(.headline)
                    Text("You can explore other tools while the scan runs, or cancel it.").foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if state == .cancelled {
                ModuleStateView(presentation: .cancelled, subject: title, start: model.startScan)
            } else if items.isEmpty {
                ContentUnavailableView(model.state == .finished ? (largeFilesSkipped ? "Large files were not scanned" : "No matching files") : "Ready when you are",
                                       systemImage: "sparkle.magnifyingglass",
                                       description: Text(model.state == .finished
                                           ? (largeFilesSkipped ? "The last scan did not include files larger than 100 MB. Turn it on in Settings, then scan again. Storage Map lists the largest files anywhere on the disk."
                                                                : "This scan found no files in this category.")
                                           : "Choose Scan to inspect your Mac and review the results here."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ModuleNotice(presentation: state)
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Filter by name or path", text: $presentation.search)
                        .textFieldStyle(.plain)
                    Spacer()
                    Text("\(filteredItems.count) items").font(.caption).foregroundStyle(.secondary)
                    Button(visibleSelectedItems.isEmpty ? "Select all" : "Deselect all") {
                        let shouldSelect = visibleSelectedItems.isEmpty
                        let ids = Set(filteredItems.filter { $0.category != .trash }.map(\.id))
                        for index in model.items.indices where ids.contains(model.items[index].id) {
                            model.items[index].isSelected = shouldSelect
                        }
                    }
                    .buttonStyle(.borderless)
                    .disabled(filteredItems.allSatisfy { $0.category == .trash } || model.state == .cleaning)
                }
                .padding(14)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 30)
                .padding(.bottom, 14)
                List {
                    ForEach(categories, id: \.self) { category in
                        Section {
                            ForEach(filteredItems.filter { $0.category == category }) { item in
                                ScanItemRow(item: item)
                            }
                        } header: {
                            Text(category.rawValue).font(.caption.weight(.semibold))
                        }
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 0, maxHeight: .infinity)
                .overlay {
                    if filteredItems.isEmpty {
                        ContentUnavailableView.search(text: presentation.search)
                    }
                }

                HStack {
                    Text("\(visibleSelectedItems.count) selected · \(visibleSelectedSize.formattedBytes)")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Move Selected to Trash…") {
                        let visible = Set(filteredItems.map(\.id))
                        let hidden = items.filter { $0.isSelected && !visible.contains($0.id) }.count
                        model.requestCleanup(itemIDs: visible, source: title, hiddenBySearch: hidden)
                    }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .disabled(visibleSelectedItems.isEmpty || model.state == .cleaning)
                }
                .padding(20)
                .background(.bar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Names, count, size, items hidden by the search, why each category is suggested and what may be rebuilt.
        .cleanupConfirmation($model.pendingConfirmation, onConfirm: { _ in model.confirmCleanup() },
                             onCancel: { model.cancelCleanup() })
    }

    private var visibleSelectedItems: [ScanItem] {
        filteredItems.filter(\.isSelected)
    }

    private var filteredItems: [ScanItem] {
        items.filter { presentation.search.isEmpty || $0.url.path.localizedCaseInsensitiveContains(presentation.search) }
    }

    private var categories: [ScanCategory] {
        ScanCategory.allCases.filter { category in filteredItems.contains { $0.category == category } }
    }

    /// An empty Large Files page after a scan that skipped those folders is "not scanned", not "nothing found".
    private var largeFilesSkipped: Bool { title == "Large Files" && !model.lastScanIncludedLargeFiles }

    private var visibleSelectedSize: Int64 {
        visibleSelectedItems.reduce(0) { $0 + $1.size }
    }
}

private struct ScanItemRow: View {
    @EnvironmentObject private var model: AppModel
    let item: ScanItem

    var body: some View {
        HStack(spacing: 14) {
            Toggle("", isOn: binding)
                .labelsHidden()
                .disabled(item.category == .trash)
                .help(item.category == .trash ? "Already in Trash. Empty Trash in Finder to release this space." : "")
            Image(systemName: item.category.icon)
                .foregroundStyle(.cyan)
                .frame(width: 40, height: 40)
                .background(.cyan.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(1)
                Text(item.url.deletingLastPathComponent().path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(item.size.formattedBytes)
                .font(.system(.body, design: .monospaced).weight(.medium))
                .frame(width: 90, alignment: .trailing)
            Button {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            } label: {
                Image(systemName: "folder").foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help("Reveal in Finder")
        }
        .padding(.vertical, 8)
        .contextMenu {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([item.url])
            }
        }
    }

    private var binding: Binding<Bool> {
        Binding(
            get: { item.isSelected },
            set: { newValue in
                guard let index = model.items.firstIndex(where: { $0.id == item.id }) else { return }
                model.items[index].isSelected = newValue
            }
        )
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Form {
            Section("Scanning") {
                Toggle("Include files larger than 100 MB", isOn: $model.includeLargeFiles)
                Text("Large personal files are never selected automatically.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            AccessSettings(access: model.access)
            UpdateSettings(updates: model.updates)
            Section("Safety") {
                Label("File cleanup moves items to Trash. Optional Docker build-cache removal is permanent and asks for confirmation.", systemImage: "checkmark.shield")
            }
        }
        .formStyle(.grouped)
        .padding()
    }
}
