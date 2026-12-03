import Foundation

struct DetectedUSBDevice: Identifiable, Hashable {
    let busLocation: UInt32
    let devnum: UInt8
    let vendorId: UInt16
    let productId: UInt16
    let vendor: String
    let product: String

    var id: String { "\(busLocation)-\(devnum)-\(vendorId)-\(productId)" }

    var displayName: String {
        let v = vendor.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = product.trimmingCharacters(in: .whitespacesAndNewlines)
        if p.isEmpty { return v.isEmpty ? "Android Device" : v }
        if v.isEmpty || p.localizedCaseInsensitiveContains(v) { return p }
        return "\(v) \(p)"
    }
}

struct AndroidStorage: Identifiable, Hashable {
    let id: UInt32
    let description: String
    let maxCapacity: UInt64
    let freeSpace: UInt64

    var usedSpace: UInt64 {
        maxCapacity >= freeSpace ? maxCapacity - freeSpace : 0
    }

    var usedRatio: Double {
        guard maxCapacity > 0 else { return 0 }
        return Double(usedSpace) / Double(maxCapacity)
    }

    var summaryText: String {
        "ว่าง \(ByteFormatter.string(from: freeSpace)) จาก \(ByteFormatter.string(from: maxCapacity))"
    }
}

struct ConnectedAndroidDevice: Equatable {
    let rawDevice: DetectedUSBDevice
    let friendlyName: String
    let modelName: String
    let manufacturerName: String
    let batteryLevel: Int? // 0...100
    let storages: [AndroidStorage]

    var title: String {
        if !friendlyName.isEmpty { return friendlyName }
        if !modelName.isEmpty { return modelName }
        return rawDevice.displayName
    }
}
