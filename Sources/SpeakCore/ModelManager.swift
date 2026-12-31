import Foundation

public struct DownloadProgress: Sendable {
    public let label: String
    public let fractionCompleted: Double
    public let bytesReceived: Int64
    public let totalBytes: Int64

    public init(label: String, fractionCompleted: Double, bytesReceived: Int64, totalBytes: Int64) {
        self.label = label
        self.fractionCompleted = fractionCompleted
        self.bytesReceived = bytesReceived
        self.totalBytes = totalBytes
    }
}

public enum ModelManagerError: Error, LocalizedError {
    case unknownPack(String)
    case httpStatus(Int, URL)
    case missingDownloadedFile(URL)

    public var errorDescription: String? {
        switch self {
        case .unknownPack(let id):
            return "Unknown TinyASR model pack: \(id)"
        case .httpStatus(let code, let url):
            return "Failed to download \(url.lastPathComponent) (HTTP \(code))"
        case .missingDownloadedFile(let url):
            return "Download did not produce file for \(url.lastPathComponent)"
        }
    }
}

public final class ModelManager: @unchecked Sendable {
    public let modelsDirectory: URL
    private let fileManager: FileManager
    private let session: URLSession

    public init(modelsDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager
        if let dir = modelsDirectory {
            self.modelsDirectory = dir
        } else {
            let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            self.modelsDirectory = appSupport
                .appendingPathComponent("Speak", isDirectory: true)
                .appendingPathComponent("models", isDirectory: true)
        }

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 60
        config.timeoutIntervalForResource = 600
        self.session = URLSession(configuration: config)
    }

    public func ensureDirectoryExists() throws {
        try fileManager.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
    }

    public func localURL(forPackID packID: String) -> URL {
        modelsDirectory.appendingPathComponent("\(packID).tzf")
    }

    public func localURL(for aux: AuxiliaryModel) -> URL {
        modelsDirectory.appendingPathComponent(aux.localFilename)
    }

    public func isPackInstalled(_ packID: String) -> Bool {
        fileExistsNonEmpty(localURL(forPackID: packID))
    }

    public func isAuxInstalled(_ aux: AuxiliaryModel) -> Bool {
        fileExistsNonEmpty(localURL(for: aux))
    }

    public func installedPackIDs() -> [String] {
        ModelCatalog.packs.map(\.id).filter { isPackInstalled($0) }
    }

    public func deletePack(_ packID: String) throws {
        let url = localURL(forPackID: packID)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    public func diskSizeBytes(forPackID packID: String) -> Int64? {
        let url = localURL(forPackID: packID)
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return nil
        }
        return size.int64Value
    }

    public func ensurePackReady(
        packID: String,
        includeParagraphModel: Bool,
        includeLIDModel: Bool,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> (asr: URL, vad: URL, para: URL?, lid: URL?) {
        try ensureDirectoryExists()

        guard let pack = ModelCatalog.pack(id: packID) else {
            throw ModelManagerError.unknownPack(packID)
        }

        let vadURL = localURL(for: ModelCatalog.sileroVAD)
        if !isAuxInstalled(ModelCatalog.sileroVAD) {
            try await downloadAndDecompress(
                from: ModelCatalog.sileroVAD.downloadURL,
                to: vadURL,
                label: "Downloading \(ModelCatalog.sileroVAD.displayName)…",
                onProgress: onProgress
            )
        }

        let asrURL = localURL(forPackID: pack.id)
        if !isPackInstalled(pack.id) {
            try await downloadAndDecompress(
                from: pack.downloadURL,
                to: asrURL,
                label: "Downloading \(pack.displayName) (~\(String(format: "%.0f", pack.approxSizeMiB)) MB)…",
                onProgress: onProgress
            )
        }

        var paraURL: URL? = nil
        if includeParagraphModel {
            let target = localURL(for: ModelCatalog.tinyPar)
            if !isAuxInstalled(ModelCatalog.tinyPar) {
                try await downloadAndDecompress(
                    from: ModelCatalog.tinyPar.downloadURL,
                    to: target,
                    label: "Downloading \(ModelCatalog.tinyPar.displayName)…",
                    onProgress: onProgress
                )
            }
            paraURL = target
        }

        var lidURL: URL? = nil
        if includeLIDModel {
            let target = localURL(for: ModelCatalog.tinyLID)
            if !isAuxInstalled(ModelCatalog.tinyLID) {
                try await downloadAndDecompress(
                    from: ModelCatalog.tinyLID.downloadURL,
                    to: target,
                    label: "Downloading \(ModelCatalog.tinyLID.displayName)…",
                    onProgress: onProgress
                )
            }
            lidURL = target
        }

        return (asrURL, vadURL, paraURL, lidURL)
    }

    public func downloadPack(
        _ pack: ModelPack,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> URL {
        try ensureDirectoryExists()
        let destination = localURL(forPackID: pack.id)
        try await downloadAndDecompress(
            from: pack.downloadURL,
            to: destination,
            label: "Downloading \(pack.displayName)…",
            onProgress: onProgress
        )
        return destination
    }

    private func fileExistsNonEmpty(_ url: URL) -> Bool {
        guard let attrs = try? fileManager.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? NSNumber else {
            return false
        }
        return size.int64Value > 0
    }

    private func downloadAndDecompress(
        from remoteURL: URL,
        to destinationURL: URL,
        label: String,
        onProgress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws {
        let gzTempURL = destinationURL.appendingPathExtension("gz.\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: gzTempURL) }

        onProgress(DownloadProgress(label: label, fractionCompleted: 0, bytesReceived: 0, totalBytes: 0))

        let delegate = ProgressDownloadDelegate { received, total in
            let fraction = total > 0 ? min(0.95, Double(received) / Double(total) * 0.95) : 0
            onProgress(DownloadProgress(
                label: label,
                fractionCompleted: fraction,
                bytesReceived: received,
                totalBytes: total
            ))
        }

        let (tempLocation, response) = try await session.download(from: remoteURL, delegate: delegate)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            try? fileManager.removeItem(at: tempLocation)
            throw ModelManagerError.httpStatus(http.statusCode, remoteURL)
        }

        if fileManager.fileExists(atPath: gzTempURL.path) {
            try fileManager.removeItem(at: gzTempURL)
        }
        try fileManager.moveItem(at: tempLocation, to: gzTempURL)

        onProgress(DownloadProgress(
            label: "Decompressing \(destinationURL.lastPathComponent)…",
            fractionCompleted: 0.97,
            bytesReceived: 0,
            totalBytes: 0
        ))

        try GzipDecompressor.decompressFile(from: gzTempURL, to: destinationURL)

        onProgress(DownloadProgress(
            label: "Ready",
            fractionCompleted: 1.0,
            bytesReceived: 0,
            totalBytes: 0
        ))
    }
}

private final class ProgressDownloadDelegate: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let onBytes: @Sendable (Int64, Int64) -> Void

    init(onBytes: @escaping @Sendable (Int64, Int64) -> Void) {
        self.onBytes = onBytes
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onBytes(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {}
}
