import AppKit
import ImageIO
import PDFKit
import Quartz
import UniformTypeIdentifiers
import Vision

public enum Job: Hashable, Sendable {
    case makeSmaller, convert, copyText, renameOrMove, clean, saveAsFile, zip
}

public enum JobResult: Equatable, Sendable {
    case file(URL)
    case text(String)
    case nothingToDo(String)
}

public let textJobs: [Job] = [.clean, .saveAsFile]

private enum Shape { case picture, pdf, other }

private func shape(_ file: URL) -> Shape {
    guard let type = UTType(filenameExtension: file.pathExtension.lowercased()), !file.hasDirectoryPath else { return .other }
    if type.conforms(to: .pdf) { return .pdf }
    // A GIF would lose its animation, and an SVG its sharpness.
    return type.conforms(to: .image) && ![.svg, .gif].contains(type) ? .picture : .other
}

/// Never more than four.
public func jobs(for file: URL) -> [Job] {
    switch shape(file) {
    case .picture, .pdf: [.makeSmaller, .convert, .copyText, .renameOrMove]
    case .other: [.renameOrMove, .zip]
    }
}

public func title(of job: Job, for file: URL?) -> String {
    switch job {
    case .makeSmaller: "Shrink it"
    case .convert where file.map(shape) == .pdf: "Make it pictures"
    case .convert: file.map(isJPEG) == true ? "Make it a PNG" : "Make it a JPG"
    case .copyText: "Copy the words"
    case .renameOrMove: "Rename or move"
    case .clean: "Tidy it up"
    case .saveAsFile: "Save as a file"
    case .zip: "Zip it up"
    }
}

/// Does one job on a file. Always writes something new next to it; never changes or replaces a file.
public func run(_ job: Job, on file: URL) async throws -> JobResult {
    switch (job, shape(file)) {
    case (.zip, _): return .file(try zip(file))
    case (_, .picture): return try picture(job, file)
    case (_, .pdf): return try pdf(job, file)
    default: return .nothingToDo("Nothing for me to do here")
    }
}

// MARK: Pictures

private let longestSide = 2560
private let quality = 0.7
private let unreadable = JobResult.nothingToDo("I can't read this one")

private func isJPEG(_ file: URL) -> Bool { ["jpg", "jpeg"].contains(file.pathExtension.lowercased()) }

private func picture(_ job: Job, _ file: URL) throws -> JobResult {
    guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
          let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = facts[kCGImagePropertyPixelWidth] as? Int, let height = facts[kCGImagePropertyPixelHeight] as? Int
    else { return unreadable }

    let size = max(width, height)
    // Also turns photos the right way up.
    let options = [
        kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: job == .makeSmaller ? min(size, longestSide) : size,
    ] as [CFString: Any] as CFDictionary
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return unreadable }

    switch job {
    case .copyText:
        return found(try readText(in: image))
    case .makeSmaller:
        let png = isSeeThrough(image)
        let small = try encoded(image, as: png ? .png : .jpeg)
        guard small.count < fileSize(file) * 9 / 10 else { return .nothingToDo("It's tiny already") }
        return .file(try save(small, beside: file, mark: " (small", close: ")", as: png ? "png" : "jpg"))
    default:
        let png = isJPEG(file)
        return .file(try save(encoded(image, as: png ? .png : .jpeg), beside: file, as: png ? "png" : "jpg"))
    }
}

private func encoded(_ image: CGImage, as type: UTType) throws -> Data {
    let image = type == .jpeg && isSeeThrough(image) ? onWhite(image) : image
    let data = NSMutableData()
    guard let target = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
    return data as Data
}

private func canvas(_ width: Int, _ height: Int) -> CGContext? {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
}

/// Many opaque pictures, such as screenshots, still have room for transparency. This looks at the pixels.
private func isSeeThrough(_ image: CGImage) -> Bool {
    guard ![.none, .noneSkipLast, .noneSkipFirst].contains(image.alphaInfo), let small = canvas(256, 256) else { return false }
    small.draw(image, in: CGRect(x: 0, y: 0, width: 256, height: 256))
    guard let bytes = small.data?.bindMemory(to: UInt8.self, capacity: 256 * 256 * 4) else { return false }
    return (0..<256 * 256).contains { bytes[$0 * 4 + 3] < 250 }
}

private func onWhite(_ image: CGImage) -> CGImage {
    let frame = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    guard let page = canvas(image.width, image.height) else { return image }
    page.setFillColor(.white)
    page.fill(frame)
    page.draw(image, in: frame)
    return page.makeImage() ?? image
}

// MARK: PDFs

private func pdf(_ job: Job, _ file: URL) throws -> JobResult {
    guard let document = PDFDocument(url: file) else { return unreadable }
    guard !document.isLocked else { return .nothingToDo("This PDF is locked. I can't peek inside") }
    let pages = (0..<document.pageCount).compactMap(document.page(at:))

    switch job {
    case .copyText:
        if let text = document.string, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .text(text) }
        let texts = try pages.map { page in try autoreleasepool { try drawn(page, dpi: 200).map(readText) ?? "" } }
        return found(texts.filter { !$0.isEmpty }.joined(separator: "\n\n"))
    case .makeSmaller:
        guard let small = try shrunk(document), small.count < fileSize(file) * 9 / 10 else { return .nothingToDo("It's tiny already") }
        return .file(try save(small, beside: file, mark: " (small", close: ")", as: "pdf"))
    default:
        return .file(try place(beside: file, mark: " (pages", close: ")", as: nil) { folder in
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            for (number, page) in pages.enumerated() {
                try autoreleasepool {
                    guard let image = drawn(page, dpi: 150) else { return }
                    try encoded(image, as: .jpeg).write(to: folder.appending(path: "\(number + 1).jpg"))
                }
            }
        })
    }
}

/// Reduces pictures to 150 dots per inch. Text stays text.
/// This is what Preview's "Reduce File Size" does, with gentler settings.
private func shrunk(_ document: PDFDocument) throws -> Data? {
    let pictures: [String: Any] = [
        "ImageCompression": "ImageJPEGCompress", "Compression Quality": 0.6,
        "ImageScaleSettings": ["ImageResolution": 150, "ImageScaleInterpolate": 3, "ImageScaleFactor": 0, "ImageSizeMax": 0, "ImageSizeMin": 0],
    ]
    guard let filter = QuartzFilter(properties: [
        "Name": "Perch", "FilterType": 1, "Domains": ["Applications": true],
        "FilterData": ["ColorSettings": ["ImageSettings": pictures]],
    ]) else { return nil }
    let scratch = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: scratch) }
    guard document.write(to: scratch, withOptions: [PDFDocumentWriteOption(rawValue: "QuartzFilter"): filter]) else { return nil }
    return try Data(contentsOf: scratch)
}

private func drawn(_ page: PDFPage, dpi: CGFloat) -> CGImage? {
    let bounds = page.bounds(for: .cropBox)
    let flat = page.rotation % 180 == 0
    let size = NSSize(width: (flat ? bounds.width : bounds.height) * dpi / 72, height: (flat ? bounds.height : bounds.width) * dpi / 72)
    return page.thumbnail(of: size, for: .cropBox).cgImage(forProposedRect: nil, context: nil, hints: nil)
}

// MARK: Text

/// Reads text on this Mac. Nothing is sent anywhere.
private func readText(in image: CGImage) throws -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.automaticallyDetectsLanguage = true
    try VNImageRequestHandler(cgImage: image).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
}

private func found(_ text: String) -> JobResult {
    text.isEmpty ? .nothingToDo("I see no words in it") : .text(text)
}

public func cleaned(_ text: String) -> String {
    var text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    text = text.replacingOccurrences(of: "\u{a0}", with: " ")
    for invisible in ["\u{200b}", "\u{2060}", "\u{feff}", "\u{ad}"] { text = text.replacingOccurrences(of: invisible, with: "") }
    text = text.replacingOccurrences(of: "[ \\t]+(?=\\n|$)", with: "", options: .regularExpression)
    text = text.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: Files

/// Renames a file, moves it, or both. Adds a number instead of replacing anything.
public func move(_ file: URL, name: String, folder: URL) throws -> URL {
    var name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
    while name.hasPrefix(".") { name.removeFirst() }
    if name.isEmpty { name = file.lastPathComponent }
    if URL(filePath: name).pathExtension.isEmpty, !file.pathExtension.isEmpty { name += "." + file.pathExtension }
    if folder.appending(path: name).standardizedFileURL == file.standardizedFileURL { return file }
    let wanted = folder.appending(path: name)
    let ending = wanted.pathExtension
    return try place(beside: wanted, as: ending.isEmpty ? nil : ending) { try FileManager.default.moveItem(at: file, to: $0) }
}

private func zip(_ file: URL) throws -> URL {
    try place(beside: file, as: "zip") { target in
        let ditto = Process()
        ditto.executableURL = URL(filePath: "/usr/bin/ditto")
        ditto.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", file.path, target.path]
        ditto.standardError = FileHandle.nullDevice
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else {
            try? FileManager.default.removeItem(at: target)
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

private func fileSize(_ file: URL) -> Int { (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }

private func save(_ data: Data, beside file: URL, mark: String = "", close: String = "", as ending: String) throws -> URL {
    try place(beside: file, mark: mark, close: close, as: ending) { try data.write(to: $0, options: .withoutOverwriting) }
}

/// Finds a free name next to `file`: "photo (small).jpg", then "photo (small 2).jpg".
private func place(beside file: URL, mark: String = "", close: String = "", as ending: String?, _ make: (URL) throws -> Void) throws -> URL {
    let stem = file.hasDirectoryPath ? file.lastPathComponent : file.deletingPathExtension().lastPathComponent
    for number in 1... {
        let name = stem + mark + (number == 1 ? "" : " \(number)") + close + (ending.map { "." + $0 } ?? "")
        let target = file.deletingLastPathComponent().appending(path: name)
        if (try? FileManager.default.attributesOfItem(atPath: target.path)) != nil { continue }
        try make(target)
        return target
    }
    throw CocoaError(.fileWriteUnknown)
}
