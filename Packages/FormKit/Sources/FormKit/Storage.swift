import Foundation

/// Gemmer alt i én fil. Den forrige version beholdes, og en ulæselig fil bliver aldrig overskrevet.
public struct Storage: Sendable {
    public let folder: URL
    public init(folder: URL) { self.folder = folder }
    var file: URL { folder.appending(path: "argym.json") }
    var backup: URL { folder.appending(path: "argym-forrige.json") }

    public static func encode(_ d: AppData) throws -> Data {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]
        return try e.encode(d)
    }
    public static func decode(_ d: Data) throws -> AppData {
        let e = JSONDecoder(); e.dateDecodingStrategy = .iso8601
        return try e.decode(AppData.self, from: d)
    }

    public enum LoadResult: Sendable { case fresh, ok(AppData), recovered(AppData), damaged }

    public func load() -> LoadResult {
        let fm = FileManager.default
        if let d = try? Data(contentsOf: file), let a = try? Self.decode(d) { return .ok(a) }
        let exists = fm.fileExists(atPath: file.path)
        if exists {
            let name = "argym-ulaeselig-\(Int(Date.now.timeIntervalSince1970)).json"
            try? fm.copyItem(at: file, to: folder.appending(path: name))
        }
        if let d = try? Data(contentsOf: backup), let a = try? Self.decode(d) { return .recovered(a) }
        return exists ? .damaged : .fresh
    }

    public func save(_ a: AppData) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let new = try Self.encode(a)
        if let old = try? Data(contentsOf: file), (try? Self.decode(old)) != nil {
            try old.write(to: backup, options: .atomic)
        }
        #if os(iOS)
        try new.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try new.write(to: file, options: .atomic)
        #endif
    }
}
