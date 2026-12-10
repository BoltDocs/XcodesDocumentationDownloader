import ArgumentParser
import Foundation
@preconcurrency import Path
import XcodesKit

@main
struct XcodesDocumentationDownloader: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "XcodesDocumentationDownloader",
        abstract: "Apple Developer Documentation Downloader",
        subcommands: [List.self, Download.self]
    )

    struct List: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "List the versions of documentation that are available to download"
        )

        @Flag(help: "Also list the macOS variants for each build. Requires an extra request for each build.")
        var variants: Bool = false

        func run() async throws {
            let service = DocumentationService()
            let documentation = try await service.downloadableDocumentation()

            let osVersionsByBuild = variants ? await osVersionsByBuild(for: documentation, service: service) : [:]
            var headers = ["Build", "Identifier", "Xcode"]
            if variants {
                headers.append("macOS Variants")
            }

            var rows = [headers]
            for item in documentation {
                var row = [item.build, item.identifier, xcodeDescription(for: item)]
                if variants {
                    let variantsColumn = osVersionsByBuild[item.build].map { "macOS \($0.joined(separator: ", "))" } ?? "macOS variants unavailable"
                    row.append(variantsColumn)
                }
                rows.append(row)
            }

            let widths = headers.indices.dropLast().map { column in
                rows.map { $0[column].count }.max() ?? 0
            }
            for row in rows {
                let columns = row.enumerated().map { column, value in
                    column < widths.count ? value + String(repeating: " ", count: widths[column] - value.count) : value
                }
                print(columns.joined(separator: "  "))
            }
        }

        private func xcodeDescription(for item: DownloadableDocumentation) -> String {
            if item.xcodeVersions.isEmpty {
                return item.name
            }
            return "Xcode \(item.xcodeVersions.joined(separator: ", "))"
        }

        private func osVersionsByBuild(for documentation: [DownloadableDocumentation], service: DocumentationService) async -> [String: [String]] {
            await withTaskGroup(of: (build: String, osVersions: [String]?).self) { group in
                for item in documentation {
                    group.addTask {
                        let assets = try? await service.assets(forBuild: item.build)
                        let osVersions = assets?
                            .map(\.osVersion)
                            .sorted { $0.compare($1, options: .numeric) == .orderedDescending }
                        return (item.build, osVersions)
                    }
                }

                var osVersionsByBuild: [String: [String]] = [:]
                for await result in group {
                    osVersionsByBuild[result.build] = result.osVersions
                }
                return osVersionsByBuild
            }
        }
    }

    struct Download: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Download a specific version of documentation",
            discussion: """
                The version can be a documentation build or an Xcode version. An Xcode version downloads the latest documentation build available for it.

                EXAMPLES:
                  XcodesDocumentationDownloader download 10M14445
                  XcodesDocumentationDownloader download 27.3
                  XcodesDocumentationDownloader download 27.3 --os-version 26.6 --directory ~/Archive
                """
        )

        @Argument(help: "The documentation build (e.g. 10M14445) or Xcode version (e.g. 27.3) to download")
        var version: String

        @Option(help: "The macOS version variant to download. Defaults to the latest variant available.")
        var osVersion: String?

        @Option(help: "The directory to download the documentation to. Defaults to ~/Downloads.",
                completion: .directory)
        var directory: String?

        @Option(help: "The path to an aria2 executable. Searches $PATH by default.",
                completion: .file())
        var aria2: String?

        @Flag(help: "Don't use aria2 to download the documentation, even if its available.")
        var noAria2: Bool = false

        func run() async throws {
            let destinationDirectory = try resolvedDestinationDirectory()
            let downloader = noAria2 ? Downloader.urlSession : Downloader(aria2Path: aria2)
            let service = DocumentationService()

            let build = try matchingBuild(in: try await service.downloadableDocumentation())
            let asset = try matchingAsset(in: try await service.assets(forBuild: build))

            let destination = destinationDirectory/"AppleDeveloperDocumentation-\(asset.build)-macOS_\(asset.osVersion).zip"
            let aria2MetadataPath = destination.parent/(destination.basename() + ".aria2")
            let isAria2DownloadIncomplete = downloader.isAria2 && aria2MetadataPath.exists
            if destination.exists, !isAria2DownloadIncomplete {
                print("Documentation \(asset.build) (macOS \(asset.osVersion)) is already downloaded at \(destination)")
                return
            }

            let size = ByteCountFormatter.string(fromByteCount: Int64(asset.downloadSize), countStyle: .file)
            let title = "Downloading Documentation \(asset.build) (macOS \(asset.osVersion), \(size))"
            print("\(title) with \(downloader.description)")

            let isInteractive = isatty(fileno(stdout)) != 0
            if isInteractive {
                print("")
            }

            let observation = ProgressObservation()
            let result = try await downloader.download(url: asset.downloadURL, to: destination) { progress in
                observation.observe(progress) { progress in
                    guard isInteractive else { return }
                    let percent = NumberFormatter.localizedString(from: NSNumber(value: progress.fractionCompleted), number: .percent)
                    print("\u{1B}[1A\u{1B}[K\(title): \(percent)")
                }
            }
            observation.invalidate()

            print("Downloaded to \(result.path)")
        }

        private func resolvedDestinationDirectory() throws -> Path {
            let directory = directory.map { Path($0) ?? Path.cwd/$0 } ?? Path.home/"Downloads"
            if directory.isDirectory {
                return directory
            }
            throw ValidationError("Directory argument must be a directory, but was provided \(directory).")
        }

        private func matchingBuild(in documentation: [DownloadableDocumentation]) throws -> String {
            if let item = documentation.first(where: { $0.build == version }) {
                return item.build
            }
            if let item = documentation.first(where: { $0.xcodeVersions.contains(version) }) {
                return item.build
            }
            throw ValidationError("No documentation matches \(version). Run `list` to see the available versions.")
        }

        private func matchingAsset(in assets: [DocumentationAsset]) throws -> DocumentationAsset {
            let sortedAssets = assets.sorted { $0.osVersion.compare($1.osVersion, options: .numeric) == .orderedDescending }

            if let osVersion {
                if let asset = sortedAssets.first(where: { $0.osVersion == osVersion }) {
                    return asset
                }
                let availableVersions = sortedAssets.map(\.osVersion).joined(separator: ", ")
                throw ValidationError("No documentation variant matches macOS \(osVersion). Available variants: \(availableVersions)")
            }

            if let asset = sortedAssets.first {
                return asset
            }
            throw XcodesKitError("No downloadable documentation assets were found.")
        }
    }
}
