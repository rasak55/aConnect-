import SwiftUI
import UniformTypeIdentifiers

struct AndroidPaneView: View {
    @EnvironmentObject var vm: AppViewModel
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            paneHeader

            if let device = vm.connectedDevice {
                if !device.storages.isEmpty {
                    storageBar(storages: device.storages)
                    breadcrumbBar
                    Divider()
                    androidFileList
                } else {
                    emptyGuideView(
                        icon: "lock.iphone",
                        title: "ไม่พบพื้นที่จัดเก็บข้อมูลบน \(device.title)",
                        subtitle: vm.connectionError ?? "กรุณาปลดล็อกหน้าจอมือถือ แล้วแตะการแจ้งเตือน USB เพื่อเลือกโหมด 'File Transfer (MTP)' จากนั้นกดค้นหาใหม่"
                    )
                }
            } else {
                emptyGuideView(
                    icon: "iphone.and.arrow.forward",
                    title: "เสียบสาย USB เชื่อมต่อเครื่อง Android",
                    subtitle: vm.connectionError ?? "1. เชื่อมต่อสาย USB เข้ากับ Mac\n2. ปลดล็อกหน้าจอมือถือ Android\n3. เลือกโหมด USB เป็น 'ถ่ายโอนไฟล์ (File Transfer / MTP)'\n\nแอปจะตรวจจับอุปกรณ์ให้อัตโนมัติทันที"
                )
            }
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.accentColor, lineWidth: isDropTargeted ? 3 : 0)
                .padding(2)
        )
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleFileURLDrop(providers: providers, targetFolderId: nil)
        }
    }

    private var paneHeader: some View {
        HStack(spacing: 8) {
            Label("Android", systemImage: "iphone")
                .font(.headline)

            Spacer()

            TextField("ค้นหา...", text: $vm.androidSearchText)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 160)
                .disabled(vm.connectedDevice == nil)

            Button {
                vm.toggleSelectAllAndroid()
            } label: {
                Image(systemName: vm.isAllAndroidSelected ? "checkmark.circle.fill" : "checkmark.circle")
                    .foregroundStyle(vm.isAllAndroidSelected ? Color.accentColor : Color.primary)
            }
            .disabled(vm.connectedDevice == nil || vm.displayedAndroidItems.isEmpty)
            .help(vm.isAllAndroidSelected ? "ยกเลิกเลือกทั้งหมด (Android)" : "เลือกทั้งหมด (Android)")

            Button {
                vm.showHiddenAndroidFiles.toggle()
            } label: {
                Image(systemName: vm.showHiddenAndroidFiles ? "eye" : "eye.slash")
                    .foregroundStyle(vm.showHiddenAndroidFiles ? Color.accentColor : Color.secondary)
            }
            .disabled(vm.connectedDevice == nil)
            .help(vm.showHiddenAndroidFiles ? "ซ่อนไฟล์ซ่อน (Hidden Files)" : "แสดงไฟล์ซ่อน (Hidden Files)")

            Menu {
                ForEach(FileSortField.allCases, id: \.self) { field in
                    Button {
                        if vm.androidSortField == field {
                            vm.androidSortAscending.toggle()
                        } else {
                            vm.androidSortField = field
                            vm.androidSortAscending = true
                        }
                    } label: {
                        HStack {
                            Text(field.rawValue)
                            if vm.androidSortField == field {
                                Image(systemName: vm.androidSortAscending ? "chevron.up" : "chevron.down")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .disabled(vm.connectedDevice == nil)

            Button {
                vm.activeSheet = .newFolder(pane: .android)
            } label: {
                Image(systemName: "folder.badge.plus")
            }
            .disabled(vm.connectedDevice == nil || vm.selectedStorageId == nil || vm.transferState.isActive)
            .help("สร้างโฟลเดอร์ใหม่บน Android")

            Button {
                vm.requestDeleteSelected(in: .android)
            } label: {
                Image(systemName: "trash")
            }
            .disabled(vm.selectedAndroidIDs.isEmpty || vm.transferState.isActive)
            .help("ลบไฟล์/โฟลเดอร์ที่เลือกบน Android")

            Button {
                Task {
                    await vm.loadAndroidDirectory()
                    await vm.refreshAndroidStorageInfo()
                }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .disabled(vm.connectedDevice == nil || vm.transferState.isActive)
            .help("รีเฟรชรายการไฟล์ Android")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func storageBar(storages: [AndroidStorage]) -> some View {
        HStack(spacing: 10) {
            if storages.count > 1 {
                Picker("", selection: Binding(
                    get: { vm.selectedStorageId ?? storages[0].id },
                    set: { newId in
                        if let target = storages.first(where: { $0.id == newId }) {
                            Task { await vm.selectStorage(target) }
                        }
                    }
                )) {
                    ForEach(storages) { s in
                        Text(s.description).tag(s.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 180)
            } else if let first = storages.first {
                Label(first.description, systemImage: "internaldrive")
                    .font(.caption)
                    .fontWeight(.medium)
            }

            if let storage = vm.currentStorage, storage.maxCapacity > 0 {
                ProgressView(value: storage.usedRatio)
                    .frame(maxWidth: 120)
                Text(storage.summaryText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var breadcrumbBar: some View {
        HStack(spacing: 4) {
            Button {
                Task { await vm.navigateAndroidUp() }
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.borderless)
            .disabled(vm.androidBreadcrumbs.count <= 1)
            .help("ย้อนกลับโฟลเดอร์ก่อนหน้า")

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(vm.androidBreadcrumbs) { crumb in
                        Button(crumb.name) {
                            Task { await vm.navigateAndroidToBreadcrumb(crumb) }
                        }
                        .buttonStyle(.plain)
                        .font(.caption)
                        .foregroundStyle(crumb == vm.androidBreadcrumbs.last ? .primary : .secondary)

                        if crumb != vm.androidBreadcrumbs.last {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }

            if vm.isLoadingAndroidFiles {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var androidFileList: some View {
        List(selection: $vm.selectedAndroidIDs) {
            ForEach(vm.displayedAndroidItems) { item in
                let isChecked = vm.selectedAndroidIDs.contains(item.id)
                HStack(spacing: 8) {
                    Button {
                        vm.toggleAndroidSelection(item.id)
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
                    if item.isDirectory {
                        Task { await vm.openAndroidItem(item) }
                    }
                }
                .onDrag {
                    let idsToDrag: [UInt32] = vm.selectedAndroidIDs.contains(item.id)
                        ? Array(vm.selectedAndroidIDs)
                        : [item.id]
                    let payload = "aconnect-android-ids:" + idsToDrag.map(String.init).joined(separator: ",")
                    return NSItemProvider(object: payload as NSString)
                }
                .contextMenu {
                    if item.isDirectory {
                        Button("เปิดโฟลเดอร์") {
                            Task { await vm.openAndroidItem(item) }
                        }
                        Divider()
                    }
                    Button("← คัดลอกมา Mac") {
                        vm.selectedAndroidIDs.insert(item.id)
                        vm.copyAndroidToMac(isMove: false)
                    }
                    .disabled(vm.transferState.isActive)

                    Button("← ย้ายมา Mac") {
                        vm.selectedAndroidIDs.insert(item.id)
                        vm.copyAndroidToMac(isMove: true)
                    }
                    .disabled(vm.transferState.isActive)

                    Divider()
                    Button("เปลี่ยนชื่อ...") {
                        vm.activeSheet = .renameAndroid(item: item)
                    }
                    .disabled(vm.transferState.isActive)

                    Button("ลบออกจาก Android", role: .destructive) {
                        vm.selectedAndroidIDs = [item.id]
                        vm.requestDeleteSelected(in: .android)
                    }
                    .disabled(vm.transferState.isActive)
                }
                .tag(item.id)
            }
        }
        .listStyle(.inset(alternatesRowBackgrounds: true))
    }

    private func emptyGuideView(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title3)
                .fontWeight(.semibold)
            Text(subtitle)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            HStack(spacing: 10) {
                Button("ค้นหาอุปกรณ์อีกครั้ง") {
                    Task { await vm.scanAndAutoConnect() }
                }
                .buttonStyle(.borderedProminent)

                Button("ปลดล็อก USB & เชื่อมต่อใหม่") {
                    Task { await vm.releaseUSBAndReconnect() }
                }
                .buttonStyle(.bordered)
            }
            .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func handleFileURLDrop(providers: [NSItemProvider], targetFolderId: UInt32?) -> Bool {
        guard vm.connectedDevice != nil, vm.selectedStorageId != nil else { return false }
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !fileProviders.isEmpty else { return false }

        let group = DispatchGroup()
        let lock = NSLock()
        var urls: [URL] = []

        for provider in fileProviders {
            group.enter()
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                defer { group.leave() }
                var resolvedURL: URL?
                if let data = item as? Data {
                    resolvedURL = URL(dataRepresentation: data, relativeTo: nil)
                } else if let url = item as? URL {
                    resolvedURL = url
                }
                if let url = resolvedURL {
                    lock.lock()
                    urls.append(url)
                    lock.unlock()
                }
            }
        }

        group.notify(queue: .main) {
            if !urls.isEmpty {
                vm.handleDropLocalURLsToAndroid(urls, targetFolderId: targetFolderId, isMove: false)
            }
        }
        return true
    }
}
