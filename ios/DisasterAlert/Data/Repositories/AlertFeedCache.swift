import Foundation

public protocol AlertFeedCacheProtocol: Sendable {
    func loadSnapshot() -> CachedFeedSnapshot?
    func saveSnapshot(_ snapshot: CachedFeedSnapshot)
    func clearSnapshot()
}

/// 최근 성공한 맞춤 피드 응답과 동기화 시각을 앱 캐시 디렉터리에 JSON 파일로 보관하는 저장소.
public final class FileAlertFeedCache: AlertFeedCacheProtocol, @unchecked Sendable {
    public static let maxCachedAlerts = AlertPageSize.serverMaximum

    private let cacheFileURL: URL
    private let fileLock = NSLock()

    public init(fileURL: URL) {
        self.cacheFileURL = fileURL
    }

    public convenience init(
        fileManager: FileManager = .default,
        fileName: String = "recent-feed-v1.json"
    ) {
        let baseDirectory = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let resolvedDirectory = baseDirectory.appendingPathComponent("FeedCache", isDirectory: true)
        self.init(fileURL: resolvedDirectory.appendingPathComponent(fileName, isDirectory: false))
    }

    public func loadSnapshot() -> CachedFeedSnapshot? {
        fileLock.withLock {
            guard let cachedBytes = try? Data(contentsOf: cacheFileURL) else {
                return nil
            }
            return try? Self.makeDecoder().decode(CachedFeedSnapshot.self, from: cachedBytes)
        }
    }

    public func saveSnapshot(_ snapshot: CachedFeedSnapshot) {
        let boundedAlerts = Array(snapshot.alerts.prefix(Self.maxCachedAlerts))
        let boundedSnapshot = CachedFeedSnapshot(
            alerts: boundedAlerts,
            syncedAt: snapshot.syncedAt,
            totalCount: snapshot.totalCount
        )

        fileLock.withLock {
            let directoryURL = cacheFileURL.deletingLastPathComponent()
            do {
                try FileManager.default.createDirectory(
                    at: directoryURL,
                    withIntermediateDirectories: true
                )
                let encodedSnapshot = try Self.makeEncoder().encode(boundedSnapshot)
                try encodedSnapshot.write(to: cacheFileURL, options: [.atomic])
            } catch {
                // 디스크 여유 공간 부족 등 파일 쓰기 실패 시에도 온라인 피드 동작은 중단하지 않는다.
                return
            }
        }
    }

    public func clearSnapshot() {
        fileLock.withLock {
            try? FileManager.default.removeItem(at: cacheFileURL)
        }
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

/// 단위 테스트 및 미리보기 환경에서 디스크 부작용 없이 사용할 수 있는 메모리 기반 캐시 저장소.
public final class InMemoryAlertFeedCache: AlertFeedCacheProtocol, @unchecked Sendable {
    private let storageLock = NSLock()
    private var storedSnapshot: CachedFeedSnapshot?

    public init(initialSnapshot: CachedFeedSnapshot? = nil) {
        self.storedSnapshot = initialSnapshot
    }

    public func loadSnapshot() -> CachedFeedSnapshot? {
        storageLock.withLock {
            storedSnapshot
        }
    }

    public func saveSnapshot(_ snapshot: CachedFeedSnapshot) {
        let boundedAlerts = Array(snapshot.alerts.prefix(FileAlertFeedCache.maxCachedAlerts))
        let boundedSnapshot = CachedFeedSnapshot(
            alerts: boundedAlerts,
            syncedAt: snapshot.syncedAt,
            totalCount: snapshot.totalCount
        )
        storageLock.withLock {
            storedSnapshot = boundedSnapshot
        }
    }

    public func clearSnapshot() {
        storageLock.withLock {
            storedSnapshot = nil
        }
    }
}
