import Foundation

/// Something you were waiting for.
public struct Alert: Equatable, Sendable {
    public var title: String
    /// The app to bring forward when you click.
    public var appPID: Int32?
    /// A finished download, ready to be dragged off the bird.
    public var file: URL?
    public var raisedAt: Date

    public init(title: String, appPID: Int32? = nil, file: URL? = nil, raisedAt: Date) {
        self.title = title
        self.appPID = appPID
        self.file = file
        self.raisedAt = raisedAt
    }
}
