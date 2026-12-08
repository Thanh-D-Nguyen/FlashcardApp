import Foundation

enum LessonCacheError: Error, Equatable {
    case invalidSlug
    case payloadTooLarge
    /// The bytes are not a valid lesson with that slug, so they are never stored as one.
    case invalidPayload
}

protocol LessonCacheInterface: AnyObject {
    /// The stored copy, or nil when there is none or it can no longer be trusted.
    func lesson(slug: String) -> BJTLessonDetailDTO?
    func store(payload: Data, slug: String) throws
}

/// Lessons the learner has opened, kept for reading offline. Only the server's own bytes are stored, in a versioned
/// envelope, one file per slug. Nothing here is ever a credential: lessons are fetched anonymously.
final class LessonCache: LessonCacheInterface {
    static let shared = LessonCache()
    static let envelopeVersion = 1
    private static let maximumPayloadSize = 1_000_000
    private static let maximumLessonCount = 24
    private let lock = NSLock()

    private struct Envelope: Codable {
        let version: Int
        let slug: String
        let savedAt: Date?
        let payload: Data
    }

    private let directory: URL
    private let fileManager = FileManager.default

    /// `directory` defaults to `Application Support/Lessons`; tests pass a temporary one.
    init(directory: URL? = nil) {
        self.directory = directory
            ?? (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory).appendingPathComponent("Lessons", isDirectory: true)
    }

    func lesson(slug: String) -> BJTLessonDetailDTO? {
        lock.lock()
        defer { lock.unlock() }
        guard BJTLessonAPI.isValid(slug: slug) else { return nil }
        let url = file(for: slug)
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
              size <= Self.maximumPayloadSize * 2, let data = try? Data(contentsOf: url) else { return nil }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data) else {
            // Not an envelope at all: it can never become readable, so it does not keep occupying the slot.
            try? fileManager.removeItem(at: file(for: slug))
            return nil
        }
        guard envelope.version == Self.envelopeVersion, envelope.slug == slug,
              let lesson = try? JSONDecoder().decode(BJTLessonDetailDTO.self, from: envelope.payload),
              lesson.slug == slug else { return nil }
        return lesson
    }

    func store(payload: Data, slug: String) throws {
        guard BJTLessonAPI.isValid(slug: slug) else { throw LessonCacheError.invalidSlug }
        guard payload.count <= Self.maximumPayloadSize else { throw LessonCacheError.payloadTooLarge }
        lock.lock()
        defer { lock.unlock() }
        guard let lesson = try? JSONDecoder().decode(BJTLessonDetailDTO.self, from: payload), lesson.slug == slug else {
            throw LessonCacheError.invalidPayload
        }
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let envelope = Envelope(version: Self.envelopeVersion, slug: slug, savedAt: Date(), payload: payload)
        var target = file(for: slug)
        // Atomic: a crash mid-write leaves the previous copy, never a half-written one.
        try JSONEncoder().encode(envelope).write(to: target, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
        let files = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])
        let olderCopies = (files ?? []).compactMap { url -> (URL, Date)? in
            guard url != target, url.pathExtension == "json" else { return nil }
            return (url, (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast)
        }.sorted { $0.1 > $1.1 }
        for (url, _) in olderCopies.dropFirst(Self.maximumLessonCount - 1) {
            try? fileManager.removeItem(at: url)
        }
    }

    private func file(for slug: String) -> URL { directory.appendingPathComponent(slug + ".json") }
}
