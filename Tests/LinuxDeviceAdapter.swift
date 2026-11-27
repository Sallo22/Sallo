import Foundation

enum ModelFailure: Error { case memory, thermal, context, inference, remote, noOutput }
enum MaterialFailure: Error { case size }

enum DeviceCapacity {
    static let available: UInt64 = 8_000_000_000
    static func guardInference(_ model: ModelID) throws {}
}

extension ProcessInfo {
    var isLowPowerModeEnabled: Bool { false }
}
