import Foundation

final class LocalFileService {
    private let fm = FileManager.default

    struct QuickLocation: Identifiable, Hashable {
        let id: URL
        let name: String
        let icon: String
    }

    func quickLocations() -> [QuickLocation] {
        let home = fm.homeDirectoryForCurrentUser
        let candidates: [(URL, String, String)] = [
            (home, "Home", "house"),
            (home.appendingPathComponent("Desktop"), "Desktop", "menubar.dock.rectangle"),
            (home.appendingPathComponent("Downloads"), "Downloads", "arrow.down.circle"),
            (home.appendingPathComponent("Documents"), "Documents", "doc.on.doc"),
            (home.appendingPathComponent("Pictures"), "Pictures", "photo.on.rectangle"),
            (home.appendingPathComponent("Movies"), "Movies", "film")
        ]
        return candidates
            .filter { fm.fileExists(atPath: $0.0.path) }
            .map { QuickLocation(id: $0.0, name: $0.1, icon: $0.2) }
    }

    func listDirectory(at url: URL, showHidden: Bool = false) throws -> [LocalFileItem] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey, .isHiddenKey]
        let options: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        let urls = try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: options)

        return urls.compactMap { itemURL in
            guard let values = try? itemURL.resourceValues(forKeys: Set(keys)) else { return nil }
            let isDir = values.isDirectory ?? false
            let size = UInt64(max(0, values.fileSize ?? 0))
            return LocalFileItem(
                id: itemURL,
                name: itemURL.lastPathComponent,
                isDirectory: isDir,
                size: size,
                modificationDate: values.contentModificationDate
            )
        }
    }

    func createFolder(named name: String, in parentURL: URL) throws -> URL {
        let newURL = parentURL.appendingPathComponent(name)
        try fm.createDirectory(at: newURL, withIntermediateDirectories: false)
        return newURL
    }

    func renameItem(at url: URL, to newName: String) throws -> URL {
        let newURL = url.deletingLastPathComponent().appendingPathComponent(newName)
        try fm.moveItem(at: url, to: newURL)
        return newURL
    }

    func deleteItems(_ urls: [URL], moveToTrash: Bool = true) throws {
        for url in urls {
            if moveToTrash {
                var resultingURL: NSURL?
                try fm.trashItem(at: url, resultingItemURL: &resultingURL)
            } else {
                try fm.removeItem(at: url)
            }
        }
    }

    func copyOrMoveItems(_ urls: [URL], to destinationFolder: URL, isMove: Bool) throws {
        for url in urls {
            let dest = uniqueURL(in: destinationFolder, name: url.lastPathComponent)
            if isMove {
                try fm.moveItem(at: url, to: dest)
            } else {
                try fm.copyItem(at: url, to: dest)
            }
        }
    }

    private func uniqueURL(in folder: URL, name: String) -> URL {
        let candidate = folder.appendingPathComponent(name)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var index = 1
        while true {
            let nextName = ext.isEmpty ? "\(base) (\(index))" : "\(base) (\(index)).\(ext)"
            let next = folder.appendingPathComponent(nextName)
            if !fm.fileExists(atPath: next.path) {
                return next
            }
            index += 1
        }
    }
}
