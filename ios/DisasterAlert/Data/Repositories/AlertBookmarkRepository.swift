import Foundation

public protocol AlertBookmarkRepositoryProtocol: Sendable {
    func loadBookmarks() -> [BookmarkedAlert]
    func saveBookmarks(_ bookmarks: [BookmarkedAlert])
}

/// 사용자가 북마크한 중요 재난문자를 Application Support 디렉터리에 원자적 JSON 파일로 영구 보관하는 저장소.
///
/// OS 저장 공간 정리 대상인 `Caches` 대신 `Application Support`에 저장해 오프라인 환경에서도
/// 사용자가 직접 해제하기 전까지 보관함 데이터를 유지한다.
public final class FileAlertBookmarkRepository: AlertBookmarkRepositoryProtocol, @unchecked Sendable {
    public static let maxBookmarks = 500

    private let fileURL: URL
    private let fileLock = NSLock()

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public convenience init(
        fileManager: FileManager = .default,
        fileName: String = "bookmarked-alerts-v1.json"
    ) {
        let baseDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let bookmarksDirectory = baseDirectory.appendingPathComponent("Bookmarks", isDirectory: true)
        self.init(fileURL: bookmarksDirectory.appendingPathComponent(fileName, isDirectory: false))
    }

    public func loadBookmarks() -> [BookmarkedAlert] {
        fileLock.withLock {
            guard let rawData = try? Data(contentsOf: fileURL),
                  let decoded = try? Self.makeDecoder().decode([BookmarkedAlert].self, from: rawData) else {
                return []
            }
            return Self.normalizedBookmarks(decoded)
        }
    }

    public func saveBookmarks(_ bookmarks: [BookmarkedAlert]) {
        let normalized = Self.normalizedBookmarks(bookmarks)

        fileLock.withLock {
            let directoryURL = fileURL.deletingLastPathComponent()
            do {
                try FileManager.default.createDirectory(
                    at: directoryURL,
                    withIntermediateDirectories: true
                )
                let encoded = try Self.makeEncoder().encode(normalized)
                try encoded.write(to: fileURL, options: [.atomic])
            } catch {
                return
            }
        }
    }

    fileprivate static func normalizedBookmarks(_ bookmarks: [BookmarkedAlert]) -> [BookmarkedAlert] {
        let sorted = bookmarks.sorted(by: isOrderedFirst)
        var seenIds = Set<String>()
        var deduplicated: [BookmarkedAlert] = []
        deduplicated.reserveCapacity(min(sorted.count, maxBookmarks))

        for item in sorted where seenIds.insert(item.id).inserted {
            deduplicated.append(item)
            if deduplicated.count >= maxBookmarks {
                break
            }
        }
        return deduplicated
    }

    fileprivate static func isOrderedFirst(_ lhs: BookmarkedAlert, _ rhs: BookmarkedAlert) -> Bool {
        if lhs.bookmarkedAt != rhs.bookmarkedAt {
            return lhs.bookmarkedAt > rhs.bookmarkedAt
        }
        if lhs.alert.issuedAt != rhs.alert.issuedAt {
            return lhs.alert.issuedAt > rhs.alert.issuedAt
        }
        return lhs.id > rhs.id
    }

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { dateValue, encoderInstance in
            var container = encoderInstance.singleValueContainer()
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            try container.encode(formatter.string(from: dateValue))
        }
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        APIClient.makeJSONDecoder()
    }
}

/// 단위 테스트 및 미리보기 환경에서 디스크 부작용 없이 사용할 수 있는 메모리 기반 북마크 저장소.
public final class InMemoryAlertBookmarkRepository: AlertBookmarkRepositoryProtocol, @unchecked Sendable {
    private let storageLock = NSLock()
    private var storedBookmarks: [BookmarkedAlert]

    public init(initialBookmarks: [BookmarkedAlert] = []) {
        self.storedBookmarks = FileAlertBookmarkRepository.normalizedBookmarks(initialBookmarks)
    }

    public func loadBookmarks() -> [BookmarkedAlert] {
        storageLock.withLock {
            storedBookmarks
        }
    }

    public func saveBookmarks(_ bookmarks: [BookmarkedAlert]) {
        let normalized = FileAlertBookmarkRepository.normalizedBookmarks(bookmarks)
        storageLock.withLock {
            storedBookmarks = normalized
        }
    }
}
