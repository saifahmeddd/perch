import Foundation
import PerchCore

/// Watches the Downloads folder for files that took a while. Sees names only, so macOS asks for nothing.
@MainActor final class DownloadWatcher {
    private var tracker = DownloadTracker()
    private var stream: FSEventStreamRef?
    private let finished: (URL) -> Void

    init(folder: URL = .downloadsDirectory, _ finished: @escaping (URL) -> Void) {
        self.finished = finished
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(self).toOpaque()
        let heard: FSEventStreamCallback = { _, me, _, paths, _, _ in
            guard let me, let paths = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] else { return }
            let watcher = Unmanaged<DownloadWatcher>.fromOpaque(me).takeUnretainedValue()
            // The stream is delivered on the main queue, set below.
            MainActor.assumeIsolated { watcher.look(at: paths) }
        }
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer
        stream = FSEventStreamCreate(nil, heard, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5, FSEventStreamCreateFlags(flags))
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    private func look(at paths: [String]) {
        for path in paths {
            let file = URL(filePath: path, directoryHint: .notDirectory)
            if let done = tracker.see(file, exists: FileManager.default.fileExists(atPath: path), now: Date()) { finished(done) }
        }
    }
}
