import Foundation

/// One stretch of time with the same window in front.
final class Span {
    var start: Date, end: Date
    var app: String, title: String
    init(start: Date, end: Date, app: String, title: String) { self.start = start; self.end = end; self.app = app; self.title = title }
    var seconds: Double { return max(0, end.timeIntervalSince(start)) }
    func clip(_ a: Date, _ b: Date) -> Span? {
        let s = start < a ? a : start
        let e = end > b ? b : end
        return e > s ? Span(start: s, end: e, app: app, title: title) : nil
    }
}

/// What's in front right now: the app's process name, its display name and the window title ("" when unknown).
struct Foreground {
    var proc: String
    var label: String
    var title: String
}

/// Samples the frontmost app every few seconds and keeps the result in the data folder
/// (Activity/yyyy-MM-dd.tsv, same format as Windows). Nothing leaves the Mac. Tests inject spans.
final class ActivityTracker {
    static let sampleSeconds = 5.0
    private let dir: URL
    var spans: [Span] = []
    private var current: Span?
    private var lastSample = Date.distantPast
    var enabled = true
    private var exclude: [String] = []
    /// Supplied by the Mac layer (NSWorkspace + Accessibility); nil = nothing to sample.
    var foreground: () -> Foreground? = { nil }

    init(dataDir: URL) { dir = dataDir.appendingPathComponent("Activity") }

    func setExclude(_ csv: String?) {
        exclude = (csv ?? "").components(separatedBy: CharacterSet(charactersIn: ",;"))
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: ".exe", with: "").replacingOccurrences(of: ".app", with: "") }
            .filter { !$0.isEmpty }
    }

    private func excluded(_ proc: String, _ label: String) -> Bool {
        let p = proc.lowercased(), l = label.lowercased()
        return exclude.contains { p.contains($0) || l.contains($0) }
    }

    /// Called every sampleSeconds. idle = no keyboard/mouse for a while.
    func sample(_ now: Date, idle: Bool) {
        if current != nil && now.timeIntervalSince(lastSample) > ActivityTracker.sampleSeconds * 4 {
            close(lastSample.addingTimeInterval(ActivityTracker.sampleSeconds))   // missed samples (sleep, freeze)
        }
        if !enabled || idle { close(now); lastSample = now; return }
        guard let fg = foreground() else { close(now); lastSample = now; return }
        var title = excluded(fg.proc, fg.label) ? "(private)" : fg.title
        title = ActivityTracker.cleanTitle(title, fg.label)
        let label = ActivityTracker.shortApp(fg.label)
        if let c = current, c.app == label && c.title == title {
            c.end = now
        } else {
            if let c = current { c.end = now; commit(c) }
            current = Span(start: now, end: now, app: label, title: title)
        }
        lastSample = now
    }

    func close(_ at: Date) {
        guard let c = current else { return }
        if at > c.end { c.end = at }
        commit(c)
        current = nil
    }

    func commit(_ s: Span) {
        if s.seconds < 1 { return }
        spans.append(s)
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = fileFor(s.start)
        let line = ActivityTracker.line(s) + "\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(line.data(using: .utf8)!)
            h.closeFile()
        } else {
            try? line.data(using: .utf8)!.write(to: url)
        }
        let cutoff = Date().addingTimeInterval(-3 * 86400)
        if let f = spans.first, f.end < cutoff { spans.removeAll { $0.end < cutoff } }
    }

    private func fileFor(_ d: Date) -> URL { return dir.appendingPathComponent(T.dayKey(d) + ".tsv") }

    private static func line(_ s: Span) -> String { return T.iso(s.start) + "\t" + T.iso(s.end) + "\t" + san(s.app) + "\t" + san(s.title) }
    private static func san(_ x: String) -> String {
        return x.replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
    }

    /// Loads the last few days from disk (spans survive restarts) and prunes old files.
    func load(_ now: Date, keepDays: Int) {
        spans.removeAll()
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(atPath: dir.path) else { return }
        let today = T.startOfDay(now)
        for f in files where f.hasSuffix(".tsv") {
            guard let d = T.parseDay(String(f.dropLast(4))) else { continue }
            if d < T.addDays(today, -keepDays) { try? fm.removeItem(at: dir.appendingPathComponent(f)); continue }
            if d < T.addDays(today, -3) { continue }
            guard let text = try? String(contentsOf: dir.appendingPathComponent(f), encoding: .utf8) else { continue }
            for line in text.components(separatedBy: "\n") {
                let p = line.components(separatedBy: "\t")
                if p.count < 4 { continue }
                guard let a = T.parse(p[0]), let b = T.parse(p[1]) else { continue }
                spans.append(Span(start: a, end: b, app: p[2], title: p[3]))
            }
        }
        spans.sort { $0.start < $1.start }
    }

    /// Every span on disk overlapping [a, b] (Stats reads older days too).
    func readRange(_ a: Date, _ b: Date) -> [Span] {
        var out: [Span] = []
        var d = T.startOfDay(a)
        let last = T.startOfDay(b)
        while d <= last {
            if let text = try? String(contentsOf: fileFor(d), encoding: .utf8) {
                for line in text.components(separatedBy: "\n") {
                    let p = line.components(separatedBy: "\t")
                    if p.count < 4 { continue }
                    guard let s = T.parse(p[0]), let e = T.parse(p[1]) else { continue }
                    if let c = Span(start: s, end: e, app: p[2], title: p[3]).clip(a, b) { out.append(c) }
                }
            }
            d = T.addDays(d, 1)
        }
        return out.sorted { $0.start < $1.start }
    }

    func clearAll() {
        spans.removeAll(); current = nil
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(atPath: dir.path) {
            for f in files where f.hasSuffix(".tsv") { try? fm.removeItem(at: dir.appendingPathComponent(f)) }
        }
    }

    /// Spans overlapping [a, b], clipped to it (includes the window in front right now).
    func inRange(_ a: Date, _ b: Date) -> [Span] {
        var all = spans
        if let c = current { all.append(Span(start: c.start, end: c.end, app: c.app, title: c.title)) }
        return all.compactMap { $0.clip(a, b) }.sorted { $0.start < $1.start }
    }

    private static let rxVersion = Rx("\\s+(\\(?20\\d\\d\\)?|v?\\d+(\\.\\d+)+)$")
    private static let rxSuffix = Rx("\\s+(Desktop|for Windows|for Mac|for macOS|\\(x64\\)|\\(64-bit\\))$", ignoreCase: true)

    /// "Adobe Premiere Pro 2025" → "Premiere Pro", "Google Chrome" → "Chrome".
    static func shortApp(_ label: String) -> String {
        var l = label.trimmingCharacters(in: .whitespaces)
        for pre in ["Adobe ", "Google ", "Microsoft ", "Mozilla ", "PreSonus ", "Blackmagic "] {
            if l.lowercased().hasPrefix(pre.lowercased()) && l.count > pre.count + 2 { l = String(l.dropFirst(pre.count)) }
        }
        l = rxVersion.replace(l, with: "")
        l = rxSuffix.replace(l, with: "")
        return l.isEmpty ? label : l
    }

    /// Drops the app name from the title ("Inbox - Google Chrome" → "Inbox").
    static func cleanTitle(_ title: String, _ app: String) -> String {
        var t = title.trimmingCharacters(in: .whitespaces)
        while t.hasSuffix("*") { t.removeLast() }
        t = t.trimmingCharacters(in: .whitespaces)
        if app.isEmpty || t.isEmpty { return t }
        let al = app.lowercased()
        for sep in [" - ", " — ", " – ", " | "] {
            if t.lowercased().hasSuffix(sep + al) { t = String(t.dropLast(sep.count + app.count)).trimmingCharacters(in: .whitespaces) }
            if t.lowercased().hasPrefix(al + sep) { t = String(t.dropFirst(app.count + sep.count)).trimmingCharacters(in: .whitespaces) }
        }
        return t.isEmpty ? app : t
    }
}

/// Learns which window-title words belong to which project, from the check-ins you confirm.
/// Starts out by matching project names in titles; learned evidence takes over as it builds up.
/// learned.json has the same shape as on Windows.
final class Learner {
    var tokens: [String: [String: Double]] = [:]
    var projects: [String: Double] = [:]
    private let url: URL

    init(dataDir: URL) { url = dataDir.appendingPathComponent("learned.json") }

    private struct Saved: Codable {
        var Tokens: [String: [String: Double]]?
        var Projects: [String: Double]?
    }

    func load() {
        guard let raw = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(Saved.self, from: raw) else { return }
        if let t = s.Tokens { tokens = t }
        if let p = s.Projects { projects = p }
    }

    func save() {
        guard let json = try? JSONEncoder().encode(Saved(Tokens: tokens, Projects: projects)) else { return }
        try? json.write(to: url, options: .atomic)
    }

    func clear() { tokens.removeAll(); projects.removeAll(); try? FileManager.default.removeItem(at: url) }

    private static let stop: Set<String> = [
        "the","and","for","with","from","new","tab","tabs","untitled","document","window","windows","file","files","edit","view",
        "google","chrome","microsoft","edge","mozilla","firefox","opera","brave","yandex","browser","adobe","premiere","pro",
        "after","effects","photoshop","illustrator","audition","media","encoder","davinci","resolve","studio","one","presonus",
        "visual","code","explorer","slack","discord","telegram","whatsapp","gather","notion","figma","zoom","meet","teams",
        "outlook","mail","gmail","inbox","youtube","http","https","www","com","net","org","io","ai","html","png","jpg","jpeg",
        "mp4","mov","wav","mp3","aif","aiff","flac","psd","aep","prproj","song","pdf","docx","xlsx","pptx","txt","json","exe",
        "desktop","downloads","documents","program","users","user","home","page","dashboard","settings","app","copy","final",
        "draft","export","exports","render","renders","project","projects","folder","sequence","comp","timeline","library",
        "drive","search","results","sign","login","chat","channel","thread","direct","messages","message","notifications",
        "loading","welcome","start","preview","player","video","audio","image","images","clip","clips","assets","asset",
        "finder","safari","arc","terminal","xcode","preferences","system"
    ]

    private static let split = try! NSRegularExpression(pattern: "[^\\p{L}\\p{N}]+", options: [])
    private static let junk = Rx("^(\\d+|v\\d+|\\d+(p|k|fps|px|x|hz|khz|bit|mb|gb))$")

    static func tok(_ text: String?) -> [String] {
        var res: [String] = []
        guard let text = text, !text.isEmpty else { return res }
        let lower = text.lowercased()
        let marked = split.stringByReplacingMatches(in: lower, options: [], range: NSRange(lower.startIndex..., in: lower), withTemplate: "\u{1}")
        for raw in marked.components(separatedBy: "\u{1}") {
            if raw.count < 2 || junk.test(raw) || stop.contains(raw) { continue }
            if !res.contains(raw) { res.append(raw) }
        }
        return res
    }

    struct Guess { var project: String; var score: Double; var margin: Double }

    /// Best project for a window title, or nil when unsure.
    func classify(_ title: String, _ projectList: [ProjectInfo]) -> Guess? {
        let toks = Learner.tok(title)
        if toks.isEmpty || projectList.isEmpty { return nil }
        var nameIdx: [String: [String]] = [:]
        for p in projectList {
            for t in Learner.tok(p.name) {
                var l = nameIdx[t] ?? []
                if !l.contains(p.name) { l.append(p.name) }
                nameIdx[t] = l
            }
        }
        let all = projects.values.reduce(0, +)
        func prior(_ name: String) -> Double {
            guard all > 0, let v = projects[name] else { return 0 }
            return v / all
        }
        // scores keyed case-insensitively, kept in first-seen order (ties go to the earlier one, as on Windows)
        var score: [String: Double] = [:]
        var order: [String] = []
        var display: [String: String] = [:]
        func add(_ k: String, _ v: Double) {
            let lk = k.lowercased()
            if score[lk] == nil { score[lk] = 0; order.append(lk); display[lk] = k }
            score[lk]! += v
        }
        for t in toks {
            var tt = 0.0
            let d = tokens[t]
            if let d = d {
                tt = d.values.reduce(0, +)
                let conf = min(1.0, tt / 900.0)
                for (k, v) in d.sorted(by: { $0.key < $1.key }) {
                    let pr = prior(k)
                    // normalised lift: 1 = this word only ever shows up with this project, 0 = no information
                    let lift = (v / tt - pr) / max(0.05, 1 - pr)
                    if lift > 0 { add(k, lift * conf) }
                }
            }
            if let owners = nameIdx[t] {
                for o in owners {
                    // A word from the project's own name counts fully, unless what you've confirmed
                    // shows that word mostly belongs to other projects (e.g. "mom" in every folder path).
                    var w = 1.0
                    if let d = d, tt > 0 {
                        var own = 0.0
                        for (k, v) in d where k.lowercased() == o.lowercased() { own += v }
                        let ratio = min(1.0, (own / tt) / max(prior(o), 0.05))
                        let conf = min(1.0, tt / 1800.0)
                        w = 1 - conf + conf * ratio
                    }
                    add(o, w / Double(owners.count))
                }
            }
        }
        if score.isEmpty { return nil }
        let known = Set(projectList.map { $0.name.lowercased() })
        let ranked = order.filter { known.contains($0) }.enumerated()
            .sorted { a, b in score[a.element]! != score[b.element]! ? score[a.element]! > score[b.element]! : a.offset < b.offset }
            .map { $0.element }
        guard let top = ranked.first else { return nil }
        let best = score[top]!, second = ranked.count > 1 ? score[ranked[1]]! : 0
        if best < 0.45 || best - second < 0.2 { return nil }
        let name = projectList.first { $0.name.lowercased() == top }!.name
        return Guess(project: name, score: best, margin: best - second)
    }

    private static func add(_ d: inout [String: Double], _ k: String, _ v: Double) { d[k, default: 0] += v }

    /// Learn from a confirmed check-in. Spans whose suggested project was kept are credited to it;
    /// the rest are shared across the logged rows by their minutes.
    func learn(_ assigned: [Assignment], _ rows: [Row]) {
        let logged = rows.filter { $0.minutes > 0 }
        let total = Double(logged.reduce(0) { $0 + $1.minutes })
        if total <= 0 { return }
        for a in assigned {
            let toks = Learner.tok(a.span.title)
            let sec = a.span.seconds
            if toks.isEmpty || sec <= 0 { continue }
            let kept = a.project == nil ? nil : logged.first { $0.name.lowercased() == a.project!.lowercased() }
            // How much to trust the suggested project for this window, if you kept it.
            let trust = kept == nil ? 0 : (a.source == "match" || a.source == "switch") ? 1.0 : a.source == "context" ? 0.5 : 0
            if trust > 0, let k = kept { credit(toks, k.name, sec * trust) }
            if trust < 1 { for r in logged { credit(toks, r.name, sec * (1 - trust) * Double(r.minutes) / total) } }
        }
        prune()
    }

    private func credit(_ toks: [String], _ project: String, _ sec: Double) {
        for t in toks { Learner.add(&tokens[t, default: [:]], project, sec) }
        Learner.add(&projects, project, sec)
    }

    private func prune() {
        if tokens.count <= 6000 { return }
        let drop = tokens.map { ($0.key, $0.value.values.reduce(0, +)) }.sorted { $0.1 < $1.1 }.prefix(tokens.count - 5000)
        for (k, _) in drop { tokens.removeValue(forKey: k) }
    }

    func rename(_ oldName: String, _ newName: String) {
        let ol = oldName.lowercased()
        for (t, var d) in tokens {
            guard let key = d.keys.first(where: { $0.lowercased() == ol }), let v = d[key] else { continue }
            d.removeValue(forKey: key)
            Learner.add(&d, newName, v)
            tokens[t] = d
        }
        if let pk = projects.keys.first(where: { $0.lowercased() == ol }), let v = projects[pk] {
            projects.removeValue(forKey: pk)
            Learner.add(&projects, newName, v)
        }
        save()
    }
}

final class Assignment {
    let span: Span
    let project: String?
    let source: String?   // switch · match · context · last · nil
    init(_ span: Span, _ project: String?, _ source: String?) { self.span = span; self.project = project; self.source = source }
}

struct Evidence {
    var app: String, title: String
    var project: String?, source: String?
    var seconds: Double
}

struct SuggestedRow {
    var name: String
    var note: String?
    var share: Double
}

final class Suggestion {
    var rows: [SuggestedRow] = []
    var seen: [Evidence] = []
    var assigned: [Assignment] = []
    var basis = ""             // switch · activity · last · ""
    var firstSwitch: Date?
    var trackedSeconds = 0.0

    /// Splits [start, end] into projects:
    ///  · after a switch, time belongs to the project you switched to;
    ///  · before it, windows are matched to projects; unrecognised windows inherit the
    ///    project of the nearest recognised one; with no clues at all → the last project.
    static func build(_ store: Store, _ learner: Learner?, _ spans: [Span], _ switches: [SwitchEvent], context: String?, start: Date, end: Date) -> Suggestion {
        let res = Suggestion()
        if end <= start { return res }
        let projects = store.data.projects
        struct Sw { var at: Date; var project: String; var note: String? }
        var sw: [Sw] = switches.compactMap { w in T.parse(w.at).map { Sw(at: $0, project: w.project, note: w.note) } }
            .filter { $0.at > start && $0.at < end }.sorted { $0.at < $1.at }
        // A switch at or before the start sets the context for the whole stretch.
        let before = switches.compactMap { w in T.parse(w.at).map { (at: $0, w: w) } }.filter { $0.at <= start }.sorted { $0.at < $1.at }.last
        if let b = before { sw.insert(Sw(at: start, project: b.w.project, note: b.w.note), at: 0) }

        var wall: [String: Double] = [:]          // lowercased → seconds
        var wallName: [String: String] = [:]
        var firstSeen: [String: Date] = [:]
        var notes: [String: String] = [:]
        func addWall(_ p: String?, _ sec: Double, _ at: Date) {
            guard let p = p, !p.isEmpty, sec > 0 else { return }
            let name = store.canonical(p), k = name.lowercased()
            wall[k, default: 0] += sec
            if wallName[k] == nil { wallName[k] = name }
            if firstSeen[k] == nil || at < firstSeen[k]! { firstSeen[k] = at }
        }

        var assigned: [Assignment] = []
        var source: [ObjectIdentifier: String] = [:]
        let ctx = (context ?? "").isEmpty ? store.lastProject() : context
        var anyMatch = false

        // One range of time: either "open" (no switch declared) or declared by a switch.
        // Windows that clearly belong to a project go to it; the rest go to the declared project,
        // or (open range) inherit from the nearest recognised window within 15 min.
        func range(_ a: Date, _ b: Date, _ declared0: String?, _ note: String?) {
            if b <= a { return }
            let declared = declared0.map { store.canonical($0) }
            let list = spans.compactMap { $0.clip(a, b) }.sorted { $0.start < $1.start }
            let guess: [String?] = list.map { learner?.classify($0.title, projects)?.project }
            var final = [String?](repeating: nil, count: list.count)
            for i in 0..<list.count {
                if let g = guess[i] { final[i] = g; source[ObjectIdentifier(list[i])] = "match"; anyMatch = true; continue }
                if let d = declared { final[i] = d; source[ObjectIdentifier(list[i])] = "switch"; continue }
                var pick: String?
                var j = i - 1
                while j >= 0 {
                    if let g = guess[j] { if list[i].start.timeIntervalSince(list[j].end) / 60 <= 15 { pick = g }; break }
                    j -= 1
                }
                if pick == nil {
                    j = i + 1
                    while j < list.count {
                        if let g = guess[j] { if list[j].start.timeIntervalSince(list[i].end) / 60 <= 15 { pick = g }; break }
                        j += 1
                    }
                }
                if let p = pick { final[i] = p; source[ObjectIdentifier(list[i])] = "context" }
            }
            var secs: [String: Double] = [:]
            var secOrder: [String] = []
            var first: [String: Date] = [:]
            for i in 0..<list.count {
                guard let f = final[i] else { continue }
                if secs[f] == nil { secOrder.append(f) }
                secs[f, default: 0] += list[i].seconds
                if first[f] == nil { first[f] = list[i].start }
            }
            let rangeWall = b.timeIntervalSince(a)
            var known = secs.values.reduce(0, +)
            if known <= 0 {
                if var p = declared ?? ctx, !p.isEmpty {
                    p = store.canonical(p)
                    secs[p] = 1; secOrder = [p]; first[p] = a; known = 1
                    for i in 0..<list.count { final[i] = p; source[ObjectIdentifier(list[i])] = declared != nil ? "switch" : "last" }
                }
            }
            for i in 0..<list.count {
                assigned.append(Assignment(list[i], final[i], final[i] != nil ? source[ObjectIdentifier(list[i])] : nil))
            }
            if known > 0 { for k in secOrder { addWall(k, rangeWall * secs[k]! / known, first[k]!) } }
            if let d = declared, let n = note, !n.trimmingCharacters(in: .whitespaces).isEmpty, notes[d.lowercased()] == nil { notes[d.lowercased()] = n }
        }

        let openEnd = sw.first?.at ?? end
        range(start, openEnd, nil, nil)
        for i in 0..<sw.count {
            let a = sw[i].at, b = i + 1 < sw.count ? sw[i + 1].at : end
            range(a, b, sw[i].project, sw[i].note)
            if a > start && res.firstSwitch == nil { res.firstSwitch = a }
        }
        res.basis = !sw.isEmpty ? "switch" : anyMatch ? "activity" : !wall.isEmpty ? "last" : ""

        // rows: keep projects with a real share, in the order they came up, at most 4
        let totalWall = wall.values.reduce(0, +)
        if totalWall > 0 {
            var keep = wall.filter { $0.value / totalWall >= 0.07 || $0.value >= 300 }.sorted { $0.value > $1.value }.prefix(4).map { $0 }
            if keep.isEmpty { keep = Array(wall.sorted { $0.value > $1.value }.prefix(1)) }
            let kept = keep.reduce(0) { $0 + $1.value }
            for kv in keep.sorted(by: { firstSeen[$0.key]! < firstSeen[$1.key]! }) {
                res.rows.append(SuggestedRow(name: wallName[kv.key]!, note: notes[kv.key], share: kv.value / kept))
            }
        }

        // what was seen, grouped by window
        res.trackedSeconds = assigned.reduce(0) { $0 + $1.span.seconds }
        res.assigned = assigned
        var groups: [String: [Assignment]] = [:]
        var gOrder: [String] = []
        for a in assigned {
            let k = a.span.app + "\u{1}" + a.span.title
            if groups[k] == nil { gOrder.append(k) }
            groups[k, default: []].append(a)
        }
        res.seen = gOrder.map { k -> Evidence in
            let g = groups[k]!
            var byProj: [String: Double] = [:]
            var pOrder: [String] = []
            var firstSrc: [String: String?] = [:]
            for a in g {
                let p = a.project ?? ""
                if byProj[p] == nil { pOrder.append(p); firstSrc[p] = a.source }
                byProj[p, default: 0] += a.span.seconds
            }
            let top = pOrder.enumerated().sorted { a, b in byProj[a.element]! != byProj[b.element]! ? byProj[a.element]! > byProj[b.element]! : a.offset < b.offset }.first!.element
            return Evidence(app: g[0].span.app, title: g[0].span.title, project: top.isEmpty ? nil : top,
                            source: top.isEmpty ? nil : (firstSrc[top] ?? nil), seconds: g.reduce(0) { $0 + $1.span.seconds })
        }.sorted { $0.seconds > $1.seconds }
        return res
    }

    /// Turns shares into minutes on a 5-minute grid that add up to the total.
    static func distribute(_ shares: [Double], _ total0: Int, step: Int = 5) -> [Int] {
        let n = shares.count
        var m = [Int](repeating: 0, count: n)
        if n == 0 { return m }
        let total = max(step, Int((Double(total0) / Double(step)).rounded(.toNearestOrEven)) * step)
        let sum = shares.reduce(0, +)
        if sum <= 0 { m[0] = total; return m }
        for i in 0..<n { m[i] = max(step, Int((shares[i] / sum * Double(total) / Double(step)).rounded(.toNearestOrEven)) * step) }
        var diff = total - m.reduce(0, +)
        while diff != 0 {
            var idx = 0
            for i in 1..<n where m[i] > m[idx] { idx = i }
            if diff < 0 && m[idx] - step < step {
                // can't shrink the largest below one step; find any row that can give
                guard let k = m.firstIndex(where: { $0 - step >= step }) else { break }
                idx = k
            }
            m[idx] += diff > 0 ? step : -step
            diff += diff > 0 ? -step : step
        }
        return m
    }
}
