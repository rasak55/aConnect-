import Foundation
import UniformTypeIdentifiers

enum FileSortField: String, CaseIterable {
    case name = "ชื่อ"
    case size = "ขนาด"
    case date = "วันที่แก้ไข"
}

struct LocalFileItem: Identifiable, Hashable {
    let id: URL
    let name: String
    let isDirectory: Bool
    let size: UInt64
    let modificationDate: Date?

    var url: URL { id }

    var fileExtension: String {
        isDirectory ? "" : url.pathExtension.lowercased()
    }

    var systemImageName: String {
        FileIconHelper.iconName(for: name, isDirectory: isDirectory)
    }

    var formattedSize: String {
        isDirectory ? "—" : ByteFormatter.string(from: size)
    }

    var formattedDate: String {
        guard let date = modificationDate else { return "—" }
        return DateFormatHelper.shortString(from: date)
    }
}

struct AndroidFileItem: Identifiable, Hashable {
    let id: UInt32 // MTP object ID
    let parentId: UInt32
    let storageId: UInt32
    let name: String
    let isDirectory: Bool
    let size: UInt64
    let modificationDate: Date?

    var systemImageName: String {
        FileIconHelper.iconName(for: name, isDirectory: isDirectory)
    }

    var formattedSize: String {
        isDirectory ? "—" : ByteFormatter.string(from: size)
    }

    var formattedDate: String {
        guard let date = modificationDate else { return "—" }
        return DateFormatHelper.shortString(from: date)
    }
}

struct AndroidBreadcrumb: Identifiable, Hashable {
    let id: UInt32 // folder object ID (0xFFFFFFFF for root)
    let name: String
}

enum ByteFormatter {
    private static let formatter: ByteCountFormatter = {
        let f = ByteCountFormatter()
        f.countStyle = .file
        f.allowedUnits = [.useBytes, .useKB, .useMB, .useGB, .useTB]
        return f
    }()

    static func string(from bytes: UInt64) -> String {
        formatter.string(fromByteCount: Int64(min(bytes, UInt64(Int64.max))))
    }
}

enum DateFormatHelper {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .short
        f.timeStyle = .short
        return f
    }()

    static func shortString(from date: Date) -> String {
        formatter.string(from: date)
    }
}

enum FileIconHelper {
    static func iconName(for filename: String, isDirectory: Bool) -> String {
        if isDirectory { return "folder.fill" }
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "gif", "heic", "webp", "bmp", "tiff", "raw", "dng", "svg":
            return "photo"
        case "mp4", "mov", "mkv", "avi", "webm", "m4v", "3gp":
            return "film"
        case "mp3", "m4a", "wav", "flac", "aac", "ogg", "opus":
            return "music.note"
        case "pdf":
            return "doc.richtext"
        case "txt", "md", "rtf", "log", "json", "xml", "csv", "yaml", "yml":
            return "doc.text"
        case "zip", "rar", "7z", "tar", "gz", "bz2", "xz":
            return "doc.zipper"
        case "apk", "aab", "dmg", "pkg", "app":
            return "shippingbox"
        case "doc", "docx", "pages":
            return "doc.fill"
        case "xls", "xlsx", "numbers":
            return "tablecells"
        case "ppt", "pptx", "key":
            return "rectangle.on.rectangle"
        case "swift", "c", "cpp", "h", "py", "js", "ts", "java", "kt", "go", "rs", "sh", "html", "css":
            return "chevron.left.forwardslash.chevron.right"
        default:
            return "doc"
        }
    }
}
