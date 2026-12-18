import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
import DorosCore
import DorosServices

struct PhotoTests {
    func image(_ type: UTType, width: Int = 100, height: Int = 60,
               frames: Int = 1, orientation: Int = 1) throws -> Data {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = try #require(context.makeImage())
        let bytes = NSMutableData()
        let target = try #require(CGImageDestinationCreateWithData(bytes, type.identifier as CFString, frames, nil))
        for _ in 0..<frames {
            CGImageDestinationAddImage(target, pixels, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        }
        #expect(CGImageDestinationFinalize(target))
        return bytes as Data
    }

    @Test func limitsAndAnimation() throws {
        var png = try image(.png, width: 3200, height: 1800)
        png.append(Data(count: Photos.limit - png.count))
        #expect(try Photos.prepare(.bytes(png)).data == png)
        png.append(0)
        let output = try Photos.prepare(.bytes(png))
        #expect(output.attachment.format == .jpeg)
        #expect(output.data.count <= Photos.limit)
        #expect(try Photos.preview(output.data, edge: 3000).width == 2400)
        print("Retina PNG: \(png.count) -> \(output.data.count) bytes")
        var gif = try image(.gif, frames: 2)
        #expect(try Photos.prepare(.bytes(gif)).data == gif)
        gif.append(Data(count: Photos.limit + 1 - gif.count))
        let still = try Photos.prepare(.bytes(gif))
        #expect(still.attachment.still)
        #expect(try Photos.preview(still.data).width == 100)
    }

    @Test func conversion() throws {
        let phone = try image(.jpeg, orientation: 6)
        let converted = try Photos.prepare(.bitmap(phone))
        #expect(try Photos.preview(converted.data).height == 100)
        let heic = try image(.heic, width: 1200, height: 800)
        let jpeg = try Photos.prepare(.bytes(heic))
        #expect(jpeg.attachment.format == .jpeg)
        #expect(jpeg.data.starts(with: [255,216]))
        print("HEIC: \(heic.count) -> \(jpeg.data.count) bytes")
        let tiff = try image(.tiff)
        #expect(throws: PhotoError.unsupported) { try Photos.prepare(.bytes(tiff)) }
        #expect(try Photos.prepare(.bitmap(tiff)).attachment.format == .jpeg)
        #expect(throws: PhotoError.corrupt) { try Photos.prepare(.bytes(Data([1,2]))) }
        var calls = 0
        #expect(throws: PhotoError.tooLarge) {
            try Photos.prepare(.bytes(heic)) { _, _ in
                calls += 1
                return Data(count: Photos.limit + 1)
            }
        }
        #expect(calls == 12)
    }

    @Test func filesAndReplacement() throws {
        let storage = try AppStorage(arguments: ["--isolated"])
        defer { try? FileManager.default.removeItem(at: storage.directory) }
        let owner = UUID()
        var draft = Draft(id: UUID(), owner: owner, started: Date(), task: "Draw", phase: .finished)
        try storage.save(draft, owner: owner)
        let url = storage.directory.appendingPathComponent("dropped.jpg")
        try image(.png).write(to: url)
        for _ in 0..<4 {
            let photo = try Photos.prepare(.file(url))
            #expect(photo.attachment.format == .png)
            draft = try storage.replace(draft, photo: photo)
        }
        try FileManager.default.removeItem(at: url)
        let reopened = try #require(storage.load(owner: owner, at: Date()).draft)
        let bytes = try Data(contentsOf: storage.photoURL(try #require(reopened.attachment), owner))
        #expect(try Photos.preview(bytes).width == 100)
        let directory = storage.folder(owner)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 2)
        _ = try storage.replace(reopened, photo: nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 1)
    }
}

@Test func pasteAndDropRouting() {
    #expect(PhotoSource.pick(file: true, text: true, png: false, tiff: false) == .file)
    #expect(PhotoSource.pick(file: false, text: true, png: true, tiff: true) == nil)
    #expect(PhotoSource.pick(file: false, text: false, png: true, tiff: true) == .png)
    #expect(PhotoSource.pick(file: false, text: false, png: false, tiff: true) == .tiff)
}

extension PhotoTests {
    @Test func largePhotoAndScreenshot() throws {
        let width = 4032, height = 3024
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width*4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let buffer = try #require(context.data?.assumingMemoryBound(to: UInt32.self))
        var seed: UInt32 = 27
        for pixel in 0..<(width*height) {
            seed = 1664525 &* seed &+ 1013904223
            buffer[pixel] = seed | 0xff000000
        }
        let image = try #require(context.makeImage())
        for type in [UTType.heic, .png] {
            let bytes = NSMutableData()
            let target = try #require(CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: 0.98] as CFDictionary)
            try #require(CGImageDestinationFinalize(target))
            let data = bytes as Data
            #expect(data.count > Photos.limit)
            if type == .heic {
                let output = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
                    .deletingLastPathComponent().appendingPathComponent(".build/phone.heic")
                try data.write(to: output, options: .atomic)
            }
            let compressed = try Photos.prepare(.bytes(data))
            #expect(compressed.data.count <= Photos.limit)
            print("\(type.identifier): \(data.count) -> \(compressed.data.count) bytes")
        }
    }
}
