import Foundation
@preconcurrency import Path
import XcodesKit

enum Downloader: Sendable {
    case urlSession
    case aria2(Path)

    init(aria2Path: String?) {
        if let path = aria2Path.flatMap({ Path($0) }) ?? Self.executableInPATH(named: "aria2c"), path.isExecutable {
            self = .aria2(path)
        } else {
            self = .urlSession
        }
    }

    var isAria2: Bool {
        if case .aria2 = self {
            return true
        }
        return false
    }

    var description: String {
        switch self {
        case .urlSession:
            "URLSession"
        case let .aria2(path):
            "aria2 (\(path))"
        }
    }

    func download(url: URL, to destination: Path, progressChanged: @escaping @Sendable (Progress) -> Void) async throws -> URL {
        try await archiveDownloadStrategyService.download(
            url: url,
            destination: destination,
            downloader: archiveDownloader,
            resumeDataPath: destination.parent/(destination.basename() + ".resumedata"),
            progressChanged: progressChanged
        )
    }

    private var archiveDownloader: XcodeArchiveDownloader {
        switch self {
        case .urlSession:
            .urlSession
        case .aria2:
            .aria2
        }
    }

    private var archiveDownloadStrategyService: ArchiveDownloadStrategyService {
        let archiveDownloadService = ArchiveDownloadService(
            aria2Download: { aria2Path, url, destination, cookies in
                Aria2DownloadService().download(aria2Path: aria2Path, url: url, destination: destination, cookies: cookies)
            },
            urlSessionDownload: { url, destination, resumeData in
                URLSession.shared.downloadTask(with: URLRequest(url: url), to: destination, resumingWith: resumeData)
            },
            contentsAtPath: { FileManager.default.contents(atPath: $0) },
            createFile: { path, data in
                _ = FileManager.default.createFile(atPath: path, contents: data)
            },
            removeItem: { try FileManager.default.removeItem(at: $0) }
        )

        let downloader = self
        return ArchiveDownloadStrategyService(
            archiveDownloadService: archiveDownloadService,
            aria2Path: {
                if case let .aria2(path) = downloader {
                    return path
                }
                throw XcodesKitError("aria2 path is unavailable.")
            }
        )
    }

    private static func executableInPATH(named name: String) -> Path? {
        let directories = ProcessInfo.processInfo.environment["PATH"]?.split(separator: ":") ?? []
        return directories.lazy
            .compactMap { Path(String($0))?.join(name) }
            .first { $0.isExecutable }
    }
}
