import AppKit
import CoreGraphics
import Foundation

private let productName = "Codex Pet Limit Rings for macOS"
private let endpoint = URL(string: "https://chatgpt.com/backend-api/wham/usage")!

private enum CoordinateMode: String {
    case auto
    case topLeft = "top-left"
    case cocoa
}

private struct Options {
    var projectRoot: URL
    var codexHome: URL
    var settingsPath: URL
    var logDirectory: URL
    var noLiveUsage = false
    var noStatusItem = false
    var usagePollSeconds = 10.0
    var framePollMs = 60.0
    var idleFramePollMs = 300.0
    var petPollMs = 20.0
    var usageAnimationFactor = 0.22
    var coordinateMode = CoordinateMode.auto
    var pidFile: URL?
    var diagnose = false
    var version = false
    var help = false
}

private struct UsageSnapshot {
    var source: String
    var plan: String?
    var primaryRemaining: Double?
    var secondaryRemaining: Double?
    var primaryResetAt: Date?
    var secondaryResetAt: Date?
    var primaryWindowSeconds: Double?
    var secondaryWindowSeconds: Double?
    var observedAt = Date()
}

private struct RawPetRect {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

private struct RawPetLayout {
    var windowX: Double
    var windowY: Double
    var windowWidth: Double
    var windowHeight: Double
    var mascotLeft: Double
    var mascotTop: Double
    var mascotWidth: Double
    var mascotHeight: Double

    func mascotRect(windowX: Double? = nil, windowY: Double? = nil) -> RawPetRect {
        RawPetRect(
            x: (windowX ?? self.windowX) + mascotLeft,
            y: (windowY ?? self.windowY) + mascotTop,
            width: mascotWidth,
            height: mascotHeight
        )
    }
}

private struct RawWindowRect {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var layer: Int
}

private struct Style {
    var language = "auto"
    var primary = ColorSpec(hex: "#3CEBBD", opacity: 0.67)
    var secondary = ColorSpec(hex: "#56B2FF", opacity: 0.63)
    var warning = ColorSpec(hex: "#FF4238", opacity: 0.73)
    var caution = ColorSpec(hex: "#FFAE33", opacity: 0.73)
    var track = ColorSpec(hex: "#FFFFFF", opacity: 0.09)
    var readoutText = ColorSpec(hex: "#FFFFFF", opacity: 0.94)
    var outerReadoutBackground = ColorSpec(hex: "#0D181E", opacity: 0.71)
    var innerReadoutBackground = ColorSpec(hex: "#0F1624", opacity: 0.71)
    var fontSize = 10.5
    var lineHeight = 13.0
    var ringGap = 22.0
    var alwaysShowRings = false
    var hoverRange = 24.0
    var fadeInMs = 120.0
    var fadeOutMs = 180.0
}

private struct ColorSpec {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var opacity: CGFloat

    init(hex: String, opacity: Double) {
        let rgb = Self.parse(hex: hex) ?? (255, 255, 255)
        red = CGFloat(rgb.0) / 255.0
        green = CGFloat(rgb.1) / 255.0
        blue = CGFloat(rgb.2) / 255.0
        self.opacity = CGFloat(max(0.0, min(1.0, opacity)))
    }

    func color() -> NSColor {
        NSColor(calibratedRed: red, green: green, blue: blue, alpha: opacity)
    }

    private static func parse(hex: String) -> (Int, Int, Int)? {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        guard value.count == 6, let number = Int(value, radix: 16) else {
            return nil
        }
        return ((number >> 16) & 0xff, (number >> 8) & 0xff, number & 0xff)
    }
}

private final class Logger {
    private let file: URL
    private let formatter = ISO8601DateFormatter()
    private let queue = DispatchQueue(label: "CodexPetLimitRingsMac.Logger")

    init(directory: URL) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("rings.log")
    }

    func write(_ message: String) {
        queue.async {
            let clipped = message.count > 1000 ? String(message.prefix(1000)) + " ...[truncated]" : message
            let line = "\(self.formatter.string(from: Date())) \(clipped)\n"
            guard let data = line.data(using: .utf8) else { return }
            if FileManager.default.fileExists(atPath: self.file.path) {
                if let handle = try? FileHandle(forWritingTo: self.file) {
                    _ = try? handle.seekToEnd()
                    try? handle.write(contentsOf: data)
                    try? handle.close()
                }
            } else {
                try? data.write(to: self.file)
            }
        }
    }
}

private final class SettingsLoader {
    private let settingsPath: URL
    private let defaultsPath: URL
    private var lastModificationDate: Date?

    init(projectRoot: URL, settingsPath: URL) {
        self.settingsPath = settingsPath
        defaultsPath = projectRoot.appendingPathComponent("settings.defaults.json")
    }

    func ensureSettingsFile() {
        let directory = settingsPath.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard !FileManager.default.fileExists(atPath: settingsPath.path) else { return }
        if FileManager.default.fileExists(atPath: defaultsPath.path) {
            try? FileManager.default.copyItem(at: defaultsPath, to: settingsPath)
        } else {
            let fallback = """
            {"version":1,"language":"auto","colors":{"primary":"#3CEBBD","secondary":"#56B2FF","warning":"#FF4238","caution":"#FFAE33","track":"#FFFFFF","readoutText":"#FFFFFF","outerReadoutBackground":"#0D181E","innerReadoutBackground":"#0F1624"},"opacity":{"primary":0.67,"secondary":0.63,"warning":0.73,"track":0.09,"readout":0.71,"readoutText":0.94},"text":{"fontSize":10.5,"lineHeight":13},"layout":{"ringGap":22},"behavior":{"alwaysShowRings":false,"hoverRange":24,"fadeInMs":120,"fadeOutMs":180}}
            """
            try? (fallback + "\n").write(to: settingsPath, atomically: true, encoding: .utf8)
        }
    }

    func load(force: Bool = false) -> (Style, Bool) {
        ensureSettingsFile()
        let modificationDate = (try? FileManager.default.attributesOfItem(atPath: settingsPath.path)[.modificationDate]) as? Date
        if !force, modificationDate == lastModificationDate {
            return (Style(), false)
        }
        lastModificationDate = modificationDate
        guard
            let data = try? Data(contentsOf: settingsPath),
            let object = try? JSONSerialization.jsonObject(with: data),
            let root = object as? [String: Any]
        else {
            return (Style(), true)
        }
        return (Self.style(from: root), true)
    }

    static func style(from root: [String: Any]) -> Style {
        let colors = root["colors"] as? [String: Any] ?? [:]
        let opacity = root["opacity"] as? [String: Any] ?? [:]
        let text = root["text"] as? [String: Any] ?? [:]
        let layout = root["layout"] as? [String: Any] ?? [:]
        let behavior = root["behavior"] as? [String: Any] ?? [:]
        var style = Style()

        let language = string(root["language"])?.lowercased() ?? "auto"
        style.language = ["auto", "ko", "en", "ja", "zh"].contains(language) ? language : "auto"
        style.primary = ColorSpec(hex: string(colors["primary"]) ?? "#3CEBBD", opacity: number(opacity["primary"]) ?? 0.67)
        style.secondary = ColorSpec(hex: string(colors["secondary"]) ?? "#56B2FF", opacity: number(opacity["secondary"]) ?? 0.63)
        let warningOpacity = number(opacity["warning"]) ?? 0.73
        style.warning = ColorSpec(hex: string(colors["warning"]) ?? "#FF4238", opacity: warningOpacity)
        style.caution = ColorSpec(hex: string(colors["caution"]) ?? "#FFAE33", opacity: warningOpacity)
        style.track = ColorSpec(hex: string(colors["track"]) ?? "#FFFFFF", opacity: number(opacity["track"]) ?? 0.09)
        style.readoutText = ColorSpec(hex: string(colors["readoutText"]) ?? "#FFFFFF", opacity: number(opacity["readoutText"]) ?? 0.94)
        style.outerReadoutBackground = ColorSpec(hex: string(colors["outerReadoutBackground"]) ?? "#0D181E", opacity: number(opacity["readout"]) ?? 0.71)
        style.innerReadoutBackground = ColorSpec(hex: string(colors["innerReadoutBackground"]) ?? "#0F1624", opacity: number(opacity["readout"]) ?? 0.71)
        style.fontSize = clamp(number(text["fontSize"]) ?? 10.5, 8.0, 24.0)
        style.lineHeight = clamp(number(text["lineHeight"]) ?? 13.0, 10.0, 32.0)
        style.ringGap = clamp(number(layout["ringGap"]) ?? 22.0, 0.0, 96.0)
        style.alwaysShowRings = bool(behavior["alwaysShowRings"]) ?? false
        style.hoverRange = clamp(number(behavior["hoverRange"]) ?? 24.0, 0.0, 96.0)
        style.fadeInMs = clamp(number(behavior["fadeInMs"]) ?? 120.0, 0.0, 1000.0)
        style.fadeOutMs = clamp(number(behavior["fadeOutMs"]) ?? 180.0, 0.0, 1000.0)
        return style
    }
}

private final class PetStateReader {
    private let statePath: URL
    private let coordinateMode: CoordinateMode
    private var lastModificationDate: Date?
    private var cachedLayout: RawPetLayout?
    private var cachedRect: CGRect?

    init(codexHome: URL, coordinateMode: CoordinateMode) {
        statePath = codexHome.appendingPathComponent(".codex-global-state.json")
        self.coordinateMode = coordinateMode
    }

    func readRawRoot() -> [String: Any]? {
        guard
            let data = try? Data(contentsOf: statePath),
            let object = try? JSONSerialization.jsonObject(with: data)
        else {
            return nil
        }
        return object as? [String: Any]
    }

    func readPetRect() -> CGRect? {
        guard let layout = readPetLayout() else { return nil }
        cachedRect = Self.convertToCocoa(raw: layout.mascotRect(), mode: coordinateMode)
        return cachedRect
    }

    func readPetLayout() -> RawPetLayout? {
        guard FileManager.default.fileExists(atPath: statePath.path) else {
            lastModificationDate = nil
            cachedLayout = nil
            cachedRect = nil
            return nil
        }
        let modificationDate = (try? FileManager.default.attributesOfItem(atPath: statePath.path)[.modificationDate]) as? Date
        if modificationDate == lastModificationDate {
            return cachedLayout
        }
        lastModificationDate = modificationDate

        guard let root = readRawRoot(), let layout = Self.rawPetLayout(from: root) else {
            cachedLayout = nil
            cachedRect = nil
            return nil
        }
        cachedLayout = layout
        cachedRect = Self.convertToCocoa(raw: layout.mascotRect(), mode: coordinateMode)
        return layout
    }

    static func rawPetRect(from root: [String: Any]) -> RawPetRect? {
        rawPetLayout(from: root)?.mascotRect()
    }

    static func rawPetLayout(from root: [String: Any]) -> RawPetLayout? {
        if let open = root["electron-avatar-overlay-open"] as? Bool, !open {
            return nil
        }
        guard let bounds = root["electron-avatar-overlay-bounds"] as? [String: Any] else {
            return nil
        }
        let mascot = (bounds["mascot"] as? [String: Any]) ?? (bounds["anchor"] as? [String: Any])
        guard
            let mascot,
            let boundsX = number(bounds["x"]),
            let boundsY = number(bounds["y"]),
            let boundsWidth = number(bounds["width"]),
            let boundsHeight = number(bounds["height"]),
            let left = number(mascot["left"]),
            let top = number(mascot["top"]),
            let width = number(mascot["width"]),
            let height = number(mascot["height"])
        else {
            return nil
        }
        return RawPetLayout(
            windowX: boundsX,
            windowY: boundsY,
            windowWidth: boundsWidth,
            windowHeight: boundsHeight,
            mascotLeft: left,
            mascotTop: top,
            mascotWidth: width,
            mascotHeight: height
        )
    }

    static func convertToCocoa(raw: RawPetRect, mode: CoordinateMode) -> CGRect {
        let rect = CGRect(x: raw.x, y: raw.y, width: raw.width, height: raw.height)
        if mode == .cocoa {
            return rect
        }

        let topLeft = convertTopLeftToCocoa(raw: raw)
        if mode == .topLeft {
            return topLeft
        }

        let directScore = screenContainmentScore(rect)
        let convertedScore = screenContainmentScore(topLeft)
        if convertedScore >= directScore {
            return topLeft
        }
        return rect
    }

    private static func convertTopLeftToCocoa(raw: RawPetRect) -> CGRect {
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            return CGRect(x: raw.x, y: raw.y, width: raw.width, height: raw.height)
        }
        let virtualTop = screens.map { $0.frame.maxY }.max() ?? 0.0
        let centerX = raw.x + raw.width / 2.0
        let centerY = raw.y + raw.height / 2.0
        for screen in screens {
            let topY = virtualTop - screen.frame.maxY
            let bottomY = topY + screen.frame.height
            if centerX >= screen.frame.minX,
               centerX <= screen.frame.maxX,
               centerY >= topY,
               centerY <= bottomY {
                let localTop = raw.y - topY
                return CGRect(
                    x: raw.x,
                    y: screen.frame.maxY - localTop - raw.height,
                    width: raw.width,
                    height: raw.height
                )
            }
        }
        let primary = screens[0].frame
        return CGRect(
            x: raw.x,
            y: primary.maxY - raw.y - raw.height,
            width: raw.width,
            height: raw.height
        )
    }

    private static func screenContainmentScore(_ rect: CGRect) -> CGFloat {
        NSScreen.screens
            .map { $0.frame.intersection(rect).width * $0.frame.intersection(rect).height }
            .max() ?? 0.0
    }
}

private final class PetWindowReader {
    private let coordinateMode: CoordinateMode

    init(coordinateMode: CoordinateMode) {
        self.coordinateMode = coordinateMode
    }

    func readPetRect(layout: RawPetLayout) -> CGRect? {
        guard let window = readPetWindow(layout: layout) else { return nil }
        let raw = layout.mascotRect(windowX: window.x, windowY: window.y)
        return PetStateReader.convertToCocoa(raw: raw, mode: coordinateMode)
    }

    private func readPetWindow(layout: RawPetLayout) -> RawWindowRect? {
        guard
            let infoList = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]
        else {
            return nil
        }

        let candidates = infoList.compactMap { info -> RawWindowRect? in
            guard
                string(info[kCGWindowOwnerName as String]) == "Codex",
                let layerValue = number(info[kCGWindowLayer as String]),
                let alpha = number(info[kCGWindowAlpha as String]),
                alpha > 0.0,
                let bounds = info[kCGWindowBounds as String] as? [String: Any],
                let x = number(bounds["X"]),
                let y = number(bounds["Y"]),
                let width = number(bounds["Width"]),
                let height = number(bounds["Height"]),
                width >= 20.0,
                height >= 20.0,
                width <= 800.0,
                height <= 800.0
            else {
                return nil
            }
            return RawWindowRect(x: x, y: y, width: width, height: height, layer: Int(layerValue))
        }

        guard !candidates.isEmpty else { return nil }

        let sizeTolerance = max(10.0, max(layout.windowWidth, layout.windowHeight) * 0.08)
        let sizeMatches = candidates.filter {
            abs($0.width - layout.windowWidth) <= sizeTolerance &&
            abs($0.height - layout.windowHeight) <= sizeTolerance
        }
        let pool = sizeMatches.isEmpty ? candidates : sizeMatches
        return pool.min { score(window: $0, layout: layout) < score(window: $1, layout: layout) }
    }

    private func score(window: RawWindowRect, layout: RawPetLayout) -> Double {
        let sizeScore = abs(window.width - layout.windowWidth) + abs(window.height - layout.windowHeight)
        let distanceScore = hypot(window.x - layout.windowX, window.y - layout.windowY) * 0.01
        let layerScore = window.layer == 3 ? 0.0 : Double(abs(window.layer - 3)) * 10.0
        return sizeScore * 10.0 + distanceScore + layerScore
    }
}

private final class UsageReader {
    private let codexHome: URL
    private let noLiveUsage: Bool
    private let logger: Logger

    init(codexHome: URL, noLiveUsage: Bool, logger: Logger) {
        self.codexHome = codexHome
        self.noLiveUsage = noLiveUsage
        self.logger = logger
    }

    func readUsage() -> UsageSnapshot? {
        if let live = readLiveUsage() {
            return live
        }
        return readLogUsage()
    }

    private func readLiveUsage() -> UsageSnapshot? {
        if noLiveUsage {
            return nil
        }
        let authPath = codexHome.appendingPathComponent("auth.json")
        guard
            let data = try? Data(contentsOf: authPath),
            let object = try? JSONSerialization.jsonObject(with: data),
            let auth = object as? [String: Any],
            let tokens = auth["tokens"] as? [String: Any],
            let token = string(tokens["access_token"]),
            !token.isEmpty
        else {
            return nil
        }

        var request = URLRequest(url: endpoint)
        request.timeoutInterval = 8.0
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let semaphore = DispatchSemaphore(value: 0)
        var output: UsageSnapshot?
        var failure: Error?
        let task = URLSession.shared.dataTask(with: request) { data, _, error in
            defer { semaphore.signal() }
            if let error {
                failure = error
                return
            }
            guard
                let data,
                let object = try? JSONSerialization.jsonObject(with: data),
                let payload = object as? [String: Any]
            else {
                return
            }
            output = Self.convertUsagePayload(payload, source: "live")
        }
        task.resume()
        if semaphore.wait(timeout: .now() + 9.0) == .timedOut {
            task.cancel()
            logger.write("Live usage lookup timed out.")
            return nil
        }
        if let failure {
            logger.write("Live usage lookup failed: \(failure.localizedDescription)")
        }
        return output
    }

    private func readLogUsage() -> UsageSnapshot? {
        let logs2 = codexHome.appendingPathComponent("logs_2.sqlite")
        let logs1 = codexHome.appendingPathComponent("logs_1.sqlite")
        let logs = FileManager.default.fileExists(atPath: logs2.path) ? logs2 : logs1
        guard FileManager.default.fileExists(atPath: logs.path) else {
            return nil
        }
        let sqlitePath = "/usr/bin/sqlite3"
        guard FileManager.default.isExecutableFile(atPath: sqlitePath) else {
            return nil
        }

        let query = """
        SELECT feedback_log_body
        FROM logs
        WHERE feedback_log_body LIKE '%"type":"codex.rate_limits"%'
        ORDER BY ts DESC, ts_nanos DESC, id DESC
        LIMIT 1;
        """
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: sqlitePath)
        process.arguments = ["-readonly", logs.path, query]
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            logger.write("SQLite log lookup failed: \(error.localizedDescription)")
            return nil
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            logger.write("SQLite log lookup exited with \(process.terminationStatus).")
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard
            let body = String(data: data, encoding: .utf8),
            let raw = Self.extractRateLimitJSON(from: body),
            let jsonData = raw.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: jsonData),
            let payload = object as? [String: Any]
        else {
            return nil
        }
        return Self.convertUsagePayload(payload, source: "log")
    }

    private static func extractRateLimitJSON(from body: String) -> String? {
        guard let range = body.range(of: #"{"type":"codex.rate_limits""#) else {
            return nil
        }
        var depth = 0
        var inString = false
        var escaping = false
        var endIndex: String.Index?
        var index = range.lowerBound
        while index < body.endIndex {
            let ch = body[index]
            if inString {
                if escaping {
                    escaping = false
                } else if ch == "\\" {
                    escaping = true
                } else if ch == "\"" {
                    inString = false
                }
            } else if ch == "\"" {
                inString = true
            } else if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 {
                    endIndex = body.index(after: index)
                    break
                }
            }
            index = body.index(after: index)
        }
        guard let endIndex else { return nil }
        return String(body[range.lowerBound..<endIndex])
    }

    private static func convertUsagePayload(_ payload: [String: Any], source: String) -> UsageSnapshot? {
        let rate = (payload["rate_limit"] as? [String: Any]) ?? (payload["rate_limits"] as? [String: Any])
        guard let rate else { return nil }
        let primary = (rate["primary"] as? [String: Any]) ?? (rate["primary_window"] as? [String: Any])
        let secondary = (rate["secondary"] as? [String: Any]) ?? (rate["secondary_window"] as? [String: Any])
        let primaryRemaining = bucketRemaining(primary)
        let secondaryRemaining = bucketRemaining(secondary)
        if primaryRemaining == nil, secondaryRemaining == nil {
            return nil
        }
        return UsageSnapshot(
            source: source,
            plan: string(payload["plan_type"]) ?? string(payload["plan"]),
            primaryRemaining: primaryRemaining,
            secondaryRemaining: secondaryRemaining,
            primaryResetAt: bucketResetAt(primary),
            secondaryResetAt: bucketResetAt(secondary),
            primaryWindowSeconds: bucketWindowSeconds(primary),
            secondaryWindowSeconds: bucketWindowSeconds(secondary),
            observedAt: Date()
        )
    }

    private static func bucketRemaining(_ bucket: [String: Any]?) -> Double? {
        guard let bucket else { return nil }
        if let remaining = number(bucket["remaining_percent"]) {
            return clamp(remaining, 0.0, 100.0)
        }
        if let used = number(bucket["used_percent"]) {
            return clamp(100.0 - used, 0.0, 100.0)
        }
        return nil
    }

    private static func bucketWindowSeconds(_ bucket: [String: Any]?) -> Double? {
        guard let bucket else { return nil }
        if let value = number(bucket["limit_window_seconds"]) { return value }
        if let value = number(bucket["window_seconds"]) { return value }
        if let value = number(bucket["window_minutes"]) { return value * 60.0 }
        return nil
    }

    private static func bucketResetAt(_ bucket: [String: Any]?) -> Date? {
        guard let bucket else { return nil }
        for key in ["reset_at", "resets_at", "reset_time", "expires_at", "window_reset_at"] {
            if let date = convertResetValue(bucket[key], resetAfterSeconds: nil) {
                return date
            }
        }
        for key in ["reset_after_seconds", "seconds_until_reset", "reset_in_seconds"] {
            if let seconds = number(bucket[key]) {
                return Date().addingTimeInterval(seconds)
            }
        }
        return nil
    }

    private static func convertResetValue(_ value: Any?, resetAfterSeconds: Any?) -> Date? {
        if let value {
            if let numeric = number(value) {
                let seconds = numeric > 999_999_999_999 ? numeric / 1000.0 : numeric
                return Date(timeIntervalSince1970: seconds)
            }
            if let raw = string(value) {
                let iso = ISO8601DateFormatter()
                if let date = iso.date(from: raw) {
                    return date
                }
                let parser = DateFormatter()
                parser.locale = Locale(identifier: "en_US_POSIX")
                parser.dateFormat = "yyyy-MM-dd HH:mm:ss"
                if let date = parser.date(from: raw) {
                    return date
                }
            }
        }
        if let seconds = number(resetAfterSeconds) {
            return Date().addingTimeInterval(seconds)
        }
        return nil
    }
}

private final class RingView: NSView {
    var style = Style()
    var primaryRemaining: Double?
    var secondaryRemaining: Double?
    var outerRadius: CGFloat = 50.0
    var innerRadius: CGFloat = 37.0

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        drawTrack(context: context, center: center, radius: outerRadius, width: 7.0, color: style.track.color())
        drawTrack(context: context, center: center, radius: innerRadius, width: 4.5, color: style.track.color().withAlphaComponent(max(0.04, style.track.opacity - 0.02)))
        drawArc(context: context, center: center, radius: outerRadius, width: 7.0, percent: primaryRemaining ?? 0.0, color: capacityColor(primaryRemaining ?? 0.0, secondary: false))
        drawArc(context: context, center: center, radius: innerRadius, width: 4.5, percent: secondaryRemaining ?? 0.0, color: capacityColor(secondaryRemaining ?? 0.0, secondary: true))
    }

    private func drawTrack(context: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat, color: NSColor) {
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        context.strokePath()
        context.restoreGState()
    }

    private func drawArc(context: CGContext, center: CGPoint, radius: CGFloat, width: CGFloat, percent: Double, color: NSColor) {
        let clamped = max(0.0, min(100.0, percent))
        guard clamped > 0.1 else { return }
        let endPercent = min(99.9, clamped) / 100.0
        context.saveGState()
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(width)
        context.setLineCap(.round)
        context.addArc(
            center: center,
            radius: radius,
            startAngle: CGFloat.pi / 2.0,
            endAngle: CGFloat.pi / 2.0 - CGFloat.pi * 2.0 * CGFloat(endPercent),
            clockwise: true
        )
        context.strokePath()
        context.restoreGState()
    }

    private func capacityColor(_ remaining: Double, secondary: Bool) -> NSColor {
        if remaining <= 12.0 { return style.warning.color() }
        if remaining <= 30.0 { return style.caution.color() }
        return secondary ? style.secondary.color() : style.primary.color()
    }
}

private final class ReadoutView: NSView {
    var text = "" {
        didSet { invalidateIntrinsicContentSize(); needsDisplay = true }
    }
    var foreground = NSColor.white
    var background = NSColor.black.withAlphaComponent(0.7)
    var fontSize = 10.5
    var lineHeight = 13.0

    override var isOpaque: Bool { false }

    override var intrinsicContentSize: NSSize {
        let attributes = textAttributes()
        let size = (text as NSString).boundingRect(
            with: NSSize(width: 360.0, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: attributes
        ).size
        return NSSize(width: ceil(size.width) + 16.0, height: ceil(size.height) + 10.0)
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = NSBezierPath(roundedRect: rect, xRadius: 7.0, yRadius: 7.0)
        background.setFill()
        path.fill()
        let textRect = bounds.insetBy(dx: 8.0, dy: 5.0)
        (text as NSString).draw(with: textRect, options: [.usesLineFragmentOrigin], attributes: textAttributes())
    }

    private func textAttributes() -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = CGFloat(lineHeight)
        paragraph.maximumLineHeight = CGFloat(lineHeight)
        return [
            .font: NSFont.systemFont(ofSize: CGFloat(fontSize), weight: .medium),
            .foregroundColor: foreground,
            .paragraphStyle: paragraph
        ]
    }
}

private final class AppController: NSObject, NSApplicationDelegate {
    private let options: Options
    private let logger: Logger
    private let settingsLoader: SettingsLoader
    private let petReader: PetStateReader
    private let petWindowReader: PetWindowReader
    private let usageReader: UsageReader
    private let usageQueue = DispatchQueue(label: "CodexPetLimitRingsMac.Usage")

    private var style = Style()
    private var usage = UsageSnapshot(source: "none")
    private var displayedPrimary: Double?
    private var displayedSecondary: Double?
    private var hasUsageSnapshot = false
    private var lastPetRect: CGRect?
    private var ringsEnabled = true
    private var ringVisible = false
    private var lastHoverSignature = ""

    private var overlayWindow: NSPanel!
    private var ringView: RingView!
    private var outerReadoutWindow: NSPanel!
    private var innerReadoutWindow: NSPanel!
    private var outerReadoutView = ReadoutView()
    private var innerReadoutView = ReadoutView()
    private var statusItem: NSStatusItem?
    private var showMenuItem: NSMenuItem?
    private var statusMenuItem: NSMenuItem?

    private var petTimer: Timer?
    private var frameTimer: Timer?
    private var usageTimer: Timer?
    private var settingsTimer: Timer?

    init(options: Options) {
        self.options = options
        logger = Logger(directory: options.logDirectory)
        settingsLoader = SettingsLoader(projectRoot: options.projectRoot, settingsPath: options.settingsPath)
        petReader = PetStateReader(codexHome: options.codexHome, coordinateMode: options.coordinateMode)
        petWindowReader = PetWindowReader(coordinateMode: options.coordinateMode)
        usageReader = UsageReader(codexHome: options.codexHome, noLiveUsage: options.noLiveUsage, logger: logger)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        logger.write("Starting \(productName).")
        writePidFile()
        let loaded = settingsLoader.load(force: true)
        style = loaded.0
        createWindows()
        if !options.noStatusItem {
            createStatusItem()
        }
        updateUsageState()
        updatePetFrame()
        startTimers()
    }

    func applicationWillTerminate(_ notification: Notification) {
        logger.write("Stopping \(productName).")
        removePidFile()
    }

    private func writePidFile() {
        guard let pidFile = options.pidFile else { return }
        try? FileManager.default.createDirectory(at: pidFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? "\(getpid())\n".write(to: pidFile, atomically: true, encoding: .utf8)
    }

    private func removePidFile() {
        guard let pidFile = options.pidFile else { return }
        try? FileManager.default.removeItem(at: pidFile)
    }

    private func createWindows() {
        ringView = RingView(frame: CGRect(x: 0, y: 0, width: 120, height: 120))
        ringView.style = style
        overlayWindow = makePanel(contentView: ringView)
        overlayWindow.level = .floating
        overlayWindow.alphaValue = 0.0

        outerReadoutWindow = makePanel(contentView: outerReadoutView)
        innerReadoutWindow = makePanel(contentView: innerReadoutView)
        outerReadoutWindow.level = .statusBar
        innerReadoutWindow.level = .statusBar
        applyStyle()
    }

    private func makePanel(contentView: NSView) -> NSPanel {
        let panel = NSPanel(
            contentRect: contentView.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = contentView
        return panel
    }

    private func createStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            if let image = NSImage(systemSymbolName: "circle.dashed", accessibilityDescription: "Codex Rings") {
                button.image = image
            } else {
                button.title = "Codex"
            }
        }
        let menu = NSMenu()
        statusMenuItem = NSMenuItem(title: "Waiting for /pet", action: nil, keyEquivalent: "")
        statusMenuItem?.isEnabled = false
        menu.addItem(statusMenuItem!)

        let showItem = NSMenuItem(title: uiText("ShowRings"), action: #selector(toggleRings(_:)), keyEquivalent: "")
        showItem.target = self
        showItem.state = .on
        showMenuItem = showItem
        menu.addItem(showItem)

        let refresh = NSMenuItem(title: uiText("RefreshNow"), action: #selector(refreshNow(_:)), keyEquivalent: "r")
        refresh.target = self
        menu.addItem(refresh)

        let settings = NSMenuItem(title: uiText("Dashboard"), action: #selector(openSettings(_:)), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        let logs = NSMenuItem(title: uiText("OpenLogs"), action: #selector(openLogs(_:)), keyEquivalent: "")
        logs.target = self
        menu.addItem(logs)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: uiText("Quit"), action: #selector(quit(_:)), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
    }

    private func startTimers() {
        petTimer = Timer.scheduledTimer(withTimeInterval: max(0.02, options.petPollMs / 1000.0), repeats: true) { [weak self] _ in
            self?.updatePetFrame()
        }
        frameTimer = Timer.scheduledTimer(withTimeInterval: max(0.06, options.idleFramePollMs / 1000.0), repeats: true) { [weak self] _ in
            self?.updateFrame()
        }
        usageTimer = Timer.scheduledTimer(withTimeInterval: max(5.0, options.usagePollSeconds), repeats: true) { [weak self] _ in
            self?.updateUsageState()
        }
        settingsTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.reloadSettingsIfChanged()
        }
    }

    private func updateUsageState() {
        usageQueue.async { [weak self] in
            guard let self else { return }
            let next = self.usageReader.readUsage()
            DispatchQueue.main.async {
                guard let next else { return }
                self.usage = next
                if !self.hasUsageSnapshot {
                    self.displayedPrimary = next.primaryRemaining
                    self.displayedSecondary = next.secondaryRemaining
                    self.hasUsageSnapshot = true
                    self.logger.write("Usage snapshot initialized: source=\(next.source), 5h=\(formatPercent(next.primaryRemaining)), weekly=\(formatPercent(next.secondaryRemaining))")
                }
                self.updateRingValues()
                self.updateStatusText()
            }
        }
    }

    private func updatePetFrame() {
        guard ringsEnabled else {
            setRingVisible(false)
            return
        }
        guard let layout = petReader.readPetLayout() else {
            lastPetRect = nil
            setRingVisible(false)
            updateStatusText(waiting: true)
            return
        }
        let petRect = petWindowReader.readPetRect(layout: layout)
            ?? PetStateReader.convertToCocoa(raw: layout.mascotRect(), mode: options.coordinateMode)
        applyPetFrame(petRect)
    }

    private func applyPetFrame(_ petRect: CGRect, updateStatus: Bool = true) {
        lastPetRect = petRect
        let ringPadding = style.ringGap + 16.0
        let ringSize = max(petRect.width, petRect.height) + ringPadding * 2.0
        let frame = CGRect(
            x: petRect.midX - ringSize / 2.0,
            y: petRect.midY - ringSize / 2.0,
            width: ringSize,
            height: ringSize
        )
        overlayWindow.setFrame(frame, display: true)
        ringView.frame = CGRect(origin: .zero, size: frame.size)
        ringView.outerRadius = ringSize / 2.0 - 16.0
        ringView.innerRadius = ringView.outerRadius - 13.0
        ringView.needsDisplay = true
        updateHoverVisibility()
        updateHoverReadout()
        if updateStatus {
            updateStatusText()
        }
    }

    private func updateFrame() {
        stepUsageAnimation()
        updateHoverVisibility()
        updateHoverReadout()
    }

    private func stepUsageAnimation() {
        guard hasUsageSnapshot else { return }
        let nextPrimary = stepValue(displayedPrimary, target: usage.primaryRemaining)
        let nextSecondary = stepValue(displayedSecondary, target: usage.secondaryRemaining)
        if nextPrimary != displayedPrimary || nextSecondary != displayedSecondary {
            displayedPrimary = nextPrimary
            displayedSecondary = nextSecondary
            updateRingValues()
            setFrameTimer(fast: true)
        } else {
            setFrameTimer(fast: false)
        }
    }

    private func stepValue(_ current: Double?, target: Double?) -> Double? {
        guard let target else { return current }
        guard let current else { return target }
        let delta = target - current
        if abs(delta) < 0.05 {
            return target
        }
        return current + delta * options.usageAnimationFactor
    }

    private func updateRingValues() {
        ringView.primaryRemaining = displayedPrimary ?? usage.primaryRemaining
        ringView.secondaryRemaining = displayedSecondary ?? usage.secondaryRemaining
        ringView.needsDisplay = true
        updateReadoutText()
    }

    private func updateHoverVisibility() {
        guard let pet = lastPetRect else {
            setRingVisible(false)
            return
        }
        if style.alwaysShowRings {
            setRingVisible(true)
            return
        }
        let mouse = NSEvent.mouseLocation
        let overPet = pet.contains(mouse)
        let overRing = ringVisible && cursorInRingRange(mouse)
        setRingVisible(overPet || overRing)
    }

    private func cursorInRingRange(_ mouse: CGPoint) -> Bool {
        guard overlayWindow.frame.width > 1.0 else { return false }
        let frame = overlayWindow.frame
        let center = CGPoint(x: frame.midX, y: frame.midY)
        let dx = mouse.x - center.x
        let dy = mouse.y - center.y
        let distance = sqrt(dx * dx + dy * dy)
        return distance <= ringView.outerRadius + CGFloat(style.hoverRange)
    }

    private func updateHoverReadout() {
        guard ringVisible, overlayWindow.frame.contains(NSEvent.mouseLocation) else {
            hideReadouts()
            return
        }
        let mouse = NSEvent.mouseLocation
        let frame = overlayWindow.frame
        let local = CGPoint(x: mouse.x - frame.minX, y: mouse.y - frame.minY)
        let center = CGPoint(x: frame.width / 2.0, y: frame.height / 2.0)
        let distance = hypot(local.x - center.x, local.y - center.y)
        let outerDelta = abs(distance - ringView.outerRadius)
        let innerDelta = abs(distance - ringView.innerRadius)
        guard min(outerDelta, innerDelta) <= 18.0 else {
            hideReadouts()
            return
        }
        let ring = outerDelta <= innerDelta ? "Outer" : "Inner"
        let signature = "\(ring)|\(Int(local.x))|\(Int(local.y))"
        if signature == lastHoverSignature {
            return
        }
        lastHoverSignature = signature
        if ring == "Outer" {
            innerReadoutWindow.orderOut(nil)
            showReadout(window: outerReadoutWindow, view: outerReadoutView, near: mouse)
        } else {
            outerReadoutWindow.orderOut(nil)
            showReadout(window: innerReadoutWindow, view: innerReadoutView, near: mouse)
        }
    }

    private func showReadout(window: NSPanel, view: ReadoutView, near point: CGPoint) {
        view.invalidateIntrinsicContentSize()
        let size = view.intrinsicContentSize
        view.frame = CGRect(origin: .zero, size: size)
        let frame = readoutFrame(size: size, near: point)
        window.setFrame(frame, display: true)
        window.orderFront(nil)
    }

    private func readoutFrame(size: CGSize, near point: CGPoint) -> CGRect {
        let margin = 12.0
        let pet = lastPetRect
        var candidates: [CGRect] = []
        if let pet {
            candidates.append(CGRect(x: pet.maxX + margin, y: point.y - size.height / 2.0, width: size.width, height: size.height))
            candidates.append(CGRect(x: pet.minX - size.width - margin, y: point.y - size.height / 2.0, width: size.width, height: size.height))
            candidates.append(CGRect(x: point.x - size.width / 2.0, y: pet.maxY + margin, width: size.width, height: size.height))
            candidates.append(CGRect(x: point.x - size.width / 2.0, y: pet.minY - size.height - margin, width: size.width, height: size.height))
        }
        candidates.append(CGRect(x: point.x + margin, y: point.y - size.height / 2.0, width: size.width, height: size.height))
        candidates.append(CGRect(x: point.x - size.width - margin, y: point.y - size.height / 2.0, width: size.width, height: size.height))

        let visible = NSScreen.screens.first { $0.frame.contains(point) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        for candidate in candidates {
            let clamped = clamp(rect: candidate, to: visible.insetBy(dx: 4.0, dy: 4.0))
            if let pet, clamped.intersects(pet) {
                continue
            }
            return clamped
        }
        return clamp(rect: candidates[0], to: visible.insetBy(dx: 4.0, dy: 4.0))
    }

    private func hideReadouts() {
        lastHoverSignature = ""
        outerReadoutWindow.orderOut(nil)
        innerReadoutWindow.orderOut(nil)
    }

    private func setRingVisible(_ visible: Bool) {
        if ringVisible == visible {
            return
        }
        ringVisible = visible
        if visible {
            overlayWindow.alphaValue = 0.0
            overlayWindow.orderFront(nil)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = style.fadeInMs / 1000.0
                overlayWindow.animator().alphaValue = 1.0
            }
        } else {
            hideReadouts()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = style.fadeOutMs / 1000.0
                overlayWindow.animator().alphaValue = 0.0
            } completionHandler: {
                if !self.ringVisible {
                    self.overlayWindow.orderOut(nil)
                }
            }
        }
    }

    private func setFrameTimer(fast: Bool) {
        let target = max(0.06, (fast ? options.framePollMs : options.idleFramePollMs) / 1000.0)
        if let frameTimer, abs(frameTimer.timeInterval - target) > 0.001 {
            frameTimer.invalidate()
            self.frameTimer = Timer.scheduledTimer(withTimeInterval: target, repeats: true) { [weak self] _ in
                self?.updateFrame()
            }
        }
    }

    private func reloadSettingsIfChanged() {
        let loaded = settingsLoader.load()
        guard loaded.1 else { return }
        style = loaded.0
        applyStyle()
        logger.write("Settings reloaded from \(options.settingsPath.path).")
    }

    private func applyStyle() {
        ringView.style = style
        ringView.needsDisplay = true
        outerReadoutView.foreground = style.readoutText.color()
        outerReadoutView.background = style.outerReadoutBackground.color()
        outerReadoutView.fontSize = style.fontSize
        outerReadoutView.lineHeight = style.lineHeight
        innerReadoutView.foreground = style.readoutText.color()
        innerReadoutView.background = style.innerReadoutBackground.color()
        innerReadoutView.fontSize = style.fontSize
        innerReadoutView.lineHeight = style.lineHeight
        updateReadoutText()
        showMenuItem?.title = uiText("ShowRings")
    }

    private func updateReadoutText() {
        outerReadoutView.text = readoutText(ring: "Outer")
        innerReadoutView.text = readoutText(ring: "Inner")
    }

    private func updateStatusText(waiting: Bool = false) {
        if waiting {
            statusMenuItem?.title = "Waiting for /pet"
            return
        }
        statusMenuItem?.title = "\(formatPercent(usage.primaryRemaining)) 5h, \(formatPercent(usage.secondaryRemaining)) weekly"
    }

    private func effectiveLanguage() -> String {
        if ["ko", "en", "ja", "zh"].contains(style.language) {
            return style.language
        }
        let language = Locale.preferredLanguages.first?.lowercased() ?? ""
        if language.hasPrefix("ko") { return "ko" }
        if language.hasPrefix("ja") { return "ja" }
        if language.hasPrefix("zh") { return "zh" }
        return "en"
    }

    private func uiText(_ key: String) -> String {
        switch effectiveLanguage() {
        case "ko":
            return [
                "ShowRings": "링 표시",
                "RefreshNow": "지금 새로고침",
                "Dashboard": "대시보드",
                "Settings": "설정",
                "OpenLogs": "로그 열기",
                "Quit": "종료"
            ][key] ?? key
        case "ja":
            return [
                "ShowRings": "リングを表示",
                "RefreshNow": "今すぐ更新",
                "Dashboard": "ダッシュボード",
                "Settings": "設定",
                "OpenLogs": "ログを開く",
                "Quit": "終了"
            ][key] ?? key
        case "zh":
            return [
                "ShowRings": "显示圆环",
                "RefreshNow": "立即刷新",
                "Dashboard": "仪表板",
                "Settings": "设置",
                "OpenLogs": "打开日志",
                "Quit": "退出"
            ][key] ?? key
        default:
            return [
                "ShowRings": "Show Rings",
                "RefreshNow": "Refresh Now",
                "Dashboard": "Dashboard",
                "Settings": "Settings",
                "OpenLogs": "Open Logs",
                "Quit": "Quit"
            ][key] ?? key
        }
    }

    private func readoutText(ring: String) -> String {
        let language = effectiveLanguage()
        if ring == "Outer" {
            let label = windowLabel(seconds: usage.primaryWindowSeconds, fallback: "5h")
            if language == "ko" { return "\(label) 한도  \(formatPercent(usage.primaryRemaining)) 남음\n\(resetDetail(usage.primaryResetAt))" }
            if language == "ja" { return "\(label)制限  残り\(formatPercent(usage.primaryRemaining))\n\(resetDetail(usage.primaryResetAt))" }
            if language == "zh" { return "\(label)限制  剩余\(formatPercent(usage.primaryRemaining))\n\(resetDetail(usage.primaryResetAt))" }
            return "\(label) limit  \(formatPercent(usage.primaryRemaining)) left\n\(resetDetail(usage.primaryResetAt))"
        }
        let fallback: String
        if language == "ko" { fallback = "주간" } else if language == "ja" { fallback = "週次" } else if language == "zh" { fallback = "每周" } else { fallback = "Weekly" }
        let label = windowLabel(seconds: usage.secondaryWindowSeconds, fallback: fallback)
        if language == "ko" { return "\(label)  \(formatPercent(usage.secondaryRemaining)) 남음\n\(resetDetail(usage.secondaryResetAt))" }
        if language == "ja" { return "\(label)  残り\(formatPercent(usage.secondaryRemaining))\n\(resetDetail(usage.secondaryResetAt))" }
        if language == "zh" { return "\(label)  剩余\(formatPercent(usage.secondaryRemaining))\n\(resetDetail(usage.secondaryResetAt))" }
        return "\(label)  \(formatPercent(usage.secondaryRemaining)) left\n\(resetDetail(usage.secondaryResetAt))"
    }

    private func resetDetail(_ resetAt: Date?) -> String {
        let language = effectiveLanguage()
        guard let resetAt else {
            if language == "ko" { return "재설정 --" }
            if language == "ja" { return "リセット --" }
            if language == "zh" { return "重置 --" }
            return "Reset --"
        }
        let remaining = resetAt.timeIntervalSince(Date())
        let formatter = DateFormatter()
        formatter.locale = localeForLanguage(language)
        formatter.dateFormat = Calendar.current.isDateInToday(resetAt) ? "HH:mm" : dateFormatForLanguage(language)
        let timeText = formatter.string(from: resetAt)
        if language == "ko" { return "재설정 \(durationText(remaining)) (\(timeText))" }
        if language == "ja" { return "リセット \(durationText(remaining)) (\(timeText))" }
        if language == "zh" { return "重置 \(durationText(remaining)) (\(timeText))" }
        return "Reset \(durationText(remaining)) (\(timeText))"
    }

    private func windowLabel(seconds: Double?, fallback: String) -> String {
        guard let seconds else { return fallback }
        let language = effectiveLanguage()
        if abs(seconds - 18_000.0) < 180.0 { return "5h" }
        if abs(seconds - 604_800.0) < 3600.0 {
            if language == "ko" { return "주간" }
            if language == "ja" { return "週次" }
            if language == "zh" { return "每周" }
            return "Weekly"
        }
        if seconds >= 86_400.0 {
            let days = seconds / 86_400.0
            if language == "ko" { return "\(Int(days.rounded()))일" }
            if language == "ja" { return "\(Int(days.rounded()))日" }
            if language == "zh" { return "\(Int(days.rounded()))天" }
            return "\(Int(days.rounded()))d"
        }
        if seconds >= 3600.0 {
            let hours = seconds / 3600.0
            if language == "ko" { return "\(Int(hours.rounded()))시간" }
            if language == "ja" { return "\(Int(hours.rounded()))時間" }
            if language == "zh" { return "\(Int(hours.rounded()))小时" }
            return "\(Int(hours.rounded()))h"
        }
        let minutes = seconds / 60.0
        if language == "ko" { return "\(Int(minutes.rounded()))분" }
        if language == "ja" { return "\(Int(minutes.rounded()))分" }
        if language == "zh" { return "\(Int(minutes.rounded()))分钟" }
        return "\(Int(minutes.rounded()))m"
    }

    private func durationText(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(ceil(seconds)))
        let language = effectiveLanguage()
        if total >= 86_400 {
            let days = total / 86_400
            let hours = (total % 86_400) / 3600
            if language == "ko" { return "\(days)일 \(hours)시간" }
            if language == "ja" { return "\(days)日 \(hours)時間" }
            if language == "zh" { return "\(days)天 \(hours)小时" }
            return "\(days)d \(hours)h"
        }
        if total >= 3600 {
            let hours = total / 3600
            let minutes = (total % 3600) / 60
            if language == "ko" { return "\(hours)시간 \(minutes)분" }
            if language == "ja" { return "\(hours)時間 \(minutes)分" }
            if language == "zh" { return "\(hours)小时 \(minutes)分钟" }
            return "\(hours)h \(minutes)m"
        }
        if total >= 60 {
            let minutes = total / 60
            let seconds = total % 60
            if language == "ko" { return "\(minutes)분 \(seconds)초" }
            if language == "ja" { return "\(minutes)分 \(seconds)秒" }
            if language == "zh" { return "\(minutes)分钟 \(seconds)秒" }
            return "\(minutes)m \(seconds)s"
        }
        if language == "ko" { return "\(total)초" }
        if language == "ja" { return "\(total)秒" }
        if language == "zh" { return "\(total)秒" }
        return "\(total)s"
    }

    private func localeForLanguage(_ language: String) -> Locale {
        if language == "ko" { return Locale(identifier: "ko_KR") }
        if language == "ja" { return Locale(identifier: "ja_JP") }
        if language == "zh" { return Locale(identifier: "zh_CN") }
        return Locale(identifier: "en_US_POSIX")
    }

    private func dateFormatForLanguage(_ language: String) -> String {
        if language == "ko" { return "M월 d일 HH:mm" }
        if language == "ja" { return "M月d日 HH:mm" }
        if language == "zh" { return "M月d日 HH:mm" }
        return "MMM d HH:mm"
    }

    @objc private func toggleRings(_ sender: NSMenuItem) {
        ringsEnabled.toggle()
        sender.state = ringsEnabled ? .on : .off
        if ringsEnabled {
            updatePetFrame()
        } else {
            setRingVisible(false)
        }
    }

    @objc private func refreshNow(_ sender: NSMenuItem) {
        updateUsageState()
        updatePetFrame()
    }

    @objc private func openSettings(_ sender: NSMenuItem) {
        let script = options.projectRoot.appendingPathComponent("bin/macos/settings.sh")
        guard FileManager.default.isExecutableFile(atPath: script.path) else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [script.path, "--install-dir", options.projectRoot.path, "--settings-path", options.settingsPath.path]
        try? process.run()
    }

    @objc private func openLogs(_ sender: NSMenuItem) {
        NSWorkspace.shared.open(options.logDirectory)
    }

    @objc private func quit(_ sender: NSMenuItem) {
        NSApplication.shared.terminate(nil)
    }
}

private enum Diagnostics {
    static func run(options: Options) -> String {
        let petReader = PetStateReader(codexHome: options.codexHome, coordinateMode: options.coordinateMode)
        let root = petReader.readRawRoot()
        let raw = root.flatMap { PetStateReader.rawPetRect(from: $0) }
        let cocoa = raw.map { PetStateReader.convertToCocoa(raw: $0, mode: options.coordinateMode) }
        let overlayOpen = root?["electron-avatar-overlay-open"] ?? "unknown"
        let selectedAvatar = (((root?["electron-persisted-atom-state"] as? [String: Any])?["selected-avatar-id"]) as? String) ?? "unknown"
        let statePath = options.codexHome.appendingPathComponent(".codex-global-state.json")
        let authPath = options.codexHome.appendingPathComponent("auth.json")
        let logs2 = options.codexHome.appendingPathComponent("logs_2.sqlite")
        let logs1 = options.codexHome.appendingPathComponent("logs_1.sqlite")
        let lines = [
            "\(productName)",
            "ProjectRoot: \(options.projectRoot.path)",
            "CodexHome: \(options.codexHome.path)",
            "SettingsPath: \(options.settingsPath.path)",
            "LogDirectory: \(options.logDirectory.path)",
            "CodexStateFile: \(FileManager.default.fileExists(atPath: statePath.path))",
            "AuthFile: \(FileManager.default.fileExists(atPath: authPath.path))",
            "Logs2File: \(FileManager.default.fileExists(atPath: logs2.path))",
            "Logs1File: \(FileManager.default.fileExists(atPath: logs1.path))",
            "PetOverlayOpen: \(overlayOpen)",
            "SelectedAvatar: \(selectedAvatar)",
            "RawPetRect: \(raw.map { "\($0.x),\($0.y),\($0.width),\($0.height)" } ?? "none")",
            "CocoaPetRect: \(cocoa.map { "\($0.origin.x),\($0.origin.y),\($0.width),\($0.height)" } ?? "none")",
            "CoordinateMode: \(options.coordinateMode.rawValue)",
            "SwiftRuntime: \(ProcessInfo.processInfo.operatingSystemVersionString)"
        ]
        return lines.joined(separator: "\n")
    }
}

private func parseOptions(arguments: [String]) -> Options {
    let current = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    var options = Options(
        projectRoot: current,
        codexHome: URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".codex"),
        settingsPath: current.appendingPathComponent("settings.json"),
        logDirectory: current.appendingPathComponent("logs")
    )

    var index = 1
    func nextValue(_ name: String) -> String {
        guard index + 1 < arguments.count else {
            fputs("Missing value for \(name)\n", stderr)
            exit(2)
        }
        index += 1
        return arguments[index]
    }

    while index < arguments.count {
        let arg = arguments[index]
        switch arg {
        case "--project-root":
            options.projectRoot = expandPath(nextValue(arg))
        case "--codex-home":
            options.codexHome = expandPath(nextValue(arg))
        case "--settings-path":
            options.settingsPath = expandPath(nextValue(arg))
        case "--log-directory":
            options.logDirectory = expandPath(nextValue(arg))
        case "--no-live-usage":
            options.noLiveUsage = true
        case "--no-status-item":
            options.noStatusItem = true
        case "--usage-poll-seconds":
            options.usagePollSeconds = max(5.0, Double(nextValue(arg)) ?? 10.0)
        case "--frame-poll-ms":
            options.framePollMs = max(60.0, Double(nextValue(arg)) ?? 60.0)
        case "--idle-frame-poll-ms":
            options.idleFramePollMs = max(options.framePollMs, Double(nextValue(arg)) ?? 300.0)
        case "--pet-poll-ms":
            options.petPollMs = max(20.0, Double(nextValue(arg)) ?? 20.0)
        case "--coordinate-mode":
            let value = nextValue(arg)
            guard let mode = CoordinateMode(rawValue: value) else {
                fputs("Invalid coordinate mode: \(value)\n", stderr)
                exit(2)
            }
            options.coordinateMode = mode
        case "--pid-file":
            options.pidFile = expandPath(nextValue(arg))
        case "--diagnose":
            options.diagnose = true
        case "--version":
            options.version = true
        case "--help", "-h":
            options.help = true
        default:
            fputs("Unknown argument: \(arg)\n", stderr)
            exit(2)
        }
        index += 1
    }

    if options.settingsPath.path == current.appendingPathComponent("settings.json").path {
        options.settingsPath = options.projectRoot.appendingPathComponent("settings.json")
    }
    if options.logDirectory.path == current.appendingPathComponent("logs").path {
        options.logDirectory = options.projectRoot.appendingPathComponent("logs")
    }
    return options
}

private func printHelp() {
    print("""
    \(productName)

    Usage:
      CodexPetLimitRingsMac [options]

    Options:
      --project-root PATH          Project or install root.
      --codex-home PATH            Codex home directory. Default: ~/.codex
      --settings-path PATH         Settings JSON path.
      --log-directory PATH         Log directory.
      --no-live-usage              Disable live wham usage lookup.
      --no-status-item             Hide macOS menu bar item.
      --usage-poll-seconds N       Usage polling interval. Default: 10
      --pet-poll-ms N              Pet bounds polling interval. Default: 20
      --coordinate-mode MODE       auto, top-left, or cocoa. Default: auto
      --pid-file PATH              Write helper PID to this file while running.
      --diagnose                   Print local diagnostics and exit.
      --version                    Print version and exit.
      --help                       Show this help.
    """)
}

private func projectVersion(projectRoot: URL) -> String {
    let versionFile = projectRoot.appendingPathComponent("VERSION")
    return ((try? String(contentsOf: versionFile, encoding: .utf8)) ?? "0.1.0-mac.1")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

private func expandPath(_ value: String) -> URL {
    let expanded: String
    if value == "~" {
        expanded = NSHomeDirectory()
    } else if value.hasPrefix("~/") {
        expanded = NSHomeDirectory() + String(value.dropFirst())
    } else {
        expanded = value
    }
    return URL(fileURLWithPath: expanded).standardizedFileURL
}

private func number(_ value: Any?) -> Double? {
    if let value = value as? Double { return value }
    if let value = value as? Float { return Double(value) }
    if let value = value as? Int { return Double(value) }
    if let value = value as? NSNumber { return value.doubleValue }
    if let value = value as? String { return Double(value.trimmingCharacters(in: .whitespacesAndNewlines)) }
    return nil
}

private func string(_ value: Any?) -> String? {
    if let value = value as? String { return value }
    if let value = value as? NSNumber { return value.stringValue }
    return nil
}

private func bool(_ value: Any?) -> Bool? {
    if let value = value as? Bool { return value }
    if let value = value as? NSNumber { return value.boolValue }
    if let value = value as? String {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if ["1", "true", "yes", "on"].contains(text) { return true }
        if ["0", "false", "no", "off"].contains(text) { return false }
    }
    return nil
}

private func clamp(_ value: Double, _ minValue: Double, _ maxValue: Double) -> Double {
    max(minValue, min(maxValue, value))
}

private func formatPercent(_ value: Double?) -> String {
    guard let value else { return "--" }
    return "\(Int(round(value)))%"
}

private func clamp(rect: CGRect, to bounds: CGRect) -> CGRect {
    CGRect(
        x: max(bounds.minX, min(rect.minX, bounds.maxX - rect.width)),
        y: max(bounds.minY, min(rect.minY, bounds.maxY - rect.height)),
        width: rect.width,
        height: rect.height
    )
}

private let options = parseOptions(arguments: CommandLine.arguments)
if options.help {
    printHelp()
    exit(0)
}
if options.version {
    print(projectVersion(projectRoot: options.projectRoot))
    exit(0)
}
if options.diagnose {
    print(Diagnostics.run(options: options))
    exit(0)
}

private let app = NSApplication.shared
private let controller = AppController(options: options)
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
