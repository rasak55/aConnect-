import Foundation
import SwiftUI
import AppKit

enum ActivePane {
    case mac
    case android
}

enum ModalSheet: Identifiable {
    case newFolder(pane: ActivePane)
    case renameLocal(item: LocalFileItem)
    case renameAndroid(item: AndroidFileItem)

    var id: String {
        switch self {
        case .newFolder(let pane): return "newFolder-\(pane)"
        case .renameLocal(let item): return "renameLocal-\(item.id.path)"
        case .renameAndroid(let item): return "renameAndroid-\(item.id)"
        }
    }
}

struct DeleteConfirmation: Identifiable {
    let id = UUID()
    let pane: ActivePane
    let count: Int
    let itemNames: [String]
}

@MainActor
final class AppViewModel: ObservableObject {
    // Services
    private let mtpService = MTPService()
    private let localService = LocalFileService()
    private var usbMonitor: USBHotPlugMonitor?

    // Local (Mac) State
    @Published var currentLocalURL: URL
    @Published var localItems: [LocalFileItem] = []
    @Published var selectedLocalIDs: Set<URL> = []
    @Published var localSearchText: String = ""
    @Published var localSortField: FileSortField = .name
    @Published var localSortAscending: Bool = true
    @Published var showHiddenLocalFiles: Bool = false
    @Published var quickLocations: [LocalFileService.QuickLocation] = []

    // Android (MTP) State
    @Published var detectedDevices: [DetectedUSBDevice] = []
    @Published var connectedDevice: ConnectedAndroidDevice?
    @Published var selectedStorageId: UInt32?
    @Published var androidBreadcrumbs: [AndroidBreadcrumb] = []
    @Published var androidItems: [AndroidFileItem] = []
    @Published var selectedAndroidIDs: Set<UInt32> = []
    @Published var androidSearchText: String = ""
    @Published var androidSortField: FileSortField = .name
    @Published var androidSortAscending: Bool = true
    @Published var showHiddenAndroidFiles: Bool = false
    @Published var isScanningDevices: Bool = false
    @Published var isLoadingAndroidFiles: Bool = false
    @Published var connectionError: String?

    // Transfer & UI State
    @Published var transferState = TransferProgressState()
    @Published var activeSheet: ModalSheet?
    @Published var pendingDelete: DeleteConfirmation?
    @Published var statusBanner: String?
    @Published var errorAlertMessage: String?

    var currentAndroidParentId: UInt32 {
        androidBreadcrumbs.last?.id ?? MTPService.rootParentId
    }

    var currentStorage: AndroidStorage? {
        guard let id = selectedStorageId else { return connectedDevice?.storages.first }
        return connectedDevice?.storages.first(where: { $0.id == id })
    }

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.currentLocalURL = home
        self.quickLocations = localService.quickLocations()
        loadLocalDirectory()

        usbMonitor = USBHotPlugMonitor { [weak self] in
            Task { @MainActor [weak self] in
                await self?.handleUSBChangeEvent()
            }
        }
        usbMonitor?.start()

        Task {
            await scanAndAutoConnect()
        }
    }

    deinit {
        usbMonitor?.stop()
    }

    // MARK: - Computed Filtered & Sorted Lists

    var displayedLocalItems: [LocalFileItem] {
        let filtered = localSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? localItems
            : localItems.filter { $0.name.localizedCaseInsensitiveContains(localSearchText) }
        return sortLocal(filtered)
    }

    var displayedAndroidItems: [AndroidFileItem] {
        let visible = showHiddenAndroidFiles
            ? androidItems
            : androidItems.filter { !$0.name.hasPrefix(".") }
        let filtered = androidSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? visible
            : visible.filter { $0.name.localizedCaseInsensitiveContains(androidSearchText) }
        return sortAndroid(filtered)
    }

    // MARK: - Selection Helpers (Select All / Deselect All / Toggle Single)

    var isAllLocalSelected: Bool {
        let visible = displayedLocalItems
        return !visible.isEmpty && visible.allSatisfy { selectedLocalIDs.contains($0.id) }
    }

    var isAllAndroidSelected: Bool {
        let visible = displayedAndroidItems
        return !visible.isEmpty && visible.allSatisfy { selectedAndroidIDs.contains($0.id) }
    }

    func toggleSelectAllLocal() {
        let visibleIDs = Set(displayedLocalItems.map(\.id))
        if isAllLocalSelected {
            selectedLocalIDs.subtract(visibleIDs)
        } else {
            selectedLocalIDs.formUnion(visibleIDs)
        }
    }

    func clearLocalSelection() {
        selectedLocalIDs.removeAll()
    }

    func toggleLocalSelection(_ id: URL) {
        if selectedLocalIDs.contains(id) {
            selectedLocalIDs.remove(id)
        } else {
            selectedLocalIDs.insert(id)
        }
    }

    func toggleSelectAllAndroid() {
        let visibleIDs = Set(displayedAndroidItems.map(\.id))
        if isAllAndroidSelected {
            selectedAndroidIDs.subtract(visibleIDs)
        } else {
            selectedAndroidIDs.formUnion(visibleIDs)
        }
    }

    func clearAndroidSelection() {
        selectedAndroidIDs.removeAll()
    }

    func toggleAndroidSelection(_ id: UInt32) {
        if selectedAndroidIDs.contains(id) {
            selectedAndroidIDs.remove(id)
        } else {
            selectedAndroidIDs.insert(id)
        }
    }

    private func sortLocal(_ items: [LocalFileItem]) -> [LocalFileItem] {
        items.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            let result: Bool
            switch localSortField {
            case .name:
                result = a.name.localizedStandardCompare(b.name) == .orderedAscending
            case .size:
                result = a.size < b.size
            case .date:
                result = (a.modificationDate ?? .distantPast) < (b.modificationDate ?? .distantPast)
            }
            return localSortAscending ? result : !result
        }
    }

    private func sortAndroid(_ items: [AndroidFileItem]) -> [AndroidFileItem] {
        items.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            let result: Bool
            switch androidSortField {
            case .name:
                result = a.name.localizedStandardCompare(b.name) == .orderedAscending
            case .size:
                result = a.size < b.size
            case .date:
                result = (a.modificationDate ?? .distantPast) < (b.modificationDate ?? .distantPast)
            }
            return androidSortAscending ? result : !result
        }
    }

    // MARK: - Local (Mac) Navigation & Operations

    func loadLocalDirectory() {
        do {
            localItems = try localService.listDirectory(at: currentLocalURL, showHidden: showHiddenLocalFiles)
            selectedLocalIDs = selectedLocalIDs.filter { id in localItems.contains(where: { $0.id == id }) }
        } catch {
            errorAlertMessage = "ไม่สามารถเปิดโฟลเดอร์ Mac ได้: \(error.localizedDescription)"
        }
    }

    func navigateLocal(to url: URL) {
        currentLocalURL = url
        selectedLocalIDs.removeAll()
        localSearchText = ""
        loadLocalDirectory()
    }

    func navigateLocalUp() {
        let std = currentLocalURL.standardizedFileURL
        guard std.path != "/" else { return }
        navigateLocal(to: std.deletingLastPathComponent().standardizedFileURL)
    }

    func openLocalItem(_ item: LocalFileItem) {
        if item.isDirectory {
            navigateLocal(to: item.url)
        } else {
            NSWorkspace.shared.open(item.url)
        }
    }

    func revealSelectedLocalInFinder() {
        let urls = selectedLocalIDs.isEmpty ? [currentLocalURL] : Array(selectedLocalIDs)
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    var localBreadcrumbURLs: [URL] {
        let components = currentLocalURL.standardizedFileURL.pathComponents
        var result: [URL] = []
        var cur = URL(fileURLWithPath: "/")
        for comp in components {
            if comp == "/" {
                result.append(cur)
            } else {
                cur = cur.appendingPathComponent(comp)
                result.append(cur)
            }
        }
        return result.isEmpty ? [URL(fileURLWithPath: "/")] : result
    }

    // MARK: - Android (USB MTP) Connection & Navigation

    func handleUSBChangeEvent() async {
        // Don't interrupt active transfer
        if transferState.isActive { return }
        await scanAndAutoConnect()
    }

    func scanAndAutoConnect() async {
        isScanningDevices = true
        connectionError = nil
        defer { isScanningDevices = false }

        let found = await mtpService.detectDevices()
        detectedDevices = found

        if found.isEmpty {
            if connectedDevice != nil {
                await mtpService.disconnect()
                clearAndroidState()
                showStatus("ถอดการเชื่อมต่ออุปกรณ์ Android แล้ว")
            }
            return
        }

        // If already connected to one of the detected devices, just refresh storages/list
        if let current = connectedDevice, found.contains(where: { $0.id == current.rawDevice.id }) {
            return
        }

        // Auto-connect to the first detected Android device
        await connectToDevice(found[0])
    }

    func releaseUSBAndReconnect() async {
        showStatus("กำลังเคลียร์โปรเซส USB ของ macOS และเชื่อมต่อใหม่...")
        await mtpService.disconnect()
        clearAndroidState()
        await Task.detached(priority: .userInitiated) {
            MTPService.releaseConflictingMacUSBHelpers()
        }.value
        try? await Task.sleep(nanoseconds: 600_000_000)
        await scanAndAutoConnect()
    }

    func connectToDevice(_ rawDevice: DetectedUSBDevice) async {
        isScanningDevices = true
        connectionError = nil
        defer { isScanningDevices = false }

        do {
            let device = try await mtpService.connect(to: rawDevice)
            connectedDevice = device
            if let firstStorage = device.storages.first {
                selectedStorageId = firstStorage.id
                androidBreadcrumbs = [AndroidBreadcrumb(id: MTPService.rootParentId, name: firstStorage.description)]
                await loadAndroidDirectory()
            } else {
                selectedStorageId = nil
                androidBreadcrumbs = []
                androidItems = []
                connectionError = "เชื่อมต่อ \(device.title) แล้ว แต่ไม่พบพื้นที่จัดเก็บข้อมูล กรุณาปลดล็อกหน้าจอมือถือและเลือกโหมด 'File Transfer (MTP)'"
            }
            showStatus("เชื่อมต่อ \(device.title) สำเร็จ")
        } catch {
            clearAndroidState()
            connectionError = error.localizedDescription
        }
    }

    func disconnectDevice() async {
        await mtpService.disconnect()
        clearAndroidState()
        showStatus("ตัดการเชื่อมต่ออุปกรณ์ Android แล้ว")
    }

    private func clearAndroidState() {
        connectedDevice = nil
        selectedStorageId = nil
        androidBreadcrumbs = []
        androidItems = []
        selectedAndroidIDs = []
        androidSearchText = ""
    }

    func selectStorage(_ storage: AndroidStorage) async {
        selectedStorageId = storage.id
        androidBreadcrumbs = [AndroidBreadcrumb(id: MTPService.rootParentId, name: storage.description)]
        selectedAndroidIDs.removeAll()
        androidSearchText = ""
        await loadAndroidDirectory()
    }

    func loadAndroidDirectory() async {
        guard let storageId = selectedStorageId else { return }
        isLoadingAndroidFiles = true
        defer { isLoadingAndroidFiles = false }

        do {
            let items = try await mtpService.listFiles(storageId: storageId, parentId: currentAndroidParentId)
            androidItems = items
            selectedAndroidIDs = selectedAndroidIDs.filter { id in items.contains(where: { $0.id == id }) }
        } catch {
            errorAlertMessage = "ไม่สามารถอ่านรายการไฟล์บน Android ได้: \(error.localizedDescription)"
        }
    }

    func refreshAndroidStorageInfo() async {
        guard let current = connectedDevice else { return }
        if let storages = try? await mtpService.refreshStorages() {
            connectedDevice = ConnectedAndroidDevice(
                rawDevice: current.rawDevice,
                friendlyName: current.friendlyName,
                modelName: current.modelName,
                manufacturerName: current.manufacturerName,
                batteryLevel: current.batteryLevel,
                storages: storages
            )
        }
    }

    func openAndroidItem(_ item: AndroidFileItem) async {
        guard item.isDirectory else { return }
        androidBreadcrumbs.append(AndroidBreadcrumb(id: item.id, name: item.name))
        selectedAndroidIDs.removeAll()
        androidSearchText = ""
        await loadAndroidDirectory()
    }

    func navigateAndroidToBreadcrumb(_ crumb: AndroidBreadcrumb) async {
        guard let idx = androidBreadcrumbs.firstIndex(of: crumb) else { return }
        androidBreadcrumbs = Array(androidBreadcrumbs.prefix(through: idx))
        selectedAndroidIDs.removeAll()
        androidSearchText = ""
        await loadAndroidDirectory()
    }

    func navigateAndroidUp() async {
        guard androidBreadcrumbs.count > 1 else { return }
        androidBreadcrumbs.removeLast()
        selectedAndroidIDs.removeAll()
        androidSearchText = ""
        await loadAndroidDirectory()
    }

    // MARK: - Copy / Move Transfers

    var canTransferMacToAndroid: Bool {
        connectedDevice != nil && selectedStorageId != nil && !selectedLocalIDs.isEmpty && !transferState.isActive
    }

    var canTransferAndroidToMac: Bool {
        connectedDevice != nil && selectedStorageId != nil && !selectedAndroidIDs.isEmpty && !transferState.isActive
    }

    func copyMacToAndroid(isMove: Bool) {
        let urls = localItems.filter { selectedLocalIDs.contains($0.id) }.map(\.url)
        guard !urls.isEmpty, let storageId = selectedStorageId else { return }
        startUpload(urls: urls, storageId: storageId, targetParentId: currentAndroidParentId, isMove: isMove)
    }

    func copyAndroidToMac(isMove: Bool) {
        let items = androidItems.filter { selectedAndroidIDs.contains($0.id) }
        guard !items.isEmpty else { return }
        startDownload(items: items, destinationFolder: currentLocalURL, isMove: isMove)
    }

    func handleDropLocalURLsToAndroid(_ urls: [URL], targetFolderId: UInt32? = nil, isMove: Bool = false) {
        guard let storageId = selectedStorageId, !transferState.isActive, !urls.isEmpty else { return }
        let parentId = targetFolderId ?? currentAndroidParentId
        startUpload(urls: urls, storageId: storageId, targetParentId: parentId, isMove: isMove)
    }

    func handleDropAndroidIDsToMac(_ objectIds: [UInt32], destinationFolder: URL? = nil, isMove: Bool = false) {
        guard !transferState.isActive, !objectIds.isEmpty else { return }
        let items = androidItems.filter { objectIds.contains($0.id) }
        guard !items.isEmpty else { return }
        startDownload(items: items, destinationFolder: destinationFolder ?? currentLocalURL, isMove: isMove)
    }

    private func startUpload(urls: [URL], storageId: UInt32, targetParentId: UInt32, isMove: Bool) {
        transferState = TransferProgressState(
            isActive: true,
            direction: .macToAndroid,
            mode: isMove ? .move : .copy,
            currentFileName: urls.first?.lastPathComponent ?? "",
            completedItems: 0,
            totalItems: urls.count,
            currentFileSent: 0,
            currentFileTotal: 0,
            isCancelling: false
        )

        Task {
            do {
                try await mtpService.uploadItems(
                    urls: urls,
                    storageId: storageId,
                    parentId: targetParentId,
                    isMove: isMove
                ) { [weak self] fileName, done, total, sent, totalBytes in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.transferState.currentFileName = fileName
                        self.transferState.completedItems = done
                        self.transferState.totalItems = total
                        self.transferState.currentFileSent = sent
                        self.transferState.currentFileTotal = totalBytes
                    }
                }
                transferState.isActive = false
                if isMove { loadLocalDirectory() }
                await loadAndroidDirectory()
                await refreshAndroidStorageInfo()
                showStatus(isMove ? "ย้ายไฟล์ไปยัง Android สำเร็จ" : "คัดลอกไฟล์ไปยัง Android สำเร็จ")
            } catch {
                transferState.isActive = false
                if let mtpErr = error as? MTPError, case .cancelled = mtpErr {
                    showStatus("ยกเลิกการโอนย้ายแล้ว")
                } else {
                    errorAlertMessage = error.localizedDescription
                }
                loadLocalDirectory()
                await loadAndroidDirectory()
            }
        }
    }

    private func startDownload(items: [AndroidFileItem], destinationFolder: URL, isMove: Bool) {
        transferState = TransferProgressState(
            isActive: true,
            direction: .androidToMac,
            mode: isMove ? .move : .copy,
            currentFileName: items.first?.name ?? "",
            completedItems: 0,
            totalItems: items.count,
            currentFileSent: 0,
            currentFileTotal: 0,
            isCancelling: false
        )

        Task {
            do {
                try await mtpService.downloadItems(
                    items: items,
                    destinationFolder: destinationFolder,
                    isMove: isMove
                ) { [weak self] fileName, done, total, sent, totalBytes in
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.transferState.currentFileName = fileName
                        self.transferState.completedItems = done
                        self.transferState.totalItems = total
                        self.transferState.currentFileSent = sent
                        self.transferState.currentFileTotal = totalBytes
                    }
                }
                transferState.isActive = false
                loadLocalDirectory()
                if isMove {
                    await loadAndroidDirectory()
                    await refreshAndroidStorageInfo()
                }
                showStatus(isMove ? "ย้ายไฟล์มายัง Mac สำเร็จ" : "คัดลอกไฟล์มายัง Mac สำเร็จ")
            } catch {
                transferState.isActive = false
                if let mtpErr = error as? MTPError, case .cancelled = mtpErr {
                    showStatus("ยกเลิกการโอนย้ายแล้ว")
                } else {
                    errorAlertMessage = error.localizedDescription
                }
                loadLocalDirectory()
                await loadAndroidDirectory()
            }
        }
    }

    func cancelTransfer() {
        transferState.isCancelling = true
        mtpService.cancelTransfer()
    }

    // MARK: - Create Folder / Rename / Delete

    func createFolder(name: String, in pane: ActivePane) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        switch pane {
        case .mac:
            do {
                _ = try localService.createFolder(named: trimmed, in: currentLocalURL)
                loadLocalDirectory()
                showStatus("สร้างโฟลเดอร์ '\(trimmed)' บน Mac แล้ว")
            } catch {
                errorAlertMessage = "สร้างโฟลเดอร์ไม่สำเร็จ: \(error.localizedDescription)"
            }
        case .android:
            guard let storageId = selectedStorageId else { return }
            do {
                _ = try await mtpService.createFolder(name: trimmed, storageId: storageId, parentId: currentAndroidParentId)
                await loadAndroidDirectory()
                showStatus("สร้างโฟลเดอร์ '\(trimmed)' บน Android แล้ว")
            } catch {
                errorAlertMessage = error.localizedDescription
            }
        }
    }

    func renameLocal(item: LocalFileItem, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != item.name else { return }
        do {
            _ = try localService.renameItem(at: item.url, to: trimmed)
            loadLocalDirectory()
            showStatus("เปลี่ยนชื่อเป็น '\(trimmed)' แล้ว")
        } catch {
            errorAlertMessage = "เปลี่ยนชื่อไม่สำเร็จ: \(error.localizedDescription)"
        }
    }

    func renameAndroid(item: AndroidFileItem, newName: String) async {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != item.name else { return }
        do {
            try await mtpService.renameObject(objectId: item.id, newName: trimmed)
            await loadAndroidDirectory()
            showStatus("เปลี่ยนชื่อบน Android เป็น '\(trimmed)' แล้ว")
        } catch {
            errorAlertMessage = error.localizedDescription
        }
    }

    func requestDeleteSelected(in pane: ActivePane) {
        switch pane {
        case .mac:
            let selected = localItems.filter { selectedLocalIDs.contains($0.id) }
            guard !selected.isEmpty else { return }
            pendingDelete = DeleteConfirmation(pane: .mac, count: selected.count, itemNames: selected.map(\.name))
        case .android:
            let selected = androidItems.filter { selectedAndroidIDs.contains($0.id) }
            guard !selected.isEmpty else { return }
            pendingDelete = DeleteConfirmation(pane: .android, count: selected.count, itemNames: selected.map(\.name))
        }
    }

    func confirmDelete() async {
        guard let pending = pendingDelete else { return }
        pendingDelete = nil

        switch pending.pane {
        case .mac:
            let urls = localItems.filter { selectedLocalIDs.contains($0.id) }.map(\.url)
            do {
                try localService.deleteItems(urls, moveToTrash: true)
                selectedLocalIDs.removeAll()
                loadLocalDirectory()
                showStatus("ย้าย \(urls.count) รายการลงถังขยะแล้ว")
            } catch {
                errorAlertMessage = "ลบไฟล์ไม่สำเร็จ: \(error.localizedDescription)"
            }
        case .android:
            let items = androidItems.filter { selectedAndroidIDs.contains($0.id) }
            do {
                try await mtpService.deleteItems(items)
                selectedAndroidIDs.removeAll()
                await loadAndroidDirectory()
                await refreshAndroidStorageInfo()
                showStatus("ลบ \(items.count) รายการบน Android แล้ว")
            } catch {
                errorAlertMessage = error.localizedDescription
            }
        }
    }

    // MARK: - Status Banner

    func showStatus(_ text: String) {
        statusBanner = text
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            if statusBanner == text {
                statusBanner = nil
            }
        }
    }
}
