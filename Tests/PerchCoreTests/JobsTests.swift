import AppKit
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import PerchCore

private func picture(_ size: Int, noise: Bool = false, clear: Bool = false, text: String? = nil) -> CGImage {
    let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    if !clear {
        context.setFillColor(.white)
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
    }
    if noise {
        let bytes = context.data!.bindMemory(to: UInt8.self, capacity: size * size * 4)
        var seed: UInt32 = 7
        for at in 0..<size * size * 4 where at % 4 != 3 {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            bytes[at] = UInt8(seed >> 24)
        }
    }
    if let text {
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 48), .foregroundColor: NSColor.black])
            .draw(at: NSPoint(x: 30, y: size / 2))
        NSGraphicsContext.current = nil
    }
    return context.makeImage()!
}

private func save(_ image: CGImage, _ type: UTType, _ name: String, in folder: Folder, quality: Double = 1) -> URL {
    let file = folder.url.appending(path: name)
    let target = CGImageDestinationCreateWithURL(file as CFURL, type.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    precondition(CGImageDestinationFinalize(target))
    return file
}

private func pdf(_ name: String, in folder: Folder, password: String? = nil, image: CGImage? = nil) -> URL {
    let document = PDFDocument()
    let source = image ?? picture(600, text: "Perch 42")
    for page in 0..<2 {
        document.insert(PDFPage(image: NSImage(cgImage: source, size: NSSize(width: 600, height: 600)))!, at: page)
    }
    let file = folder.url.appending(path: name)
    let lock: [PDFDocumentWriteOption: Any] = password.map { [.userPasswordOption: $0, .ownerPasswordOption: $0] } ?? [:]
    precondition(document.write(to: file, withOptions: lock))
    return file
}

private func size(_ file: URL) -> Int { (try? Data(contentsOf: file).count) ?? 0 }

private func pixels(_ file: URL) -> Int {
    let source = CGImageSourceCreateWithURL(file as CFURL, nil)!
    return CGImageSourceCreateImageAtIndex(source, 0, nil)!.width
}

private func type(_ file: URL) -> String? {
    CGImageSourceCreateWithURL(file as CFURL, nil).flatMap(CGImageSourceGetType) as String?
}

@Test func eachKindOfFileHasItsOwnJobs() throws {
    let folder = Folder()
    let expected: [(String, [Job])] = [
        ("a.jpg", [.makeSmaller, .convert, .copyText, .renameOrMove]),
        ("a.HEIC", [.makeSmaller, .convert, .copyText, .renameOrMove]),
        ("a.pdf", [.makeSmaller, .convert, .copyText, .renameOrMove]),
        ("a.svg", [.renameOrMove, .zip]),
        ("moving.gif", [.renameOrMove, .zip]),
        ("a.key", [.renameOrMove, .zip]),
        ("noextension", [.renameOrMove, .zip]),
    ]
    for (name, wanted) in expected {
        #expect(jobs(for: folder.write(name, "x")) == wanted)
    }
    #expect(jobs(for: folder.url) == [.renameOrMove, .zip])
    #expect(title(of: .convert, for: URL(filePath: "/a.png")) == "Make it a JPG")
    #expect(title(of: .convert, for: URL(filePath: "/a.jpeg")) == "Make it a PNG")
    #expect(title(of: .convert, for: URL(filePath: "/a.pdf")) == "Make it pictures")
}

@Test func aBigPhotoGetsSmallerAndTheOriginalStays() async throws {
    let folder = Folder()
    let photo = save(picture(3000, noise: true), .jpeg, "photo.jpg", in: folder)
    let original = try Data(contentsOf: photo)
    let first = folder.url.appending(path: "photo (small).jpg")
    #expect(try await run(.makeSmaller, on: photo) == .file(first))
    #expect(size(first) < original.count * 9 / 10 && pixels(first) == 2560)
    #expect(try await run(.makeSmaller, on: photo) == .file(folder.url.appending(path: "photo (small 2).jpg")))
    #expect(try Data(contentsOf: photo) == original)
}

@Test func whatCannotShrinkIsLeftAlone() async throws {
    let folder = Folder()
    let photo = save(picture(400, noise: true), .jpeg, "tiny.jpg", in: folder, quality: 0.3)
    #expect(try await run(.makeSmaller, on: photo) == .nothingToDo("It's tiny already"))
    #expect(folder.names == ["tiny.jpg"])
}

@Test func seeThroughPicturesStaySeeThrough() async throws {
    let folder = Folder()
    let logo = save(picture(3000, clear: true, text: "logo"), .png, "logo.png", in: folder)
    #expect(try await run(.makeSmaller, on: logo) == .file(folder.url.appending(path: "logo (small).png")))
}

@Test func picturesConvertBothWays() async throws {
    let folder = Folder()
    let image = picture(200)
    for (kind, name) in [(UTType.heic, "one.heic"), (.png, "two.png")] {
        let result = folder.url.appending(path: name.prefix(3) + ".jpg")
        #expect(try await run(.convert, on: save(image, kind, name, in: folder)) == .file(result))
        #expect(type(result) == "public.jpeg")
    }
    let result = folder.url.appending(path: "three.png")
    #expect(try await run(.convert, on: save(image, .jpeg, "three.jpg", in: folder)) == .file(result))
    #expect(type(result) == "public.png")
    #expect(try await run(.convert, on: folder.url.appending(path: "three.jpg")) == .file(folder.url.appending(path: "three 2.png")))
}

@Test func textIsReadFromPicturesAndPDFs() async throws {
    let folder = Folder()
    let shot = save(picture(600, text: "Perch 42"), .png, "shot.png", in: folder)
    for file in [shot, pdf("scan.pdf", in: folder)] {
        guard case .text(let text) = try await run(.copyText, on: file) else { Issue.record("no text in \(file)"); continue }
        #expect(text.contains("Perch 42"))
    }
    #expect(try await run(.copyText, on: save(picture(100), .png, "blank.png", in: folder)) == .nothingToDo("I see no words in it"))
}

@Test func pdfsShrinkAndBecomePictures() async throws {
    let folder = Folder()
    let file = pdf("notes.pdf", in: folder, image: picture(2400, noise: true))
    let small = folder.url.appending(path: "notes (small).pdf")
    #expect(try await run(.makeSmaller, on: file) == .file(small))
    #expect(size(small) < size(file) * 9 / 10 && PDFDocument(url: small)?.pageCount == 2)
    let pages = folder.url.appending(path: "notes (pages)")
    #expect(try await run(.convert, on: file) == .file(pages))
    #expect(try FileManager.default.contentsOfDirectory(atPath: pages.path).sorted() == ["1.jpg", "2.jpg"])
}

@Test func aSmallerPDFKeepsItsLinksAndFields() async throws {
    let folder = Folder()
    let file = pdf("form.pdf", in: folder, image: picture(2400, noise: true))
    let document = try #require(PDFDocument(url: file))
    let link = PDFAnnotation(bounds: CGRect(x: 10, y: 10, width: 90, height: 20), forType: .link, withProperties: nil)
    link.url = URL(string: "https://example.com/a")
    let field = PDFAnnotation(bounds: CGRect(x: 10, y: 50, width: 90, height: 20), forType: .widget, withProperties: nil)
    field.widgetFieldType = .text
    field.fieldName = "name"
    field.widgetStringValue = "Sam"
    document.page(at: 0)?.addAnnotation(link)
    document.page(at: 0)?.addAnnotation(field)
    #expect(document.write(to: file))
    guard case .file(let small) = try await run(.makeSmaller, on: file) else { Issue.record("not made smaller"); return }
    let after = PDFDocument(url: small)?.page(at: 0)?.annotations ?? []
    #expect(after.contains { $0.url == link.url })
    #expect(after.contains { $0.widgetStringValue == "Sam" })
}

@Test func lockedAndDamagedFilesSaySo() async throws {
    let folder = Folder()
    let locked = pdf("locked.pdf", in: folder, password: "secret")
    for job in [Job.makeSmaller, .convert, .copyText] {
        #expect(try await run(job, on: locked) == .nothingToDo("This PDF is locked. I can't peek inside"))
        #expect(try await run(job, on: folder.write("bad.png", "not a picture")) == .nothingToDo("I can't read this one"))
        #expect(try await run(job, on: folder.write("bad.pdf", "not a pdf")) == .nothingToDo("I can't read this one"))
    }
    #expect(folder.names == ["bad.pdf", "bad.png", "locked.pdf"])
}

@Test func foldersCanBeZipped() async throws {
    let folder = Folder()
    folder.write("stuff/one.txt", "1")
    let stuff = folder.url.appending(path: "stuff")
    #expect(try await run(.zip, on: stuff) == .file(folder.url.appending(path: "stuff.zip")))
    #expect(try await run(.zip, on: stuff) == .file(folder.url.appending(path: "stuff 2.zip")))
    #expect(size(folder.url.appending(path: "stuff.zip")) > 100)
}

@Test func renamingNeverReplacesAnything() throws {
    let folder = Folder()
    folder.write("taken.txt", "mine")
    let file = folder.write("draft.txt", "x")
    let moved = try move(file, name: "taken", folder: folder.url)
    #expect(moved.lastPathComponent == "taken 2.txt" && folder.read("taken.txt") == "mine")
    let elsewhere = folder.url.appending(path: "sub")
    try FileManager.default.createDirectory(at: elsewhere, withIntermediateDirectories: true)
    #expect(try move(moved, name: "a/b.txt", folder: elsewhere).path.hasSuffix("sub/a-b.txt"))
    let same = folder.url.appending(path: "taken.txt")
    #expect(try move(same, name: "taken.txt", folder: folder.url) == same)
    #expect(try move(same, name: "  ", folder: folder.url) == same)
    #expect(try move(same, name: ".hidden", folder: folder.url).lastPathComponent == "hidden.txt")
}

@Test func cleanTextKeepsTheWords() {
    #expect(cleaned("  Hello\u{a0}world \t\r\n\r\n\r\n\r\nNext\u{200b} line  \n") == "Hello world\n\nNext line")
    #expect(cleaned("one\n    two\n\tthree") == "one\n    two\n\tthree")
    #expect(cleaned("👩‍👩‍👧 family") == "👩‍👩‍👧 family")
}
