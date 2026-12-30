import Foundation

public enum StudioError: LocalizedError, Sendable {
    case validation(String)
    case network(String)
    case server(Int, String)
    case keychain(String)
    case io(String)
    case parse(String)
    case cancelled
    case timeout(String)

    public var errorDescription: String? {
        switch self {
        case .validation(let m): return m
        case .network(let m): return m
        case .server(let code, let m): return m.isEmpty ? "服务器返回错误（HTTP \(code)）" : m
        case .keychain(let m): return m
        case .io(let m): return m
        case .parse(let m): return m
        case .cancelled: return "已取消"
        case .timeout(let m): return m
        }
    }
}

enum APIErrorParser {
    static func message(from data: Data, status: Int) -> String {
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var code = (json["code"] as? String) ?? ""
            var msg = (json["message"] as? String) ?? (json["msg"] as? String) ?? ""
            if let output = json["output"] as? [String: Any] {
                if let c = output["code"] as? String, !c.isEmpty { code = c }
                if let m = output["message"] as? String, !m.isEmpty { msg = m }
                if let m = output["msg"] as? String, !m.isEmpty, msg.isEmpty { msg = m }
            }
            if let error = json["error"] as? [String: Any] {
                if let c = error["code"] as? String, !c.isEmpty { code = c }
                if let m = error["message"] as? String, !m.isEmpty { msg = m }
            }
            if !msg.isEmpty {
                if !code.isEmpty && !msg.hasPrefix("\(code):") {
                    return "\(code): \(msg)"
                }
                return msg
            }
        }
        let raw = String(data: data, encoding: .utf8) ?? ""
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return String(trimmed.prefix(240))
        }
        return "HTTP \(status)"
    }
}

public enum FileTools {
    public static func ensureDirectory(_ url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw StudioError.io("无法创建目录 \(url.path)：\(error.localizedDescription)")
        }
    }

    public static func write(_ data: Data, to url: URL) throws {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            throw StudioError.io("无法写入 \(url.lastPathComponent)：\(error.localizedDescription)")
        }
    }

    public static func data(at url: URL?) -> Data? {
        guard let url else { return nil }
        return try? Data(contentsOf: url)
    }

    public static func dataURL(for data: Data, mime: String = "image/png") -> String {
        "data:\(mime);base64,\(data.base64EncodedString())"
    }

    public static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "webp": return "image/webp"
        default: return "image/png"
        }
    }

    public static func fileSizeString(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }
}
