import Foundation

enum TransferDirection {
    case macToAndroid
    case androidToMac
    case macToMac
    case androidToAndroid

    var label: String {
        switch self {
        case .macToAndroid: return "Mac → Android"
        case .androidToMac: return "Android → Mac"
        case .macToMac: return "Mac → Mac"
        case .androidToAndroid: return "Android → Android"
        }
    }
}

enum TransferMode {
    case copy
    case move

    var label: String {
        switch self {
        case .copy: return "คัดลอก (Copy)"
        case .move: return "ย้าย (Move)"
        }
    }
}

struct TransferProgressState: Equatable {
    var isActive: Bool = false
    var direction: TransferDirection = .macToAndroid
    var mode: TransferMode = .copy
    var currentFileName: String = ""
    var completedItems: Int = 0
    var totalItems: Int = 0
    var currentFileSent: UInt64 = 0
    var currentFileTotal: UInt64 = 0
    var isCancelling: Bool = false

    var currentFileFraction: Double {
        guard currentFileTotal > 0 else { return 0 }
        return min(1.0, max(0.0, Double(currentFileSent) / Double(currentFileTotal)))
    }

    var overallFraction: Double {
        guard totalItems > 0 else { return currentFileFraction }
        return min(1.0, (Double(completedItems) + currentFileFraction) / Double(totalItems))
    }
}
