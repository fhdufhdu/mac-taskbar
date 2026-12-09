import Foundation

public struct RunningApp: Sendable, Equatable {
    public let pid: Int32
    public let bundleIdentifier: String?
    public let bundleURL: URL?
    public let name: String
    public let isActive: Bool
    public let isHidden: Bool

    public init(pid: Int32, bundleIdentifier: String?, bundleURL: URL?, name: String, isActive: Bool, isHidden: Bool) {
        self.pid = pid
        self.bundleIdentifier = bundleIdentifier
        self.bundleURL = bundleURL
        self.name = name
        self.isActive = isActive
        self.isHidden = isHidden
    }
}
