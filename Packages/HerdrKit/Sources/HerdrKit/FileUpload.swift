import Foundation

public enum FileUpload {
    public static let maxBytes = 20_000_000
    static let chunkBytes = 4_000_000

    static let appendScript = """
    import os, sys
    part, offset = sys.argv[1], int(sys.argv[2])
    with open(part, "r+b") as f:
        if os.fstat(f.fileno()).st_size < offset: sys.exit("the file on the machine is shorter than what was sent")
        f.seek(offset)
        f.write(sys.stdin.buffer.read())
        f.truncate()
    if len(sys.argv) > 3: os.replace(part, sys.argv[3])
    """

    public static func name(_ original: String, id: String) -> String {
        let file = original.precomposedStringWithCanonicalMapping as NSString
        func safe(_ s: String, _ limit: Int) -> String {
            let kept = s.map { $0.isLetter || $0.isNumber || "._-".contains($0) ? $0 : "-" }
            var out = ""
            for c in kept where out.utf8.count + String(c).utf8.count <= limit { out.append(c) }
            return out
        }
        let stem = safe(file.deletingPathExtension, 160), ext = safe(file.pathExtension, 20)
        return "\(id)-\(stem)" + (ext.isEmpty ? "" : ".\(ext)")
    }
}

extension HerdrClient {
    public func upload(_ data: Data, to path: String, progress: @Sendable (Double) async -> Void = { _ in }) async throws {
        let chunk = FileUpload.chunkBytes, part = path + ".part"
        let first = data.prefix(chunk)
        _ = try await call("file.write", ["path": .string(data.count > chunk ? part : path), "data": .string(first.base64EncodedString())], timeout: 60)
        var sent = first.count
        do {
            while sent < data.count {
                await progress(Double(sent) / Double(data.count))
                let next = min(sent + chunk, data.count)
                let r = try await exec(argv: ["python3", "-c", FileUpload.appendScript, part, String(sent)] + (next == data.count ? [path] : []),
                                       timeout: 60, input: data.dropFirst(sent).prefix(next - sent))
                guard r.code == 0, !r.timedOut else {
                    let why = String(decoding: r.stderr, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                    throw HerdrError(kind: "io", message: why.isEmpty ? "The file could not be written" : String(why.suffix(300)))
                }
                sent = next
            }
        } catch {
            _ = try? await exec(argv: ["rm", "-f", part], timeout: 10)
            throw error
        }
        await progress(1)
    }
}
