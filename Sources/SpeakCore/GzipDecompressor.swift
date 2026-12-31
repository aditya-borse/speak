import Foundation
import zlib

public enum GzipError: Error, LocalizedError {
    case openFailed(String)
    case initFailed(Int32)
    case inflateFailed(Int32)
    case writeFailed(String)
    case truncatedStream

    public var errorDescription: String? {
        switch self {
        case .openFailed(let path):
            return "Could not open file: \(path)"
        case .initFailed(let code):
            return "zlib inflateInit2 failed with code \(code)"
        case .inflateFailed(let code):
            return "zlib inflate failed with code \(code)"
        case .writeFailed(let path):
            return "Could not write decompressed file: \(path)"
        case .truncatedStream:
            return "Gzip file ended unexpectedly before stream finished"
        }
    }
}

public enum GzipDecompressor {
    public static func decompressFile(from sourceURL: URL, to destinationURL: URL) throws {
        let inHandle = try FileHandle(forReadingFrom: sourceURL)
        defer { try? inHandle.close() }

        let fm = FileManager.default
        let tempURL = destinationURL.appendingPathExtension("tmp.\(UUID().uuidString)")
        fm.createFile(atPath: tempURL.path, contents: nil)
        let outHandle = try FileHandle(forWritingTo: tempURL)
        var finished = false
        defer {
            try? outHandle.close()
            if !finished {
                try? fm.removeItem(at: tempURL)
            }
        }

        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            15 + 32, // Adding 32 enables gzip header detection.
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else {
            throw GzipError.initFailed(initStatus)
        }
        defer { inflateEnd(&stream) }

        let chunkSize = 64 * 1024
        var outBuffer = [UInt8](repeating: 0, count: chunkSize)
        var streamEnded = false

        while true {
            let inputChunk = try inHandle.read(upToCount: chunkSize) ?? Data()
            if inputChunk.isEmpty {
                break
            }

            try inputChunk.withUnsafeBytes { rawIn in
                guard let inPtr = rawIn.bindMemory(to: Bytef.self).baseAddress else { return }
                stream.next_in = UnsafeMutablePointer(mutating: inPtr)
                stream.avail_in = uInt(inputChunk.count)

                while stream.avail_in > 0 {
                    var writeCount = 0
                    let status: Int32 = outBuffer.withUnsafeMutableBytes { rawOut in
                        guard let outPtr = rawOut.bindMemory(to: Bytef.self).baseAddress else {
                            return Z_MEM_ERROR
                        }
                        stream.next_out = outPtr
                        stream.avail_out = uInt(chunkSize)
                        let rc = inflate(&stream, Z_NO_FLUSH)
                        writeCount = chunkSize - Int(stream.avail_out)
                        return rc
                    }

                    if writeCount > 0 {
                        try outHandle.write(contentsOf: outBuffer[0..<writeCount])
                    }

                    if status == Z_STREAM_END {
                        streamEnded = true
                        if stream.avail_in > 0 {
                            let resetStatus = inflateReset(&stream)
                            guard resetStatus == Z_OK else {
                                throw GzipError.inflateFailed(resetStatus)
                            }
                            streamEnded = false
                        } else {
                            break
                        }
                    } else if status != Z_OK {
                        throw GzipError.inflateFailed(status)
                    }
                }
            }
        }

        guard streamEnded else {
            throw GzipError.truncatedStream
        }

        try outHandle.synchronize()
        try outHandle.close()

        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }
        try fm.moveItem(at: tempURL, to: destinationURL)
        finished = true
    }
}
