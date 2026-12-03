import Foundation
import CLibMTP

enum MTPError: LocalizedError {
    case notConnected
    case cancelled
    case operationFailed(String)

    var errorDescription: String? {
        switch self {
        case .notConnected:
            return "ยังไม่ได้เชื่อมต่ออุปกรณ์ Android"
        case .cancelled:
            return "ยกเลิกการโอนย้ายไฟล์แล้ว"
        case .operationFailed(let message):
            return message
        }
    }
}

final class MTPService: @unchecked Sendable {
    static let rootParentId: UInt32 = 0xFFFF_FFFF

    private let queue = DispatchQueue(label: "com.aconnectplus.mtp.serial", qos: .userInitiated)
    private var handle: OpaquePointer?

    private let cancelLock = NSLock()
    private var _isCancelled = false

    init() {
        queue.sync {
            mtp_bridge_init()
        }
    }

    deinit {
        if let h = handle {
            mtp_close_device(h)
        }
    }

    var isCancelled: Bool {
        cancelLock.lock()
        defer { cancelLock.unlock() }
        return _isCancelled
    }

    func resetCancel() {
        cancelLock.lock()
        _isCancelled = false
        cancelLock.unlock()
    }

    func cancelTransfer() {
        cancelLock.lock()
        _isCancelled = true
        cancelLock.unlock()
    }

    // MARK: - Device Detection & Connection

    func detectDevices() async -> [DetectedUSBDevice] {
        await withCheckedContinuation { continuation in
            queue.async {
                var rawPtr: UnsafeMutablePointer<MTPRawDeviceInfo>?
                var count: Int32 = 0
                let ret = mtp_detect_raw_devices(&rawPtr, &count)
                guard ret == 0, let ptr = rawPtr, count > 0 else {
                    continuation.resume(returning: [])
                    return
                }
                defer { mtp_free_raw_devices(ptr, count) }

                var results: [DetectedUSBDevice] = []
                results.reserveCapacity(Int(count))
                for i in 0..<Int(count) {
                    let item = ptr[i]
                    let vendor = item.vendor.map { String(cString: $0) } ?? "Android"
                    let product = item.product.map { String(cString: $0) } ?? "MTP Device"
                    results.append(DetectedUSBDevice(
                        busLocation: item.bus_location,
                        devnum: item.devnum,
                        vendorId: item.vendor_id,
                        productId: item.product_id,
                        vendor: vendor,
                        product: product
                    ))
                }
                continuation.resume(returning: results)
            }
        }
    }

    func connect(to rawDevice: DetectedUSBDevice) async throws -> ConnectedAndroidDevice {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self else { return }
                if let existing = self.handle {
                    mtp_close_device(existing)
                    self.handle = nil
                }

                var errPtr: UnsafeMutablePointer<CChar>?
                guard let newHandle = mtp_open_device(rawDevice.busLocation, rawDevice.devnum, &errPtr) else {
                    let msg = errPtr.map { String(cString: $0) } ?? "ไม่สามารถเชื่อมต่ออุปกรณ์ได้"
                    if let errPtr { mtp_free_string(errPtr) }
                    continuation.resume(throwing: MTPError.operationFailed(msg))
                    return
                }
                self.handle = newHandle

                var details = MTPDeviceDetails()
                var friendly = ""
                var model = ""
                var manufacturer = ""
                var battery: Int? = nil

                if mtp_get_device_details(newHandle, &details) == 0 {
                    friendly = details.friendly_name.map { String(cString: $0) } ?? ""
                    model = details.model_name.map { String(cString: $0) } ?? ""
                    manufacturer = details.manufacturer_name.map { String(cString: $0) } ?? ""
                    if details.battery_level >= 0 {
                        battery = Int(details.battery_level)
                    }
                    mtp_free_device_details(&details)
                }

                let storages = self.fetchStoragesSync(handle: newHandle)
                let connected = ConnectedAndroidDevice(
                    rawDevice: rawDevice,
                    friendlyName: friendly,
                    modelName: model,
                    manufacturerName: manufacturer,
                    batteryLevel: battery,
                    storages: storages
                )
                continuation.resume(returning: connected)
            }
        }
    }

    func disconnect() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async { [weak self] in
                if let h = self?.handle {
                    mtp_close_device(h)
                    self?.handle = nil
                }
                continuation.resume()
            }
        }
    }

    func refreshStorages() async throws -> [AndroidStorage] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }
                let storages = self.fetchStoragesSync(handle: h)
                continuation.resume(returning: storages)
            }
        }
    }

    private func fetchStoragesSync(handle: OpaquePointer) -> [AndroidStorage] {
        var ptr: UnsafeMutablePointer<MTPStorageInfo>?
        var count: Int32 = 0
        guard mtp_get_storages(handle, &ptr, &count) == 0, let ptr, count > 0 else {
            return []
        }
        defer { mtp_free_storages(ptr, count) }

        var list: [AndroidStorage] = []
        list.reserveCapacity(Int(count))
        for i in 0..<Int(count) {
            let s = ptr[i]
            let desc = s.description.map { String(cString: $0) } ?? "Storage \(i + 1)"
            list.append(AndroidStorage(
                id: s.id,
                description: desc,
                maxCapacity: s.max_capacity,
                freeSpace: s.free_space
            ))
        }
        return list
    }

    // MARK: - File Listing

    func listFiles(storageId: UInt32, parentId: UInt32) async throws -> [AndroidFileItem] {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }
                let items = self.listFilesSync(handle: h, storageId: storageId, parentId: parentId)
                continuation.resume(returning: items)
            }
        }
    }

    private func listFilesSync(handle: OpaquePointer, storageId: UInt32, parentId: UInt32) -> [AndroidFileItem] {
        var ptr: UnsafeMutablePointer<MTPFileEntry>?
        var count: Int32 = 0
        guard mtp_list_files(handle, storageId, parentId, &ptr, &count) == 0, let ptr, count > 0 else {
            return []
        }
        defer { mtp_free_files(ptr, count) }

        var items: [AndroidFileItem] = []
        items.reserveCapacity(Int(count))
        for i in 0..<Int(count) {
            let e = ptr[i]
            let name = e.filename.map { String(cString: $0) } ?? ""
            let modDate: Date? = e.modification_date > 0 ? Date(timeIntervalSince1970: TimeInterval(e.modification_date)) : nil
            items.append(AndroidFileItem(
                id: e.item_id,
                parentId: e.parent_id,
                storageId: e.storage_id,
                name: name,
                isDirectory: e.is_folder,
                size: e.filesize,
                modificationDate: modDate
            ))
        }
        return items
    }

    // MARK: - Folder / Rename / Delete / Move

    func createFolder(name: String, storageId: UInt32, parentId: UInt32) async throws -> UInt32 {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }
                var errPtr: UnsafeMutablePointer<CChar>?
                let newId = mtp_create_folder(h, storageId, parentId, name, &errPtr)
                if newId == 0 {
                    let msg = errPtr.map { String(cString: $0) } ?? "ไม่สามารถสร้างโฟลเดอร์ได้"
                    if let errPtr { mtp_free_string(errPtr) }
                    continuation.resume(throwing: MTPError.operationFailed(msg))
                } else {
                    continuation.resume(returning: newId)
                }
            }
        }
    }

    func renameObject(objectId: UInt32, newName: String) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }
                var errPtr: UnsafeMutablePointer<CChar>?
                let ret = mtp_rename_object(h, objectId, newName, &errPtr)
                if ret != 0 {
                    let msg = errPtr.map { String(cString: $0) } ?? "ไม่สามารถเปลี่ยนชื่อได้"
                    if let errPtr { mtp_free_string(errPtr) }
                    continuation.resume(throwing: MTPError.operationFailed(msg))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func moveObject(objectId: UInt32, storageId: UInt32, newParentId: UInt32) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }
                var errPtr: UnsafeMutablePointer<CChar>?
                let ret = mtp_move_object(h, objectId, storageId, newParentId, &errPtr)
                if ret != 0 {
                    let msg = errPtr.map { String(cString: $0) } ?? "ไม่สามารถย้ายไฟล์ได้"
                    if let errPtr { mtp_free_string(errPtr) }
                    continuation.resume(throwing: MTPError.operationFailed(msg))
                } else {
                    continuation.resume()
                }
            }
        }
    }

    func deleteItems(_ items: [AndroidFileItem]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }
                do {
                    for item in items {
                        try self.deleteRecursiveSync(handle: h, item: item)
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func deleteRecursiveSync(handle: OpaquePointer, item: AndroidFileItem) throws {
        if item.isDirectory {
            let children = listFilesSync(handle: handle, storageId: item.storageId, parentId: item.id)
            for child in children {
                try deleteRecursiveSync(handle: handle, item: child)
            }
        }
        var errPtr: UnsafeMutablePointer<CChar>?
        let ret = mtp_delete_object(handle, item.id, &errPtr)
        if ret != 0 {
            let msg = errPtr.map { String(cString: $0) } ?? "ลบไม่สำเร็จ: \(item.name)"
            if let errPtr { mtp_free_string(errPtr) }
            throw MTPError.operationFailed(msg)
        }
    }

    // MARK: - Upload (Mac -> Android)

    typealias TransferProgressUpdate = @Sendable (_ fileName: String, _ completedItems: Int, _ totalItems: Int, _ sent: UInt64, _ total: UInt64) -> Void

    private final class CallbackBox {
        let isCancelled: () -> Bool
        let onProgress: (UInt64, UInt64) -> Void
        init(isCancelled: @escaping () -> Bool, onProgress: @escaping (UInt64, UInt64) -> Void) {
            self.isCancelled = isCancelled
            self.onProgress = onProgress
        }
    }

    private static let cProgressCallback: MTPProgressCallback = { sent, total, ctx in
        guard let ctx else { return 0 }
        let box = Unmanaged<CallbackBox>.fromOpaque(ctx).takeUnretainedValue()
        if box.isCancelled() {
            return 1 // Non-zero cancels libmtp transfer
        }
        box.onProgress(sent, total)
        return 0
    }

    func uploadItems(
        urls: [URL],
        storageId: UInt32,
        parentId: UInt32,
        isMove: Bool,
        onProgress: @escaping TransferProgressUpdate
    ) async throws {
        resetCancel()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }

                // Count total files to transfer
                let totalFiles = self.countLocalFiles(urls: urls)
                var completedFiles = 0

                do {
                    for url in urls {
                        if self.isCancelled { throw MTPError.cancelled }
                        try self.uploadURLRecursiveSync(
                            handle: h,
                            url: url,
                            storageId: storageId,
                            parentId: parentId,
                            completedFiles: &completedFiles,
                            totalFiles: max(1, totalFiles),
                            onProgress: onProgress
                        )
                        if isMove {
                            if self.isCancelled { throw MTPError.cancelled }
                            try FileManager.default.removeItem(at: url)
                        }
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func countLocalFiles(urls: [URL]) -> Int {
        let fm = FileManager.default
        var total = 0
        for url in urls {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { continue }
            if isDir.boolValue {
                if let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
                    for case let fileURL as URL in enumerator {
                        let res = try? fileURL.resourceValues(forKeys: [.isDirectoryKey])
                        if res?.isDirectory != true {
                            total += 1
                        }
                    }
                }
            } else {
                total += 1
            }
        }
        return total
    }

    private func uploadURLRecursiveSync(
        handle: OpaquePointer,
        url: URL,
        storageId: UInt32,
        parentId: UInt32,
        completedFiles: inout Int,
        totalFiles: Int,
        onProgress: @escaping TransferProgressUpdate
    ) throws {
        if isCancelled { throw MTPError.cancelled }
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else { return }

        if isDir.boolValue {
            let folderName = url.lastPathComponent
            // Check if folder already exists in parentId
            let existing = listFilesSync(handle: handle, storageId: storageId, parentId: parentId)
            let folderId: UInt32
            if let match = existing.first(where: { $0.isDirectory && $0.name == folderName }) {
                folderId = match.id
            } else {
                var errPtr: UnsafeMutablePointer<CChar>?
                let created = mtp_create_folder(handle, storageId, parentId, folderName, &errPtr)
                if created == 0 {
                    let msg = errPtr.map { String(cString: $0) } ?? "ไม่สามารถสร้างโฟลเดอร์ \(folderName)"
                    if let errPtr { mtp_free_string(errPtr) }
                    throw MTPError.operationFailed(msg)
                }
                folderId = created
            }

            let children = (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for child in children {
                try uploadURLRecursiveSync(
                    handle: handle,
                    url: child,
                    storageId: storageId,
                    parentId: folderId,
                    completedFiles: &completedFiles,
                    totalFiles: totalFiles,
                    onProgress: onProgress
                )
            }
        } else {
            let attrs = try fm.attributesOfItem(atPath: url.path)
            let fileSize = (attrs[.size] as? NSNumber)?.uint64Value ?? 0
            let fileName = url.lastPathComponent
            let currentDone = completedFiles

            onProgress(fileName, currentDone, totalFiles, 0, fileSize)

            let box = CallbackBox(
                isCancelled: { [weak self] in self?.isCancelled ?? true },
                onProgress: { sent, total in
                    onProgress(fileName, currentDone, totalFiles, sent, total > 0 ? total : fileSize)
                }
            )
            let unmanaged = Unmanaged.passRetained(box)
            defer { unmanaged.release() }

            var newId: UInt32 = 0
            var errPtr: UnsafeMutablePointer<CChar>?
            let ret = mtp_upload_file(
                handle,
                storageId,
                parentId,
                url.path,
                fileName,
                fileSize,
                MTPService.cProgressCallback,
                unmanaged.toOpaque(),
                &newId,
                &errPtr
            )

            if isCancelled {
                if let errPtr { mtp_free_string(errPtr) }
                throw MTPError.cancelled
            }
            if ret != 0 {
                let msg = errPtr.map { String(cString: $0) } ?? "อัปโหลดไม่สำเร็จ: \(fileName)"
                if let errPtr { mtp_free_string(errPtr) }
                throw MTPError.operationFailed(msg)
            }

            completedFiles += 1
            onProgress(fileName, completedFiles, totalFiles, fileSize, fileSize)
        }
    }

    // MARK: - Download (Android -> Mac)

    func downloadItems(
        items: [AndroidFileItem],
        destinationFolder: URL,
        isMove: Bool,
        onProgress: @escaping TransferProgressUpdate
    ) async throws {
        resetCancel()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            queue.async { [weak self] in
                guard let self, let h = self.handle else {
                    continuation.resume(throwing: MTPError.notConnected)
                    return
                }

                let totalFiles = self.countAndroidFilesSync(handle: h, items: items)
                var completedFiles = 0

                do {
                    for item in items {
                        if self.isCancelled { throw MTPError.cancelled }
                        try self.downloadItemRecursiveSync(
                            handle: h,
                            item: item,
                            destinationFolder: destinationFolder,
                            completedFiles: &completedFiles,
                            totalFiles: max(1, totalFiles),
                            onProgress: onProgress
                        )
                        if isMove {
                            if self.isCancelled { throw MTPError.cancelled }
                            try self.deleteRecursiveSync(handle: h, item: item)
                        }
                    }
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func countAndroidFilesSync(handle: OpaquePointer, items: [AndroidFileItem]) -> Int {
        var total = 0
        for item in items {
            if item.isDirectory {
                let children = listFilesSync(handle: handle, storageId: item.storageId, parentId: item.id)
                total += countAndroidFilesSync(handle: handle, items: children)
            } else {
                total += 1
            }
        }
        return total
    }

    private func downloadItemRecursiveSync(
        handle: OpaquePointer,
        item: AndroidFileItem,
        destinationFolder: URL,
        completedFiles: inout Int,
        totalFiles: Int,
        onProgress: @escaping TransferProgressUpdate
    ) throws {
        if isCancelled { throw MTPError.cancelled }
        let fm = FileManager.default
        let targetURL = uniqueDestinationURL(in: destinationFolder, name: item.name, isDirectory: item.isDirectory)

        if item.isDirectory {
            try fm.createDirectory(at: targetURL, withIntermediateDirectories: true)
            let children = listFilesSync(handle: handle, storageId: item.storageId, parentId: item.id)
            for child in children {
                try downloadItemRecursiveSync(
                    handle: handle,
                    item: child,
                    destinationFolder: targetURL,
                    completedFiles: &completedFiles,
                    totalFiles: totalFiles,
                    onProgress: onProgress
                )
            }
        } else {
            let currentDone = completedFiles
            let fileName = item.name
            let fileSize = item.size

            onProgress(fileName, currentDone, totalFiles, 0, fileSize)

            let box = CallbackBox(
                isCancelled: { [weak self] in self?.isCancelled ?? true },
                onProgress: { sent, total in
                    onProgress(fileName, currentDone, totalFiles, sent, total > 0 ? total : fileSize)
                }
            )
            let unmanaged = Unmanaged.passRetained(box)
            defer { unmanaged.release() }

            var errPtr: UnsafeMutablePointer<CChar>?
            let ret = mtp_download_file(
                handle,
                item.id,
                targetURL.path,
                MTPService.cProgressCallback,
                unmanaged.toOpaque(),
                &errPtr
            )

            if isCancelled {
                try? fm.removeItem(at: targetURL)
                if let errPtr { mtp_free_string(errPtr) }
                throw MTPError.cancelled
            }
            if ret != 0 {
                try? fm.removeItem(at: targetURL)
                let msg = errPtr.map { String(cString: $0) } ?? "ดาวน์โหลดไม่สำเร็จ: \(fileName)"
                if let errPtr { mtp_free_string(errPtr) }
                throw MTPError.operationFailed(msg)
            }

            completedFiles += 1
            onProgress(fileName, completedFiles, totalFiles, fileSize, fileSize)
        }
    }

    private func uniqueDestinationURL(in folder: URL, name: String, isDirectory: Bool) -> URL {
        let fm = FileManager.default
        let candidate = folder.appendingPathComponent(name)
        if !fm.fileExists(atPath: candidate.path) || isDirectory {
            return candidate
        }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var index = 1
        while true {
            let newName = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            let next = folder.appendingPathComponent(newName)
            if !fm.fileExists(atPath: next.path) {
                return next
            }
            index += 1
        }
    }

    // MARK: - Helper to release macOS ptpcamera if it locks the USB device

    static func releaseConflictingMacUSBHelpers() {
        let targets = ["ptpcamera", "Android File Transfer Agent"]
        for procName in targets {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            task.arguments = ["-9", procName]
            task.standardOutput = Pipe()
            task.standardError = Pipe()
            try? task.run()
            task.waitUntilExit()
        }
    }
}
