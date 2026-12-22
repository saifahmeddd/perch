import CoreGraphics
import Foundation
import ImageIO

public enum BirdSheetError: Error, Equatable {
    case missing(String)
    case wrongSize
    case unreadable
}

/// A bird is a folder with two files: `sheet.png`, a row of 16 x 15 pixel frames,
/// and `bird.json`, which says which frames belong to which pose.
public struct BirdSheet {
    public static let width = 16
    public static let height = 15

    public let name: String
    public let author: String
    private let frames: [CGImage]
    private let poses: [String: [Int]]

    private struct Description: Decodable {
        let name: String
        let author: String
        let poses: [String: [Int]]
    }

    public init(folder: URL) throws {
        guard let text = try? Data(contentsOf: folder.appending(path: "bird.json")),
              let description = try? JSONDecoder().decode(Description.self, from: text),
              let source = CGImageSourceCreateWithURL(folder.appending(path: "sheet.png") as CFURL, nil),
              let sheet = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw BirdSheetError.unreadable }
        guard sheet.height == Self.height, sheet.width % Self.width == 0 else { throw BirdSheetError.wrongSize }

        frames = (0..<sheet.width / Self.width).compactMap {
            sheet.cropping(to: CGRect(x: $0 * Self.width, y: 0, width: Self.width, height: Self.height))
        }
        for pose in Self.needed {
            let numbers = description.poses[pose] ?? []
            guard !numbers.isEmpty, numbers.allSatisfy(frames.indices.contains) else { throw BirdSheetError.missing(pose) }
        }
        name = description.name
        author = description.author
        poses = description.poses
    }

    private static let needed = ["sit", "blink", "walk", "nap", "fly", "hop", "note", "beg"]

    public func frame(_ mood: Mood, tick: Int, blink: Bool) -> CGImage {
        frames[index(mood, tick: tick, blink: blink)]
    }

    func index(_ mood: Mood, tick: Int, blink: Bool) -> Int {
        let pose = switch mood {
        case .wander: "walk"
        case .sit, .hidden: blink ? "blink" : "sit"
        case .nap: "nap"
        case .fly, .flutter: "fly"
        case .hop: "hop"
        case .holdNote: "note"
        case .beg: "beg"
        }
        let numbers = poses[pose] ?? [0]
        return numbers[tick % numbers.count]
    }
}
