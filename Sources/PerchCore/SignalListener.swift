import Foundation

/// The folder only you can read, where the nest and the socket live.
public let perchFolder: URL = {
    if let test = ProcessInfo.processInfo.environment["PERCH_FOLDER"] { return URL(filePath: test) }
    return URL.applicationSupportDirectory.appending(path: "Perch")
}()

public let socketPath = perchFolder.appending(path: "perch.sock").path

private func address(_ path: String) -> sockaddr_un? {
    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    let bytes = Array(path.utf8CString)
    guard bytes.count <= MemoryLayout.size(ofValue: address.sun_path) else { return nil }
    withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
    return address
}

private func using<Result>(_ address: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Result) -> Result {
    withUnsafePointer(to: address) { pointer in
        pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
    }
}

/// Waits for `perch-notify`. Only programs on this Mac, running as you, can reach it.
public final class SignalListener: Sendable {
    private let source: any DispatchSourceRead
    private let path: String

    public init(path: String, _ heard: @escaping @Sendable (Signal) -> Void) throws {
        guard let address = address(path) else { throw CocoaError(.fileNoSuchFile) }
        unlink(path)
        let socket = socket(AF_UNIX, SOCK_STREAM, 0)
        guard socket >= 0, using(address, { bind(socket, $0, $1) }) == 0, listen(socket, 16) == 0 else {
            close(socket)
            throw POSIXError(.init(rawValue: errno) ?? .EIO)
        }
        chmod(path, 0o600)
        self.path = path
        source = DispatchSource.makeReadSource(fileDescriptor: socket, queue: DispatchQueue(label: "perch.signals"))
        source.setEventHandler {
            let caller = accept(socket, nil, nil)
            guard caller >= 0 else { return }
            defer { close(caller) }
            var wait = timeval(tv_sec: 1, tv_usec: 0)
            setsockopt(caller, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
            var message = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while message.count < 65_536 {
                let count = read(caller, &buffer, buffer.count)
                guard count > 0 else { break }
                message.append(contentsOf: buffer[..<count])
            }
            if let signal = try? JSONDecoder().decode(Signal.self, from: message) { heard(signal) }
        }
        source.setCancelHandler { close(socket) }
        source.resume()
    }

    public func stop() {
        source.cancel()
        unlink(path)
    }
}

/// Returns false when Perch is not running. Never waits longer than half a second.
@discardableResult public func send(_ message: Data, to path: String) -> Bool {
    guard let address = address(path) else { return false }
    let socket = socket(AF_UNIX, SOCK_STREAM, 0)
    guard socket >= 0 else { return false }
    defer { close(socket) }
    var wait = timeval(tv_sec: 0, tv_usec: 500_000)
    var on: Int32 = 1
    setsockopt(socket, SOL_SOCKET, SO_SNDTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
    guard using(address, { connect(socket, $0, $1) }) == 0 else { return false }
    return message.withUnsafeBytes { write(socket, $0.baseAddress, $0.count) } == message.count
}
