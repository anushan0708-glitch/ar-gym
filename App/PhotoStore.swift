import ImageIO
import SwiftUI

enum PhotoPose: String, CaseIterable, Identifiable, Sendable {
    // Rå-værdien står i filnavnet og må ikke ændres.
    case front = "forfra", side = "siden", back = "bagfra"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .front: "Forfra"
        case .side: "Fra siden"
        case .back: "Bagfra"
        }
    }
}

/// Alle billeder fra én dag.
struct PhotoSession: Identifiable, Equatable, Sendable {
    /// Dagen som i filnavnet, fx "2027-01-04".
    let id: String
    let date: Date
    var poses: Set<PhotoPose>
}

/// Fremskridtsfotos som JPEG-filer i appens egen mappe, fx "2027-01-04_forfra.jpg".
/// Filnavnet er det eneste indeks. Fotos kommer hverken i appens data, eksport-filen, Fotos-biblioteket eller backup.
@MainActor @Observable final class PhotoStore {
    static let shared = PhotoStore()
    static let guide = "Tag billederne i samme lys, på samme tidspunkt (om morgenen, før du spiser), på samme afstand og med telefonen i navlehøjde. Så kan de sammenlignes."
    static let daysBetween = 14

    /// Nyeste først.
    private(set) var sessions: [PhotoSession] = []
    /// Tæller op ved hver ændring, så viste billeder bliver hentet igen.
    private(set) var version = 0
    @ObservationIgnored private let folder: URL

    /// Under -demo bruges en midlertidig mappe, så prøvebilleder aldrig blandes med rigtige.
    private static var isDemo: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    private init() {
        folder = Self.isDemo
            ? FileManager.default.temporaryDirectory.appending(path: "demo-fotos-\(UUID().uuidString)/Fotos", directoryHint: .isDirectory)
            : URL.applicationSupportDirectory.appending(path: "Fotos", directoryHint: .isDirectory)
        try? prepareFolder()
        reload()
    }

    var latestDate: Date? { sessions.first?.date }
    /// Tid til nye billeder: ingen endnu, eller mindst 14 dage siden sidst.
    var isDue: Bool {
        guard let latestDate else { return true }
        let cal = Calendar.current
        return (cal.dateComponents([.day], from: cal.startOfDay(for: latestDate), to: cal.startOfDay(for: .now)).day ?? 0) >= Self.daysBetween
    }

    func session(on day: Date) -> PhotoSession? { sessions.first { $0.id == Self.key(day) } }
    /// Det seneste billede i samme stilling, brugt som omrids i kameraet.
    func latest(_ pose: PhotoPose) -> PhotoSession? { sessions.first { $0.poses.contains(pose) } }

    /// Gemmer billedet. Et billede fra samme dag i samme stilling bliver erstattet.
    func save(_ jpeg: Data, pose: PhotoPose, on day: Date) throws {
        try prepareFolder()
        try jpeg.write(to: url(Self.key(day), pose), options: [.atomic, .completeFileProtection])
        reload()
    }
    func delete(_ session: PhotoSession, pose: PhotoPose) throws {
        defer { reload() }
        try FileManager.default.removeItem(at: url(session.id, pose))
    }
    func delete(_ session: PhotoSession) throws {
        defer { reload() }
        for pose in session.poses { try FileManager.default.removeItem(at: url(session.id, pose)) }
    }

    func image(_ session: PhotoSession, _ pose: PhotoPose, maxPixel: Int) async -> UIImage? {
        guard session.poses.contains(pose) else { return nil }
        let file = url(session.id, pose)
        return await Task.detached(priority: .userInitiated) {
            (try? Data(contentsOf: file)).flatMap { photoDecode($0, maxPixel: maxPixel) }
        }.value
    }

    private func url(_ key: String, _ pose: PhotoPose) -> URL { folder.appending(path: "\(key)_\(pose.rawValue).jpg") }

    private func prepareFolder() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var f = folder
        try f.setResourceValues(values)
    }

    private func reload() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        var found: [String: PhotoSession] = [:]
        for name in names where name.hasSuffix(".jpg") {
            let parts = name.dropLast(4).split(separator: "_").map(String.init)
            guard parts.count == 2, let pose = PhotoPose(rawValue: parts[1]), let date = Self.date(parts[0]) else { continue }
            found[parts[0], default: PhotoSession(id: parts[0], date: date, poses: [])].poses.insert(pose)
        }
        sessions = found.values.sorted { $0.id > $1.id }
        version += 1
    }

    private static func key(_ day: Date) -> String {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    private static func date(_ key: String) -> Date? {
        let n = key.split(separator: "-").compactMap { Int($0) }
        guard n.count == 3, let d = Calendar(identifier: .gregorian).date(from: DateComponents(year: n[0], month: n[1], day: n[2])),
              Self.key(d) == key else { return nil }
        return d
    }

    /// Fylder prøvebilleder i, hvis der ingen er: to dage med fire uger imellem. Gør intet uden -demo.
    static func fillDemo() {
        guard isDemo, shared.sessions.isEmpty else { return }
        for (daysAgo, waist) in [(30, 1.0), (2, 0.86)] {
            guard let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now) else { continue }
            for pose in PhotoPose.allCases {
                if let jpeg = silhouette(pose, waist: waist).jpegData(compressionQuality: 0.8) { try? shared.save(jpeg, pose: pose, on: day) }
            }
        }
    }

    private static func silhouette(_ pose: PhotoPose, waist: Double) -> UIImage {
        let size = CGSize(width: 900, height: 1200)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            UIColor(Theme.rail).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            UIColor(Theme.steel).setFill()
            func bar(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
                UIBezierPath(roundedRect: CGRect(x: 450 + x - w / 2, y: y, width: w, height: h), cornerRadius: min(w, h) / 2).fill()
            }
            // Halv bredde ved skulder, talje og hofte.
            let side = pose == .side
            let s = side ? 72.0 : 135.0, t = (side ? 82.0 : 108.0) * waist, h = side ? 78.0 : 105.0
            bar(0, 110, side ? 120 : 110, 150)
            bar(0, 230, 60, 90)
            let body = UIBezierPath()
            body.move(to: CGPoint(x: 450 - s, y: 300))
            body.addQuadCurve(to: CGPoint(x: 450 + s, y: 300), controlPoint: CGPoint(x: 450, y: 262))
            body.addCurve(to: CGPoint(x: 450 + h, y: 700), controlPoint1: CGPoint(x: 450 + s, y: 430), controlPoint2: CGPoint(x: 450 + t, y: 520))
            body.addLine(to: CGPoint(x: 450 - h, y: 700))
            body.addCurve(to: CGPoint(x: 450 - s, y: 300), controlPoint1: CGPoint(x: 450 - t, y: 520), controlPoint2: CGPoint(x: 450 - s, y: 430))
            body.fill()
            if side {
                bar(0, 640, 125, 470)
                bar(20, 1080, 150, 40)
            } else {
                for k in [-1.0, 1.0] {
                    bar(k * 55, 640, 98, 480)
                    bar(k * 172, 300, 58, 400)
                }
            }
            if pose == .back {
                UIColor(Theme.rail).setFill()
                bar(0, 330, 6, 320)
            }
        }
    }
}

/// Læser et billede, vender det rigtigt og gør det højst `maxPixel` på den lange led.
nonisolated func photoDecode(_ data: Data, maxPixel: Int) -> UIImage? {
    let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                    kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel]
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
    return UIImage(cgImage: image)
}

/// Gør et billede klar til at blive gemt. Kodes på ny, så sted og andre oplysninger fra originalen ikke følger med.
func photoPrepare(_ data: Data) async -> (jpeg: Data, image: UIImage)? {
    await Task.detached(priority: .userInitiated) {
        guard let image = photoDecode(data, maxPixel: 2400), let jpeg = image.jpegData(compressionQuality: 0.85) else { return nil }
        return (jpeg, image)
    }.value
}
