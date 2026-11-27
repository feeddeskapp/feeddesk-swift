import Foundation

package struct DeviceSnapshot: Sendable, Equatable {
    package var device: String?
    package var deviceModel: String?
    package var os: String
    package var osVersion: String
    package var viewport: Viewport?

    package init(device: String?, deviceModel: String?, os: String, osVersion: String, viewport: Viewport?) {
        self.device = device
        self.deviceModel = deviceModel
        self.os = os
        self.osVersion = osVersion
        self.viewport = viewport
    }

    package static func current() -> DeviceSnapshot {
        DeviceSnapshot(
            device: modelIdentifier(),
            deviceModel: nil,
            os: "iOS",
            osVersion: osVersionString(),
            viewport: nil
        )
    }

    package static func modelIdentifier() -> String? {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"], !simulated.isEmpty {
            return simulated
        }
        var info = utsname()
        guard uname(&info) == 0 else { return nil }
        let identifier = withUnsafeBytes(of: &info.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
        return identifier.isEmpty ? nil : identifier
    }

    package static func osVersionString() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        var text = "\(version.majorVersion).\(version.minorVersion)"
        if version.patchVersion > 0 {
            text += ".\(version.patchVersion)"
        }
        return text
    }
}
