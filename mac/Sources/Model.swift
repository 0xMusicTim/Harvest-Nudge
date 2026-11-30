import Foundation

// Same data.json as the Windows app (PascalCase keys), so the two stay interchangeable.

final class Entry: Codable {
    var id: String
    var date: String           // work day, yyyy-MM-dd
    var project: String
    var minutes: Int
    var start: String?         // HH:mm, nil for manual entries
    var end: String?
    var created: String?
    var note: String?
    var idle: Bool             // clocked in, nothing work-related: kept as an empty (hollow) stretch

    init(id: String = Store.newId(), date: String, project: String, minutes: Int, start: String? = nil, end: String? = nil,
         created: String? = nil, note: String? = nil, idle: Bool = false) {
        self.id = id; self.date = date; self.project = project; self.minutes = minutes
        self.start = start; self.end = end; self.created = created; self.note = note; self.idle = idle
    }

    enum CodingKeys: String, CodingKey { case id = "Id", date = "Date", project = "Project", minutes = "Minutes", start = "Start", end = "End", created = "Created", note = "Note", idle = "Idle" }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? nil ?? ""
        date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? nil ?? ""
        project = (try? c.decodeIfPresent(String.self, forKey: .project)) ?? nil ?? ""
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes)) ?? nil ?? 0
        start = (try? c.decodeIfPresent(String.self, forKey: .start)) ?? nil
        end = (try? c.decodeIfPresent(String.self, forKey: .end)) ?? nil
        created = (try? c.decodeIfPresent(String.self, forKey: .created)) ?? nil
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? nil
        idle = (try? c.decodeIfPresent(Bool.self, forKey: .idle)) ?? nil ?? false
    }
}

/// "I'm now on X" — declared with the switch shortcut.
final class SwitchEvent: Codable {
    var at: String
    var project: String
    var note: String?
    init(at: String, project: String, note: String?) { self.at = at; self.project = project; self.note = note }
    enum CodingKeys: String, CodingKey { case at = "At", project = "Project", note = "Note" }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        at = (try? c.decodeIfPresent(String.self, forKey: .at)) ?? nil ?? ""
        project = (try? c.decodeIfPresent(String.self, forKey: .project)) ?? nil ?? ""
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? nil
    }
}

final class ProjectInfo: Codable {
    var name: String
    var color: Int
    var lastUsed: String?
    var hidden: Bool
    var isBreak: Bool          // break / personal time: not counted as work, not in the report
    init(name: String, color: Int, lastUsed: String? = nil, hidden: Bool = false, isBreak: Bool = false) {
        self.name = name; self.color = color; self.lastUsed = lastUsed; self.hidden = hidden; self.isBreak = isBreak
    }
    enum CodingKeys: String, CodingKey { case name = "Name", color = "Color", lastUsed = "LastUsed", hidden = "Hidden", isBreak = "Break" }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? nil ?? ""
        color = (try? c.decodeIfPresent(Int.self, forKey: .color)) ?? nil ?? 0
        lastUsed = (try? c.decodeIfPresent(String.self, forKey: .lastUsed)) ?? nil
        hidden = (try? c.decodeIfPresent(Bool.self, forKey: .hidden)) ?? nil ?? false
        isBreak = (try? c.decodeIfPresent(Bool.self, forKey: .isBreak)) ?? nil ?? false
    }
}

final class AppSettings: Codable {
    var intervalMin = 60
    var snoozeMin = 10
    var idleMin = 5
    var sound = true
    var volume = 70
    var startWithWindows = true      // on the Mac: open at login (same key, so data moves between the two)
    var askClockIn = true
    var askWeekends = false
    var trackActivity = true
    var activityExclude = ""         // comma-separated app names whose titles are never stored
    var activityKeepDays = 14
    var fridayReport = true
    var showSeen = false
    var reportDecimal = false        // copy times as 4.25 instead of 4:15
    var theme = "dark"               // dark · light · yellow
    var diagUntil: String?
    var autoUpdate = true            // install new GitHub releases by itself
    var language: String?            // en · ru · sl · es · pt; empty = follow the system

    init() {}

    enum CodingKeys: String, CodingKey {
        case intervalMin = "IntervalMin", snoozeMin = "SnoozeMin", idleMin = "IdleMin", sound = "Sound", volume = "Volume"
        case startWithWindows = "StartWithWindows", askClockIn = "AskClockIn", askWeekends = "AskWeekends", trackActivity = "TrackActivity"
        case activityExclude = "ActivityExclude", activityKeepDays = "ActivityKeepDays", fridayReport = "FridayReport", showSeen = "ShowSeen"
        case reportDecimal = "ReportDecimal", theme = "Theme", diagUntil = "DiagUntil", autoUpdate = "AutoUpdate", language = "Language"
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func i(_ k: CodingKeys, _ def: Int) -> Int { return ((try? c.decodeIfPresent(Int.self, forKey: k)) ?? nil) ?? def }
        func b(_ k: CodingKeys, _ def: Bool) -> Bool { return ((try? c.decodeIfPresent(Bool.self, forKey: k)) ?? nil) ?? def }
        func s(_ k: CodingKeys) -> String? { return (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil }
        intervalMin = i(.intervalMin, 60); snoozeMin = i(.snoozeMin, 10); idleMin = i(.idleMin, 5)
        sound = b(.sound, true); volume = i(.volume, 70); startWithWindows = b(.startWithWindows, true)
        askClockIn = b(.askClockIn, true); askWeekends = b(.askWeekends, false); trackActivity = b(.trackActivity, true)
        activityExclude = s(.activityExclude) ?? ""; activityKeepDays = i(.activityKeepDays, 14); fridayReport = b(.fridayReport, true)
        showSeen = b(.showSeen, false); reportDecimal = b(.reportDecimal, false); theme = s(.theme) ?? "dark"
        diagUntil = s(.diagUntil); autoUpdate = b(.autoUpdate, true); language = s(.language)
    }
}

final class AppState: Codable {
    var clockedIn = false
    var clockInAt: String?
    var lastMarkAt: String?          // end of the last logged / skipped stretch
    var nextPromptAt: String?
    var nextNagAt: String?           // when to ask "clock in?" again while clocked out
    var lastSeenAt: String?          // last time the app was alive (for crash / shutdown recovery)
    var current: String?             // project you're on (from a switch or the last check-in)
    var currentSince: String?
    var switches: [SwitchEvent] = []         // switches since the last check-in
    var reportedWeeks: [String] = []         // week starts (yyyy-MM-dd) already reported
    var reportSnoozedUntil: String?
    var reportDone: [String] = []            // "yyyy-MM-dd|project" rows ticked as entered in Harvest
    var updateCheckedAt: String?             // last look at GitHub for a new version

    init() {}

    enum CodingKeys: String, CodingKey {
        case clockedIn = "ClockedIn", clockInAt = "ClockInAt", lastMarkAt = "LastMarkAt", nextPromptAt = "NextPromptAt"
        case nextNagAt = "NextNagAt", lastSeenAt = "LastSeenAt", current = "Current", currentSince = "CurrentSince"
        case switches = "Switches", reportedWeeks = "ReportedWeeks", reportSnoozedUntil = "ReportSnoozedUntil"
        case reportDone = "ReportDone", updateCheckedAt = "UpdateCheckedAt"
    }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        func s(_ k: CodingKeys) -> String? { return (try? c.decodeIfPresent(String.self, forKey: k)) ?? nil }
        clockedIn = ((try? c.decodeIfPresent(Bool.self, forKey: .clockedIn)) ?? nil) ?? false
        clockInAt = s(.clockInAt); lastMarkAt = s(.lastMarkAt); nextPromptAt = s(.nextPromptAt); nextNagAt = s(.nextNagAt)
        lastSeenAt = s(.lastSeenAt); current = s(.current); currentSince = s(.currentSince)
        switches = ((try? c.decodeIfPresent([SwitchEvent].self, forKey: .switches)) ?? nil) ?? []
        reportedWeeks = ((try? c.decodeIfPresent([String].self, forKey: .reportedWeeks)) ?? nil) ?? []
        reportSnoozedUntil = s(.reportSnoozedUntil)
        reportDone = ((try? c.decodeIfPresent([String].self, forKey: .reportDone)) ?? nil) ?? []
        updateCheckedAt = s(.updateCheckedAt)
    }
}

final class AppData: Codable {
    var version = 2
    var settings = AppSettings()
    var state = AppState()
    var projects: [ProjectInfo] = []
    var entries: [Entry] = []

    init() {}

    enum CodingKeys: String, CodingKey { case version = "Version", settings = "Settings", state = "State", projects = "Projects", entries = "Entries" }

    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        version = ((try? c.decodeIfPresent(Int.self, forKey: .version)) ?? nil) ?? 0
        settings = try c.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        state = try c.decodeIfPresent(AppState.self, forKey: .state) ?? AppState()
        projects = try c.decodeIfPresent([ProjectInfo].self, forKey: .projects) ?? []
        entries = try c.decodeIfPresent([Entry].self, forKey: .entries) ?? []
    }
}

struct Row {
    var name: String
    var minutes: Int
    var note: String?
    var isBreak: Bool?      // nil = leave the project's work/break setting as it is
    init(_ name: String, _ minutes: Int, note: String? = nil, isBreak: Bool? = nil) { self.name = name; self.minutes = minutes; self.note = note; self.isBreak = isBreak }
}

// MARK: - regex helpers (NSRegularExpression works the same on macOS and Linux)

final class Rx {
    let re: NSRegularExpression
    init(_ pattern: String, ignoreCase: Bool = false) {
        re = try! NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])
    }
    func test(_ s: String) -> Bool {
        return re.firstMatch(in: s, options: [], range: NSRange(s.startIndex..., in: s)) != nil
    }
    /// Capture groups of the first match (index 0 = whole match); nil when there's no match. Unmatched groups are "".
    func match(_ s: String) -> [String]? {
        guard let m = re.firstMatch(in: s, options: [], range: NSRange(s.startIndex..., in: s)) else { return nil }
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            if r.location == NSNotFound { out.append("") } else if let rr = Range(r, in: s) { out.append(String(s[rr])) } else { out.append("") }
        }
        return out
    }
    func replace(_ s: String, with t: String) -> String {
        return re.stringByReplacingMatches(in: s, options: [], range: NSRange(s.startIndex..., in: s), withTemplate: t)
    }
}

// MARK: - time helpers

enum T {
    /// Work days roll over at 4 AM, so a late night still counts toward the day it started.
    static let dayStartsAtHour = 4

    static var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone.current
        c.locale = Locale(identifier: "en_US_POSIX")
        return c
    }()

    private static func fmt(_ f: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_US_POSIX")
        d.calendar = Calendar(identifier: .gregorian)
        d.timeZone = TimeZone.current
        d.dateFormat = f
        return d
    }
    private static let isoF = fmt("yyyy-MM-dd'T'HH:mm:ss")
    private static let dayF = fmt("yyyy-MM-dd")
    private static let clockF = fmt("HH:mm")

    static func iso(_ d: Date) -> String { return isoF.string(from: d) }
    static func parse(_ s: String?) -> Date? {
        guard let s = s, !s.isEmpty else { return nil }
        return isoF.date(from: s)
    }
    static func dayKey(_ d: Date) -> String { return dayF.string(from: d) }
    static func parseDay(_ s: String?) -> Date? {
        guard let s = s, s.count == 10 else { return nil }
        return dayF.date(from: s).map { cal.startOfDay(for: $0) }
    }
    static func clock(_ d: Date) -> String { return clockF.string(from: d) }

    static func startOfDay(_ d: Date) -> Date { return cal.startOfDay(for: d) }
    static func addDays(_ d: Date, _ n: Int) -> Date { return cal.date(byAdding: .day, value: n, to: d) ?? d.addingTimeInterval(Double(n) * 86400) }
    static func addMinutes(_ d: Date, _ m: Double) -> Date { return d.addingTimeInterval(m * 60) }
    static func minutes(_ a: Date, _ b: Date) -> Double { return b.timeIntervalSince(a) / 60 }   // b - a
    static func hour(_ d: Date) -> Int { return cal.component(.hour, from: d) }
    static func minuteOfDay(_ d: Date) -> Int { let c = cal.dateComponents([.hour, .minute], from: d); return (c.hour ?? 0) * 60 + (c.minute ?? 0) }
    /// 0 = Monday … 6 = Sunday
    static func weekdayIndex(_ d: Date) -> Int { return (cal.component(.weekday, from: d) + 5) % 7 }
    static func at(_ day: Date, _ minuteOfDay: Int) -> Date { return addMinutes(startOfDay(day), Double(minuteOfDay)) }

    static func workDay(_ t: Date) -> Date { return startOfDay(hour(t) < dayStartsAtHour ? addDays(t, -1) : t) }
    static func weekStart(_ d: Date) -> Date { return addDays(startOfDay(d), -weekdayIndex(d)) }
    static func daysBetween(_ a: Date, _ b: Date) -> Int {   // whole days from a to b (both at midnight)
        return cal.dateComponents([.day], from: startOfDay(a), to: startOfDay(b)).day ?? 0
    }

    /// 5:30
    static func hm(_ min: Int) -> String {
        let m = max(0, min)
        return "\(m / 60):" + String(format: "%02d", m % 60)
    }

    /// 5hr, 30min  /  35min  /  2hr
    static func long(_ min: Int) -> String { return L.long(min) }

    static func round5(_ min: Double) -> Int {
        if min <= 0 { return 0 }
        return Int((min / 5.0).rounded(.toNearestOrAwayFromZero)) * 5
    }

    static func ago(_ when: Date?, _ now: Date) -> String { return L.ago(when, now) }

    private static let rxColon = Rx("^(\\d{1,2}):(\\d{1,2})$")
    private static let rxHM = Rx("^(\\d+)\\s*h\\s*(\\d+)\\s*(m|min|mins|minutes?)?$")
    private static let rxH = Rx("^(\\d+(?:\\.\\d+)?)\\s*(h|hr|hrs|hour|hours)$")
    private static let rxM = Rx("^(\\d+)\\s*(m|min|mins|minutes?)$")
    private static let rxInt = Rx("^\\d+$")
    private static let rxDec = Rx("^\\d*\\.\\d+$")

    /// Accepts: 45 · 45m · 45 min · 1:15 · 1h · 1h15 · 1h 15m · 1.5 · 1.5h · 1,5
    /// A bare whole number means minutes; a decimal means hours.
    static func parseDuration(_ raw: String?) -> Int? {
        guard let raw = raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: ",", with: ".")
        if s.isEmpty { return 0 }
        func clamp(_ v: Int) -> Int { return max(0, min(24 * 60, v)) }
        if let m = rxColon.match(s) { return clamp((Int(m[1]) ?? 0) * 60 + (Int(m[2]) ?? 0)) }
        if let m = rxHM.match(s) { return clamp((Int(m[1]) ?? 0) * 60 + (Int(m[2]) ?? 0)) }
        if let m = rxH.match(s), let d = Double(m[1]) { return clamp(Int((d * 60).rounded())) }
        if let m = rxM.match(s) { return clamp(Int(m[1]) ?? 0) }
        if rxInt.test(s) { return clamp(Int(s) ?? Int.max) }
        if rxDec.test(s), let d = Double(s.hasPrefix(".") ? "0" + s : s) { return clamp(Int((d * 60).rounded())) }
        return nil
    }

    private static let rxClock1 = Rx("^(\\d{1,2}):(\\d{2})$")
    private static let rxClock2 = Rx("^(\\d{1,2})(\\d{2})$")
    private static let rxClock3 = Rx("^(\\d{1,2})$")

    /// Accepts 9:30 · 09:30 · 930 · 0930 · 9.30 · 9
    static func parseClock(_ raw: String?, _ day: Date) -> Date? {
        guard let raw = raw else { return nil }
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ".", with: ":").replacingOccurrences(of: ",", with: ":")
        var h = 0, mi = 0
        if let m = rxClock1.match(s) { h = Int(m[1]) ?? 99; mi = Int(m[2]) ?? 99 }
        else if let m = rxClock2.match(s) { h = Int(m[1]) ?? 99; mi = Int(m[2]) ?? 99 }
        else if let m = rxClock3.match(s) { h = Int(m[1]) ?? 99; mi = 0 }
        else { return nil }
        if h > 23 || mi > 59 { return nil }
        return at(day, h * 60 + mi)
    }
}

// MARK: - store

/// Loads/saves data.json and holds all the bookkeeping.
final class Store {
    let dir: URL
    let file: URL
    var data = AppData()
    var loadWarning: String?
    var renamed: ((String, String) -> Void)?   // old, new — lets the activity learner follow renames

    static func newId() -> String { return UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased() }

    init(dir: URL) {
        self.dir = dir
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        file = dir.appendingPathComponent("data.json")
    }

    var reportsDir: URL {
        let d = dir.appendingPathComponent("Reports")
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }
    var fileExists: Bool { return FileManager.default.fileExists(atPath: file.path) }

    private static func decode(_ url: URL) throws -> AppData {
        let raw = try Data(contentsOf: url)
        return try JSONDecoder().decode(AppData.self, from: raw)
    }

    func load(now: Date = Date()) {
        var loaded: AppData?
        if fileExists {
            do { loaded = try Store.decode(file) }
            catch {
                let stamp = T.iso(now).replacingOccurrences(of: ":", with: "").replacingOccurrences(of: "T", with: "-").replacingOccurrences(of: "-", with: "")
                try? FileManager.default.copyItem(at: file, to: dir.appendingPathComponent("data.unreadable-" + stamp + ".json"))
                let bak = dir.appendingPathComponent("data.json.bak")
                loaded = try? Store.decode(bak)
                loadWarning = L.f("data.json couldn't be read ({0}).", error.localizedDescription) + " " +
                    (loaded != nil ? L.tr("Restored the previous copy.") : L.tr("Started fresh; the unreadable file was kept."))
            }
        }
        data = loaded ?? AppData()
        normalize(now: now)
    }

    private func normalize(now: Date) {
        let s = data.settings
        s.intervalMin = max(5, min(480, s.intervalMin))
        s.snoozeMin = max(1, min(120, s.snoozeMin))
        s.idleMin = max(1, min(120, s.idleMin))
        s.volume = max(0, min(100, s.volume))
        s.activityKeepDays = max(1, min(365, s.activityKeepDays))
        s.theme = s.theme.trimmingCharacters(in: .whitespaces).lowercased()
        if s.theme != "light" && s.theme != "yellow" { s.theme = "dark" }
        let st = data.state
        st.switches.removeAll { T.parse($0.at) == nil || $0.project.trimmingCharacters(in: .whitespaces).isEmpty }
        let keep = T.dayKey(T.addDays(T.startOfDay(now), -70))
        st.reportDone.removeAll { $0 < keep }
        data.projects.removeAll { $0.name.trimmingCharacters(in: .whitespaces).isEmpty }
        if data.version < 2 {
            // v2 adds breaks: projects already named like breaks ("Lunch break", "Smoke break"…) become breaks.
            for p in data.projects where Store.looksLikeBreak(p.name) { p.isBreak = true }
            data.version = 2
        }
        data.entries.removeAll { $0.project.trimmingCharacters(in: .whitespaces).isEmpty || $0.minutes <= 0 || T.parseDay($0.date) == nil }
        for e in data.entries {
            if e.id.isEmpty { e.id = Store.newId() }
            if !e.idle && findProject(e.project) == nil {
                data.projects.append(ProjectInfo(name: Store.clean(e.project), color: nextColor(), lastUsed: e.created ?? (e.date + "T12:00:00"),
                                                 isBreak: Store.looksLikeBreak(e.project)))
            }
        }
    }

    func save(now: Date = Date()) throws {
        dailyBackup(now: now)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        let json = try enc.encode(data)
        let fm = FileManager.default
        let bak = dir.appendingPathComponent("data.json.bak")
        if fm.fileExists(atPath: file.path) {
            try? fm.removeItem(at: bak)
            try? fm.copyItem(at: file, to: bak)
        }
        try json.write(to: file, options: .atomic)
    }

    private func dailyBackup(now: Date) {
        let fm = FileManager.default
        guard fm.fileExists(atPath: file.path) else { return }
        let bdir = dir.appendingPathComponent("Backups")
        let target = bdir.appendingPathComponent("data-" + T.dayKey(now) + ".json")
        if fm.fileExists(atPath: target.path) { return }
        try? fm.createDirectory(at: bdir, withIntermediateDirectories: true)
        try? fm.copyItem(at: file, to: target)
        let old = ((try? fm.contentsOfDirectory(atPath: bdir.path)) ?? [])
            .filter { $0.hasPrefix("data-") && $0.hasSuffix(".json") }.sorted(by: >).dropFirst(30)
        for f in old { try? fm.removeItem(at: bdir.appendingPathComponent(f)) }
    }

    // MARK: projects

    private static let rxSpaces = Rx("\\s+")
    static func clean(_ s: String?) -> String {
        guard let s = s else { return "" }
        return rxSpaces.replace(s.trimmingCharacters(in: .whitespacesAndNewlines), with: " ")
    }

    func findProject(_ name: String?) -> ProjectInfo? {
        let k = Store.clean(name).lowercased()
        if k.isEmpty { return nil }
        return data.projects.first { $0.name.lowercased() == k }
    }

    /// Existing project's spelling if it matches (ignoring case), otherwise the cleaned new name.
    func canonical(_ typed: String?) -> String {
        if let p = findProject(typed) { return p.name }
        return Store.clean(typed)
    }

    private func nextColor() -> Int {
        let n = 10
        var counts = [Int](repeating: 0, count: n)
        for p in data.projects where !p.hidden { counts[((p.color % n) + n) % n] += 1 }
        var best = 0
        for i in 1..<n where counts[i] < counts[best] { best = i }
        return best
    }

    @discardableResult
    func touch(_ name: String, _ when: Date) -> ProjectInfo {
        let p: ProjectInfo
        if let f = findProject(name) { p = f }
        else {
            p = ProjectInfo(name: Store.clean(name), color: nextColor(), isBreak: Store.looksLikeBreak(name))
            data.projects.append(p)
        }
        p.hidden = false
        if let lu = T.parse(p.lastUsed) { if when > lu { p.lastUsed = T.iso(when) } } else { p.lastUsed = T.iso(when) }
        return p
    }

    func colorOf(_ name: String?) -> Int { return findProject(name)?.color ?? 0 }

    func lastProject() -> String? {
        let e = data.entries.filter { !$0.idle && !isBreak($0.project) }
            .max { a, b in
                let ka = (a.created ?? "", a.date, a.end ?? ""), kb = (b.created ?? "", b.date, b.end ?? "")
                return ka < kb
            }
        return e.map { canonical($0.project) }
    }

    func suggest(_ query: String?, exclude: Set<String>?, max: Int) -> [ProjectInfo] {
        let q = Store.clean(query).lowercased()
        var scored: [(Int, ProjectInfo)] = []
        for p in data.projects {
            let n = p.name.lowercased()
            if let ex = exclude, ex.contains(n) { continue }
            let score: Int
            if q.isEmpty { if p.hidden { continue }; score = 1 }
            else if n == q { score = 100 }
            else if p.hidden { continue }
            else if n.hasPrefix(q) { score = 80 }
            else if Store.words(n).contains(where: { $0.hasPrefix(q) }) { score = 60 }
            else if n.contains(q) { score = 40 }
            else if Store.tokenPrefixes(n, q) { score = 30 }
            else if q.count >= 2 && Store.subsequence(n.replacingOccurrences(of: " ", with: ""), q.replacingOccurrences(of: " ", with: "")) { score = 10 }
            else { continue }
            scored.append((score, p))
        }
        scored.sort { a, b in
            if a.0 != b.0 { return a.0 > b.0 }
            let la = a.1.lastUsed ?? "", lb = b.1.lastUsed ?? ""
            if la != lb { return la > lb }
            return a.1.name.lowercased() < b.1.name.lowercased()
        }
        return scored.prefix(max).map { $0.1 }
    }

    static func words(_ n: String) -> [String] {
        let seps = CharacterSet(charactersIn: " -_./()[]")
        return n.components(separatedBy: seps).filter { !$0.isEmpty }
    }

    private static func tokenPrefixes(_ name: String, _ q: String) -> Bool {
        let ws = words(name)
        let toks = q.split(separator: " ").map(String.init)
        if toks.count < 2 { return false }
        var wi = 0
        for t in toks {
            while wi < ws.count && !ws[wi].hasPrefix(t) { wi += 1 }
            if wi >= ws.count { return false }
            wi += 1
        }
        return true
    }

    private static func subsequence(_ hay: String, _ needle: String) -> Bool {
        let n = Array(needle)
        var i = 0
        for c in hay where i < n.count && c == n[i] { i += 1 }
        return i == n.count
    }

    /// Renames a project everywhere; merges into an existing project if the new name is taken.
    func rename(_ oldName: String, _ newName: String) {
        guard let src = findProject(oldName) else { return }
        let clean = Store.clean(newName)
        if clean.isEmpty { return }
        let target = findProject(clean)
        let finalName = (target != nil && target! !== src) ? target!.name : clean
        let srcLower = src.name.lowercased()
        for e in data.entries where !e.idle && Store.clean(e.project).lowercased() == srcLower { e.project = finalName }
        let st = data.state
        if Store.clean(st.current).lowercased() == srcLower && !srcLower.isEmpty { st.current = finalName }
        for w in st.switches where Store.clean(w.project).lowercased() == srcLower { w.project = finalName }
        renamed?(src.name, finalName)
        if let t = target, t !== src {
            if (src.lastUsed ?? "") > (t.lastUsed ?? "") { t.lastUsed = src.lastUsed }
            t.hidden = false
            data.projects.removeAll { $0 === src }
        } else { src.name = finalName }
    }

    // MARK: entries

    @discardableResult
    func addRows(_ day: Date, _ rows: [Row], end: Date?, now: Date) -> [Entry] {
        var added: [Entry] = []
        let total = rows.reduce(0) { $0 + $1.minutes }
        var cursor: Date? = end.map { T.addMinutes($0, -Double(total)) }
        for r in rows {
            if r.minutes <= 0 || Store.clean(r.name).isEmpty { continue }
            let name = canonical(r.name)
            let proj = touch(name, now)
            if let b = r.isBreak { proj.isBreak = b }
            let note = (r.note ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Store.clean(r.note)
            let e = Entry(date: T.dayKey(day), project: name, minutes: r.minutes, created: T.iso(now), note: note)
            if let c = cursor {
                e.start = T.clock(c)
                let n = T.addMinutes(c, Double(r.minutes))
                cursor = n
                e.end = T.clock(n)
            }
            data.entries.append(e)
            added.append(e)
        }
        return added
    }

    func entriesOn(_ day: Date) -> [Entry] {
        let k = T.dayKey(day)
        return data.entries.filter { $0.date == k }.sorted { a, b in
            let na = a.start == nil ? 1 : 0, nb = b.start == nil ? 1 : 0
            if na != nb { return na < nb }
            if (a.start ?? "") != (b.start ?? "") { return (a.start ?? "") < (b.start ?? "") }
            return (a.created ?? "") < (b.created ?? "")
        }
    }

    private static let breakWords = Rx("(^|[^\\p{L}])(break|breaks|lunch|перерыв|обед|перекур|odmor|malica|kosilo|descanso|almuerzo|pausa|almoço)([^\\p{L}]|$)", ignoreCase: true)
    static func looksLikeBreak(_ name: String?) -> Bool {
        guard let n = name, !n.isEmpty else { return false }
        return breakWords.test(n)
    }

    func isBreak(_ project: String?) -> Bool { return findProject(project)?.isBreak ?? false }

    func work<S: Sequence>(_ es: S) -> [Entry] where S.Element == Entry { return es.filter { !$0.idle && !isBreak($0.project) } }
    func breaks<S: Sequence>(_ es: S) -> [Entry] where S.Element == Entry { return es.filter { !$0.idle && isBreak($0.project) } }
    func idleOf<S: Sequence>(_ es: S) -> [Entry] where S.Element == Entry { return es.filter { $0.idle } }

    /// The stored project name of idle stretches (shown translated).
    static let idleName = "Idle"

    /// "Nothing work-related": the stretch is recorded as idle — not work, not a break, not in the report.
    @discardableResult
    func addIdle(_ day: Date, start: Date, end: Date, now: Date) -> Entry? {
        let m = T.round5(T.minutes(start, end))
        if m <= 0 { return nil }
        let e = Entry(date: T.dayKey(day), project: Store.idleName, minutes: m, start: T.clock(T.addMinutes(end, -Double(m))),
                      end: T.clock(end), created: T.iso(now), idle: true)
        data.entries.append(e)
        return e
    }

    func entriesInWeek(_ weekStart: Date) -> [Entry] {
        let keys = Set((0..<7).map { T.dayKey(T.addDays(weekStart, $0)) })
        return data.entries.filter { keys.contains($0.date) }
    }

    /// Sums minutes per project (case-insensitive), biggest first.
    func totals<S: Sequence>(_ entries: S) -> [(name: String, minutes: Int)] where S.Element == Entry {
        var map: [String: Int] = [:]
        var names: [String: String] = [:]
        var order: [String] = []
        for e in entries {
            let name = canonical(e.project)
            let k = name.lowercased()
            if map[k] == nil { map[k] = 0; names[k] = name; order.append(k) }
            map[k]! += e.minutes
        }
        return order.map { (name: names[$0]!, minutes: map[$0]!) }.sorted { a, b in
            if a.minutes != b.minutes { return a.minutes > b.minutes }
            return a.name.lowercased() < b.name.lowercased()
        }
    }

    /// All distinct notes for one project on one day, in the order they were logged.
    func notesFor(_ dayEntries: [Entry], _ project: String) -> String {
        var seen = Set<String>()
        var parts: [String] = []
        for e in dayEntries {
            guard let note = e.note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
            if canonical(e.project).lowercased() != project.lowercased() { continue }
            var n = Store.clean(note)
            while let last = n.last, ".;,".contains(last) { n.removeLast() }
            if !n.isEmpty && seen.insert(n.lowercased()).inserted { parts.append(n) }
        }
        return parts.joined(separator: "; ")
    }

    static func weekKey(_ weekStart: Date) -> String { return T.dayKey(weekStart) }

    private static func doneKey(_ day: Date, _ project: String) -> String { return T.dayKey(day) + "|" + clean(project).lowercased() }
    func isDone(_ day: Date, _ project: String) -> Bool { return data.state.reportDone.contains(Store.doneKey(day, project)) }
    func setDone(_ day: Date, _ project: String, _ done: Bool) {
        let k = Store.doneKey(day, project)
        data.state.reportDone.removeAll { $0 == k }
        if done { data.state.reportDone.append(k) }
    }

    /// "4:15" or "4.25" (decimal hours, as Harvest also accepts).
    static func dur(_ minutes: Int, _ dec: Bool) -> String {
        if !dec { return T.hm(minutes) }
        var s = String(format: "%.2f", Double(minutes) / 60.0)
        while s.hasSuffix("0") { s.removeLast() }
        if s.hasSuffix(".") { s.removeLast() }
        return s
    }
    func isReported(_ weekStart: Date) -> Bool { return data.state.reportedWeeks.contains(Store.weekKey(weekStart)) }
    func markReported(_ weekStart: Date) {
        let k = Store.weekKey(weekStart)
        if !data.state.reportedWeeks.contains(k) { data.state.reportedWeeks.append(k) }
        while data.state.reportedWeeks.count > 30 { data.state.reportedWeeks.removeFirst() }
    }

    func weekReport(_ weekStart: Date) -> String {
        var lines: [String] = []
        lines.append(L.f("Week of {0}", L.weekRange(weekStart)))
        lines.append("")
        var weekTotal = 0, days = 0
        for i in 0..<7 {
            let d = T.addDays(weekStart, i)
            let dayEntries = work(entriesOn(d))   // breaks never go into the report
            let tot = totals(dayEntries)
            if tot.isEmpty { continue }
            days += 1
            lines.append(L.longDate(d) + ":")
            var dayTotal = 0
            for kv in tot {
                lines.append("• " + kv.name + ": " + T.hm(kv.minutes) + " (" + L.f("{0} total", L.long(kv.minutes)) + ")")
                let notes = notesFor(dayEntries, kv.name)
                if !notes.isEmpty { lines.append("   ↳ " + notes) }
                dayTotal += kv.minutes
            }
            lines.append(L.f("Total hours: {0}", T.hm(dayTotal)))
            lines.append("")
            weekTotal += dayTotal
        }
        if days == 0 {
            lines.append(L.tr("Nothing logged this week."))
            return lines.joined(separator: "\n") + "\n"
        }
        lines.append(L.tr("Week total").uppercased(with: L.locale))
        for kv in totals(work(entriesInWeek(weekStart))) {
            let pct = Int((100.0 * Double(kv.minutes) / Double(weekTotal)).rounded())
            lines.append("• " + kv.name + ": " + T.hm(kv.minutes) + " (" + L.f("{0} total", L.long(kv.minutes)) + ") · \(pct)%")
        }
        lines.append(L.f("Total hours: {0}", T.hm(weekTotal)) + " " + L.p(days, "across {0} day", "across {0} days"))
        return lines.joined(separator: "\n") + "\n"
    }
}
