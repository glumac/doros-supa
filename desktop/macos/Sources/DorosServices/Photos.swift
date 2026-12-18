import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import DorosCore

package enum PhotoError: Error { case corrupt, unsupported, tooLarge }

package enum PhotoInput: Sendable {
    case file(URL), bytes(Data), bitmap(Data)
}

package struct Photo: Sendable {
    package let attachment: Attachment
    package let data: Data
}

package enum Photos {
    package static let limit = 5_242_880

    private static func source(_ data: Data) throws -> CGImageSource {
        guard let source = CGImageSourceCreateWithData(data as CFData,
            [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) > 0,
              CGImageSourceGetStatus(source) == .statusComplete else { throw PhotoError.corrupt }
        return source
    }

    package static func preview(_ data: Data, edge: Int = 320) throws -> CGImage {
        try thumbnail(source(data), edge)
    }

    private static func thumbnail(_ source: CGImageSource, _ edge: Int) throws -> CGImage {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: edge,
            kCGImageSourceShouldCacheImmediately: true]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
            else { throw PhotoError.corrupt }
        return image
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
            else { return nil }
        CGImageDestinationAddImage(target, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(target) ? data as Data : nil
    }

    package static func prepare(_ input: PhotoInput, encode: ((CGImage, Double) -> Data?)? = nil) throws -> Photo {
        let data: Data
        let bitmap: Bool
        switch input {
        case .file(let url): data = try Data(contentsOf: url, options: .mappedIfSafe); bitmap = false
        case .bytes(let bytes): data = bytes; bitmap = false
        case .bitmap(let bytes): data = bytes; bitmap = true
        }
        let source = try source(data)
        guard let identifier = CGImageSourceGetType(source), let type = UTType(identifier as String)
            else { throw PhotoError.corrupt }
        let formats: [UTType: Attachment.Format] = [.png: .png, .jpeg: .jpeg, .gif: .gif, .webP: .webp]
        if !bitmap, let format = formats[type], data.count <= limit {
            _ = try thumbnail(source, 320)
            return Photo(attachment: Attachment(format: format, still: false), data: data)
        }
        guard bitmap || formats[type] != nil || type.conforms(to: .heic) || type.conforms(to: .heif)
            else { throw PhotoError.unsupported }
        for edge in [2400, 1800, 1200] {
            let image = try thumbnail(source, edge)
            for quality in [0.90, 0.80, 0.70, 0.60] {
                if let bytes = autoreleasepool(invoking: { (encode ?? jpeg)(image, quality) }),
                   bytes.count <= limit {
                    return Photo(attachment: Attachment(format: .jpeg, still: CGImageSourceGetCount(source) > 1),
                                 data: bytes)
                }
            }
        }
        throw PhotoError.tooLarge
    }
}

extension AppStorage {
    package func photoURL(_ attachment: Attachment, _ owner: UUID) -> URL {
        folder(owner).appendingPathComponent(attachment.name)
    }

    package func replace(_ draft: Draft, photo: Photo?) throws -> Draft {
        guard draft.progress?.attempted != true else { throw PostError.busy }
        var next = draft
        next.attachment = photo?.attachment
        next.progress = nil
        if let photo {
            try photo.data.write(to: photoURL(photo.attachment, draft.owner), options: .atomic)
        }
        do {
            try save(next, owner: draft.owner)
        } catch {
            if let photo { try? FileManager.default.removeItem(at: photoURL(photo.attachment, draft.owner)) }
            throw error
        }
        if let old = draft.attachment, old != next.attachment {
            try? FileManager.default.removeItem(at: photoURL(old, draft.owner))
        }
        return next
    }

    package func clear(_ draft: Draft) throws {
        try save(nil, owner: draft.owner)
        if let photo = draft.attachment {
            try? FileManager.default.removeItem(at: photoURL(photo, draft.owner))
        }
    }
}

package enum PhotoSource {
    case file, png, tiff
    package static func pick(file: Bool, text: Bool, png: Bool, tiff: Bool) -> Self? {
        if file { return .file }
        if text { return nil }
        if png { return .png }
        return tiff ? .tiff : nil
    }
}
