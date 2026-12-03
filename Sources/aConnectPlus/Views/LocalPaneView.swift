import SwiftUI
import UniformTypeIdentifiers

struct LocalPaneView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            paneHeader
            quickLocationsBar
            breadcrumbBar
            Divider()
            fileListView
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.accentColor, lineWidth: isDropTargeted ? 3 : 0)
                .padding(2)
        )
        .onDrop(of: [.plainText], isTargeted: $isDropTargeted) { providers in
            handleAndroidDrop(providers: providers, destination: vm.currentLocalURL)
        }
    }

    private var paneHeader: some View {
        HStack(spacing: 8) {
            Label("Mac", systemImage: "laptopcomputer")
                .font(.headline)

            Spacer()

            TextField("ค้นหา...", text: $vm.localSearchText)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 160)

            Button {
                vm.toggleSelectAllLocal()
            } label: {
                Image(systemName: vm.isAllLocalSelected ? "checkmark.circle.fill" : "checkmark.circle")
                    .foregroundStyle(vm.isAllLocalSelected ? Color.accentColor : Color.primary)
            }
            .disabled(vm.displayedLocalItems.isEmpty)
            .help(vm.isAllLocalSelected ? "ยกเลิกเลือกทั้งหมด (Mac)" : "เลือกทั้งหมด (Mac)")

            Button {
                vm.showHiddenLocalFiles.toggle()
                vm.loadLocalDirectory()
            } label: {
                Image(systemName: vm.showHiddenLocalFiles ? "eye" : "eye.slash")
                    .foregroundStyle(vm.showHiddenLocalFiles ? Color.accentColor : Color.secondary)
            }
            .help(vm.showHiddenLocalFiles ? "ซ่อนไฟล์ซ่อน (Hidden Files)" : "แสดงไฟล์ซ่อน (Hidden Files)")

            Menu {
                ForEach(FileSortField.allCases, id: \.self) { field in
                    Button {
                        if vm.localSortField == field {
                            vm.localSortAscending.toggle()
                        } else {
                            vm.localSortField = field
                            vm.localSortAscending = true
                        }
                    } label: {
                        HStack {
                            Text(field.rawValue)
                            if vm.localSortField == field {
                                Image(systemName: vm.localSortAscending ? "chevron.up" : "chevron.down")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                vm.activeSheet = .newFolder(pane: .mac)
            } label: {
                Image(systemName: "folder.badge.plus")
            }
            .help("สร้างโฟลเดอร์ใหม่บน Mac")

            Button {
                vm.requestDeleteSelected(in: .mac)
            } label: {
                Image(systemName: "trash")
            }
            .disabled(vm.selectedLocalIDs.isEmpty)
            .help("ย้ายไฟล์ที่เลือกลงถังขยะ")

            Button {
                vm.loadLocalDirectory()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("รีเฟรชรายการไฟล์ Mac")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var quickLocationsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(vm.quickLocations) { loc in
                    let isSelected = vm.currentLocalURL.standardizedFileURL == loc.id.standardizedFileURL
                    Button {
                        vm.navigateLocal(to: loc.id)
                    } label: {
                        Label(loc.name, systemImage: loc.icon)
                            .font(.caption)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(isSelected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.1), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)
        }
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 4) {
            Button {
                vm.navigateLocalUp()
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            .disabled(vm.currentLocalURL.path == "/")
            .help("ย้อนกลับโฟลเดอร์ก่อนหน้า")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(vm.localBreadcrumbURLs, id: \.self) { url in
                        let title = url.path == "/" ? "Macintosh HD" : url.lastPathComponent
                        Button(title) {
                            vm.navigateLocal(to: url)
                        }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(url == vm.currentLocalURL ? .primary : .secondary)

                        if url != vm.localBreadcrumbURLs.last {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }

            Button {
                vm.revealSelectedLocalInFinder()
            } label: {
                Image(systemName: "arrow.up.forward.square")
            }
            .buttonStyle(.borderless)
            .help("เปิดใน Finder")
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var fileListView: some View {
        List(selection: $vm.selectedLocalIDs) {
            ForEach(vm.displayedLocalItems) { item in
                let isChecked = vm.selectedLocalIDs.contains(item.id)
                HStack(spacing: 8) {
                    Button {
                        vm.toggleLocalSelection(item.id)
                    } label: {
                        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                            .foregroundStyle(isChecked ? Color.accentColor : Color.secondary.opacity(0.7))
                            .font(.system(size: 14))
                    }
                    .buttonStyle(.plain)

                    Image(systemName: item.systemImageName)
                        .foregroundStyle(item.isDirectory ? Color.accentColor : Color.secondary)
                        .frame(width: 18)

                    Text(item.name)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer()

                    Text(item.formattedSize)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 72, alignment: .trailing)

                    Text(item.formattedDate)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(width: 112, alignment: .trailing)
                }
                .padding(.vertical, 2)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    vm.openLocalItem(item)
                }
                .onDrag {
                    // If dragging a selected item, drag all selected items (first URL in NSItemProvider; multi-select works via toolbar/selection)
                    let provider = NSItemProvider(object: item.url as NSURL)
                    return provider
                }
                .contextMenu {
                    if item.isDirectory {
                        Button("เปิดโฟลเดอร์") { vm.openLocalItem(item) }
                    } else {
                        Button("เปิดไฟล์") { vm.openLocalItem(item) }
                    }
                    Button("แสดงใน Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([item.url])
                    }
                    Divider()
                    Button("คัดลอกไป Android →") {
                        vm.selectedLocalIDs.insert(item.id)
                        vm.copyMacToAndroid(isMove: false)
                    }
                    .disabled(vm.connectedDevice == nil || vm.transferState.isActive)

                    Button("ย้ายไป Android →") {
                        vm.selectedLocalIDs.insert(item.id)
                        vm.copyMacToAndroid(isMove: true)
                    }
                    .disabled(vm.connectedDevice == nil || vm.transferState.isActive)

                    Divider()
                    Button("เปลี่ยนชื่อ...") {
                        vm.activeSheet = .renameLocal(item: item)
                    }
                    Button("ย้ายลงถังขยะ", role: .destructive) {
                        vm.selectedLocalIDs = [item.id]
                        vm.requestDeleteSelected(in: .mac)
                    }
                }
                .tag(item.id)
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }

    private func handleAndroidDrop(providers: [NSItemProvider], destination: URL) -> Bool {
        let prefix = "aconnect-android-ids:"
        var handled = false
        for provider in providers {
            if provider.canLoadObject(ofClass: NSString.self) {
                handled = true
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    guard let str = object as? String, str.hasPrefix(prefix) else { return }
                    let rawList = str.dropFirst(prefix.count).split(separator: ",")
                    let ids = rawList.compactMap { UInt32($0) }
                    if !ids.isEmpty {
                        Task { @MainActor in
                            vm.handleDropAndroidIDsToMac(ids, destinationFolder: destination, isMove: false)
                        }
                    }
                }
            }
        }
        return handled
    }
}
