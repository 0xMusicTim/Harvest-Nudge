import Foundation

enum StatRange { case week, month, all }

final class StatSeg {
    var from: Int, to: Int          // minutes after midnight of the work day (past midnight = over 1440)
    var project: String
    var note: String?
    var isBreak: Bool, idle: Bool
    init(from: Int, to: Int, project: String, note: String? = nil, isBreak: Bool = false, idle: Bool = false) {
        self.from = from; self.to = to; self.project = project; self.note = note; self.isBreak = isBreak; self.idle = idle
    }
    var minutes: Int { return to - from }
}

final class StatDay {
    let day: Date
    var work = 0, brk = 0, idle = 0, untimed = 0, notes = 0
    var first: Int?, last: Int?   // minutes after midnight
    var segs: [StatSeg] = []
    var projects = Set<String>()  // lowercased
    var checkins = Set<String>()
    init(day: Date) { self.day = day }
    var timed: Bool { return first != nil }
}

struct StatProject { var name: String; var minutes: Int; var days: Int; var entries: Int; var lastDay: Date }

struct StatBreak {
    var name: String
    var count: Int, minutes: Int
    var avg: Double
    var usual: Int?               // median start, minutes after midnight
    var spread: Double = 0        // std. deviation of the start, minutes
}

struct StatAward { var title: String; var big: String; var detail: String }
struct StatApp { var name: String; var seconds: Double }
struct StatPoint { var day: Date; var minute: Int; var length: Int }

final class StatsResult {
    var range = StatRange.week
    var from = Date(), to = Date(), today = Date()
    var days: [StatDay] = []           // logged days in range, oldest first
    var workMin = 0, breakMin = 0, idleMin = 0, breakCount = 0, checkins = 0, notes = 0, entries = 0
    var prevWorkMin: Int?
    var prevLabel = "", prevVs = ""
    var streak = 0
    var projects: [StatProject] = []
    var breaks: [StatBreak] = []
    var avgStart: Int?, avgEnd: Int?
    static let bins = 112              // 15-minute bins from midnight to 4 AM the next day
    var workShare = [Double](repeating: 0, count: StatsResult.bins)
    var breakShare = [Double](repeating: 0, count: StatsResult.bins)
    var timedDays = 0
    var peakHour: Int?
    var peakShare = 0.0
    var habitName: String?             // "Lunch" (or the most frequent break)
    var habitIsLunch = false
    var habit: [StatPoint] = []
    var habitAvg: Int?
    var habitSlope: Double?            // minutes per week (later = positive)
    var awards: [StatAward] = []
    var weeks: [(start: Date, minutes: Int)] = []
    var weekdayAvg = [Double](repeating: -1, count: 7)   // Monday first; -1 = no data
    var weekdayDays = [Int](repeating: 0, count: 7)
    // window activity
    var trackedSec = 0.0
    var switches = 0, activityDays = 0
    var apps: [StatApp] = []
    var topWindow: String?, topWindowApp: String?
    var topWindowSec = 0.0
    var switchiestDay: Date?
    var switchiestCount = 0

    var workDays: Int { return days.filter { $0.work > 0 }.count }
    var avgDay: Double { let n = workDays; return n == 0 ? 0 : Double(workMin) / Double(n) }
    var isEmpty: Bool { return days.isEmpty }
}

/// Everything the Stats window shows, computed from data.json (and the activity log).
enum StatsEngine {
    private static let lunchWords = Rx("lunch|обед|ланч|linner|kosilo|malica|almuerzo|almoço|almoco", ignoreCase: true)

    static let trilogyMin = 686     // The Lord of the Rings, extended editions back to back
    static let albumMin = 45
    static let matchMin = 90

    private static func rnd(_ v: Double) -> Int { return Int(v.rounded(.toNearestOrEven)) }

    /// "12:30" → 750; times before 4 AM belong to the night of the work day (→ over 1440).
    static func minute(_ hhmm: String?) -> Int? {
        guard let s = hhmm, !s.isEmpty else { return nil }
        let p = s.split(separator: ":", omittingEmptySubsequences: false)
        guard p.count == 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        var v = h * 60 + m
        if h < T.dayStartsAtHour { v += 1440 }
        return v
    }

    /// 750 → "12:30"; 1500 → "01:00".
    static func clock(_ minute: Int) -> String {
        let m = ((minute % 1440) + 1440) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    static func rangeFor(_ range: StatRange, today: Date, firstDay: Date) -> (from: Date, to: Date) {
        switch range {
        case .week: return (T.weekStart(today), today)
        case .month: return (T.addDays(today, -29), today)
        case .all: return (firstDay < today ? firstDay : today, today)
        }
    }

    static func compute(_ st: Store, _ range: StatRange, now: Date, activity: ((Date, Date) -> [Span])?) -> StatsResult {
        let r = StatsResult()
        r.range = range
        r.today = T.workDay(now)
        let all = st.data.entries.filter { T.parseDay($0.date) != nil }
        let firstDay = all.map { T.parseDay($0.date)! }.min() ?? r.today
        let (from, to) = rangeFor(range, today: r.today, firstDay: firstDay)
        r.from = from; r.to = to

        let inRange = all.filter { let d = T.parseDay($0.date)!; return d >= from && d <= to }
        r.days = buildDays(st, inRange)
        r.workMin = r.days.reduce(0) { $0 + $1.work }
        r.breakMin = r.days.reduce(0) { $0 + $1.brk }
        r.idleMin = r.days.reduce(0) { $0 + $1.idle }
        r.entries = inRange.count
        r.notes = inRange.filter { !($0.note ?? "").trimmingCharacters(in: .whitespaces).isEmpty }.count
        r.checkins = r.days.reduce(0) { $0 + $1.checkins.count }
        r.breakCount = inRange.filter { !$0.idle && st.isBreak($0.project) }.count

        // previous period, same length
        if range != .all {
            let len = T.daysBetween(from, to) + 1
            let back = range == .week ? 7 : len
            let pf = T.addDays(from, -back), pt = T.addDays(to, -back)
            let prev = all.filter { let d = T.parseDay($0.date)!; return d >= pf && d <= pt && !$0.idle && !st.isBreak($0.project) }
            if !prev.isEmpty {
                r.prevWorkMin = prev.reduce(0) { $0 + $1.minutes }
                r.prevLabel = range == .week ? L.tr("same days last week") : L.tr("the 30 days before")
                r.prevVs = range == .week ? L.tr("vs same days last week") : L.tr("vs the 30 days before")
            }
        }

        r.streak = streak(st, all, r.today)
        projectsOf(st, r, inRange)
        breaksOf(st, r, inRange)
        profile(r)
        habit(r)
        rhythm(r)
        awards(r)
        if let act = activity {
            // the window log can be long (kept up to a year): read at most the last 90 days
            let start = r.from < T.addDays(r.to, -89) ? T.addDays(r.to, -89) : r.from
            let spans = act(start, T.addDays(r.to, 2)).filter { s in
                let wd = T.workDay(s.start)
                return s.end > s.start && wd >= r.from && wd <= r.to
            }
            if !spans.isEmpty { summarize(r, spans) }
        }
        return r
    }

    private static func buildDays(_ st: Store, _ es: [Entry]) -> [StatDay] {
        var groups: [String: [Entry]] = [:]
        for e in es { groups[e.date, default: []].append(e) }
        var days: [StatDay] = []
        for key in groups.keys.sorted() {
            let d = StatDay(day: T.parseDay(key)!)
            for e in groups[key]! {
                let brk = !e.idle && st.isBreak(e.project)
                if e.idle { d.idle += e.minutes }
                else if brk { d.brk += e.minutes }
                else { d.work += e.minutes; d.projects.insert(e.project.lowercased()) }
                if !(e.note ?? "").trimmingCharacters(in: .whitespaces).isEmpty { d.notes += 1 }
                guard let a = minute(e.start), let b0 = minute(e.end) else { d.untimed += e.minutes; continue }
                let s = a
                var f = b0
                if f <= s { f += 1440 }
                if f - s > 20 * 60 { d.untimed += e.minutes; continue }
                d.segs.append(StatSeg(from: s, to: f, project: e.project, note: e.note, isBreak: brk, idle: e.idle))
                if let c = e.created, !c.isEmpty { d.checkins.insert(c) }
                d.first = d.first.map { min($0, s) } ?? s
                d.last = d.last.map { max($0, f) } ?? f
            }
            d.segs.sort { $0.from != $1.from ? $0.from < $1.from : $0.to < $1.to }
            days.append(d)
        }
        return days
    }

    /// Weekdays in a row with work logged, up to today (today counts once it has time; weekends never break it).
    static func streak(_ st: Store, _ all: [Entry], _ today: Date) -> Int {
        let has = Set(all.filter { !$0.idle && !st.isBreak($0.project) }.map { $0.date })
        var d = today
        if !has.contains(T.dayKey(d)) { d = T.addDays(d, -1) }
        var n = 0
        for _ in 0..<4000 {
            let weekend = T.weekdayIndex(d) >= 5
            if has.contains(T.dayKey(d)) { if !weekend { n += 1 }; d = T.addDays(d, -1); continue }
            if weekend { d = T.addDays(d, -1); continue }
            break
        }
        return n
    }

    private static func grouped(_ es: [Entry]) -> [[Entry]] {
        var map: [String: [Entry]] = [:]
        var order: [String] = []
        for e in es {
            let k = e.project.lowercased()
            if map[k] == nil { order.append(k) }
            map[k, default: []].append(e)
        }
        return order.map { map[$0]! }
    }

    private static func projectsOf(_ st: Store, _ r: StatsResult, _ es: [Entry]) {
        for g in grouped(es.filter { !$0.idle && !st.isBreak($0.project) }) {
            r.projects.append(StatProject(name: g[0].project, minutes: g.reduce(0) { $0 + $1.minutes }, days: Set(g.map { $0.date }).count,
                                          entries: g.count, lastDay: g.map { T.parseDay($0.date)! }.max()!))
        }
        r.projects.sort { $0.minutes != $1.minutes ? $0.minutes > $1.minutes : $0.name < $1.name }
    }

    private static func breaksOf(_ st: Store, _ r: StatsResult, _ es: [Entry]) {
        for g in grouped(es.filter { !$0.idle && st.isBreak($0.project) }) {
            let starts = g.compactMap { minute($0.start) }.sorted()
            var b = StatBreak(name: g[0].project, count: g.count, minutes: g.reduce(0) { $0 + $1.minutes },
                              avg: Double(g.reduce(0) { $0 + $1.minutes }) / Double(g.count), usual: nil)
            if !starts.isEmpty {
                b.usual = starts[starts.count / 2]
                let mean = Double(starts.reduce(0, +)) / Double(starts.count)
                b.spread = (starts.reduce(0.0) { $0 + (Double($1) - mean) * (Double($1) - mean) } / Double(starts.count)).squareRoot()
            }
            r.breaks.append(b)
        }
        r.breaks.sort { $0.count != $1.count ? $0.count > $1.count : $0.minutes > $1.minutes }
    }

    private static func profile(_ r: StatsResult) {
        let timed = r.days.filter { $0.timed }
        r.timedDays = timed.count
        if timed.isEmpty { return }
        r.avgStart = rnd(Double(timed.reduce(0) { $0 + $1.first! }) / Double(timed.count))
        r.avgEnd = rnd(Double(timed.reduce(0) { $0 + $1.last! }) / Double(timed.count))
        let n = StatsResult.bins
        var wc = [Int](repeating: 0, count: n), bc = [Int](repeating: 0, count: n)
        for d in timed {
            var w = [Bool](repeating: false, count: n), b = [Bool](repeating: false, count: n)
            for s in d.segs where !s.idle {
                var i = max(0, s.from / 15)
                while i < n && i * 15 < s.to {
                    let ov = min(s.to, i * 15 + 15) - max(s.from, i * 15)
                    if ov >= 8 { if s.isBreak { b[i] = true } else { w[i] = true } }
                    i += 1
                }
            }
            for i in 0..<n { if w[i] { wc[i] += 1 }; if b[i] { bc[i] += 1 } }
        }
        for i in 0..<n {
            r.workShare[i] = Double(wc[i]) / Double(timed.count)
            r.breakShare[i] = Double(bc[i]) / Double(timed.count)
        }
        var best = 0.0
        for h in 0..<28 {
            let v = (r.workShare[h * 4] + r.workShare[h * 4 + 1] + r.workShare[h * 4 + 2] + r.workShare[h * 4 + 3]) / 4.0
            if v > best + 1e-9 { best = v; r.peakHour = h }
        }
        r.peakShare = best
    }

    /// Lunch o'clock (or your most frequent break when there's no lunch): when it starts, and which way it drifts.
    private static func habit(_ r: StatsResult) {
        func points(_ name: String?) -> [StatPoint] {
            var list: [StatPoint] = []
            for d in r.days {
                let s = d.segs.filter { $0.isBreak && (name == nil ? lunchWords.test($0.project) : $0.project.lowercased() == name!.lowercased()) }
                    .min { $0.from < $1.from }
                if let s = s { list.append(StatPoint(day: d.day, minute: s.from, length: s.minutes)) }
            }
            return list
        }
        var pts = points(nil)
        if pts.count >= 2 { r.habitName = "Lunch"; r.habitIsLunch = true }
        else {
            guard let fav = r.breaks.filter({ $0.usual != nil }).max(by: { $0.count < $1.count }) else { return }
            // max(by:) keeps the last of equal counts; the Windows app keeps the first
            let firstFav = r.breaks.first { $0.usual != nil && $0.count == fav.count }!
            pts = points(firstFav.name)
            if pts.count < 2 { return }
            r.habitName = firstFav.name
        }
        r.habit = pts
        r.habitAvg = rnd(Double(pts.reduce(0) { $0 + $1.minute }) / Double(pts.count))
        if pts.count >= 4 && T.daysBetween(pts[0].day, pts[pts.count - 1].day) >= 4 {
            let x = pts.map { Double(T.daysBetween(pts[0].day, $0.day)) }
            let y = pts.map { Double($0.minute) }
            let mx = x.reduce(0, +) / Double(x.count), my = y.reduce(0, +) / Double(y.count)
            let sxx = x.reduce(0.0) { $0 + ($1 - mx) * ($1 - mx) }
            if sxx > 0 {
                var sxy = 0.0
                for i in 0..<x.count { sxy += (x[i] - mx) * (y[i] - my) }
                r.habitSlope = sxy / sxx * 7
            }
        }
    }

    private static func rhythm(_ r: StatsResult) {
        // hours per week, for the weeks in range (at most the last 12)
        var weeks: [Date] = []
        var w = T.weekStart(r.from)
        while w <= r.to { weeks.append(w); w = T.addDays(w, 7) }
        if weeks.count > 12 { weeks = Array(weeks.suffix(12)) }
        for w in weeks {
            let end = T.addDays(w, 7)
            r.weeks.append((w, r.days.filter { $0.day >= w && $0.day < end }.reduce(0) { $0 + $1.work }))
        }
        // average per weekday (Monday first), over days with work
        for i in 0..<7 {
            let ds = r.days.filter { $0.work > 0 && T.weekdayIndex($0.day) == i }
            r.weekdayDays[i] = ds.count
            r.weekdayAvg[i] = ds.isEmpty ? -1 : Double(ds.reduce(0) { $0 + $1.work }) / Double(ds.count)
        }
    }

    private static func day(_ d: Date) -> String { return L.dowDayMonth(d) }

    /// First element with the largest key (ties: the earliest one, like LINQ's stable OrderByDescending().First()).
    private static func firstMax<E>(_ xs: [E], _ key: (E) -> Double) -> E? {
        var best: E?
        var bk = -Double.infinity
        for x in xs { let k = key(x); if best == nil || k > bk { best = x; bk = k } }
        return best
    }

    private static func awards(_ r: StatsResult) {
        let work = r.days.filter { $0.work > 0 }
        if work.isEmpty { return }
        var a: [StatAward] = []

        let longest = firstMax(work) { Double($0.work) }!
        a.append(StatAward(title: L.tr("Longest day"), big: T.hm(longest.work), detail: L.f("of work on {0}", day(longest.day))))

        let timed = r.days.filter { $0.timed }
        if !timed.isEmpty {
            let late = firstMax(timed) { Double($0.last!) }!
            a.append(StatAward(title: late.last! >= 22 * 60 ? L.tr("Night owl") : L.tr("Latest finish"), big: clock(late.last!),
                               detail: L.f("wrapped up on {0}", day(late.day))))
            let early = firstMax(timed) { -Double($0.first!) }!
            a.append(StatAward(title: early.first! >= 11 * 60 ? L.tr("Early bird (relatively)") : L.tr("Early bird"), big: clock(early.first!),
                               detail: L.f("first start, {0}", day(early.day))))
        }

        // longest unbroken stretch on one project
        var bestRun: StatSeg?
        var bestDay = Date.distantPast
        var bestLen = 0
        for d in r.days {
            var cur: StatSeg?
            for s in d.segs where !s.isBreak && !s.idle {
                if let c = cur, c.project.lowercased() == s.project.lowercased() && s.from - c.to <= 2 {
                    cur = StatSeg(from: c.from, to: max(c.to, s.to), project: c.project)
                } else { cur = StatSeg(from: s.from, to: s.to, project: s.project) }
                if cur!.minutes > bestLen { bestLen = cur!.minutes; bestRun = cur; bestDay = d.day }
            }
        }
        if let run = bestRun, bestLen >= 60 {
            a.append(StatAward(title: L.tr("Marathon"), big: T.hm(bestLen), detail: L.f("of {0} in one go, {1}", run.project, day(bestDay))))
        }

        let juggle = firstMax(work) { Double($0.projects.count) * 100000 + Double($0.work) }!
        if juggle.projects.count >= 3 {
            a.append(StatAward(title: L.tr("Juggler"), big: L.p(juggle.projects.count, "{0} project", "{0} projects"), detail: L.f("in one day, {0}", day(juggle.day))))
        }

        if let loyal = firstMax(r.projects, { Double($0.days) * 10000000 + Double($0.minutes) }), work.count >= 3 {
            a.append(StatAward(title: loyal.days == work.count ? L.tr("Ride or die") : L.tr("Most loyal"),
                               big: L.p(work.count, "{1} of {0} day", "{1} of {0} days", loyal.days),
                               detail: loyal.name + (loyal.days == work.count ? " — " + L.tr("every single day") : "")))
        }

        if let ph = r.peakHour, r.timedDays >= 3 {
            a.append(StatAward(title: L.tr("Peak hour"), big: clock(ph * 60), detail: L.f("working at this hour on {0}% of days", rnd(r.peakShare * 100))))
        }

        if let chill = firstMax(r.days.filter { $0.brk > 0 }, { Double($0.brk) }) {
            a.append(StatAward(title: L.tr("Most breaks"), big: T.hm(chill.brk), detail: L.f("of breaks on {0}", day(chill.day))))
        }

        let fri = work.filter { T.weekdayIndex($0.day) == 4 }
        let rest = work.filter { T.weekdayIndex($0.day) <= 3 }
        if !fri.isEmpty && rest.count >= 2 {
            let f = Double(fri.reduce(0) { $0 + $1.work }) / Double(fri.count), o = Double(rest.reduce(0) { $0 + $1.work }) / Double(rest.count)
            a.append(StatAward(title: f < o - 15 ? L.tr("Friday feeling") : f > o + 15 ? L.tr("Friday warrior") : L.tr("Friday? What Friday"),
                               big: T.hm(rnd(f)), detail: L.f("on an average Friday, vs {0} Mon–Thu", T.hm(rnd(o)))))
        }

        if r.checkins > 0 {
            a.append(StatAward(title: L.tr("Check-ins answered"), big: L.N(r.checkins),
                               detail: L.f("about {0} a day", L.N1(Double(r.checkins) / Double(max(1, work.count))))))
        }

        if r.notes > 0, let lastNote = r.days.last(where: { $0.notes > 0 }) {
            let since = T.daysBetween(lastNote.day, r.today)
            a.append(StatAward(title: since >= 3 ? L.tr("Notes (missing you)") : L.tr("Note-taker"),
                               big: L.p(r.notes, "{0} note", "{0} notes"),
                               detail: since >= 3 ? L.p(since, "last one {0} day ago, on {1}", "last one {0} days ago, on {1}", day(lastNote.day))
                                                  : L.f("on {0}% of entries", 100 * r.notes / max(1, r.entries))))
        }
        r.awards = a
    }

    // MARK: window activity

    static func summarize(_ r: StatsResult, _ spans: [Span]) {
        var apps: [String: Double] = [:], appName: [String: String] = [:], appOrder: [String] = []
        var windows: [String: Double] = [:], winOrder: [String] = []
        var winApp: [String: String] = [:]
        var perDay: [Date: Int] = [:], dayOrder: [Date] = []
        var days = Set<Date>()
        var prev: Span?
        for s in spans {
            let sec = s.seconds
            r.trackedSec += sec
            let app = ActivityTracker.shortApp(s.app)
            let ak = app.lowercased()
            if apps[ak] == nil { appOrder.append(ak); appName[ak] = app }
            apps[ak, default: 0] += sec
            let title = ActivityTracker.cleanTitle(s.title, s.app)
            if !sameAsApp(title, app) && !sameAsApp(title, s.app) {
                let key = app + "\u{1}" + title
                if windows[key] == nil { winOrder.append(key) }
                windows[key, default: 0] += sec
                winApp[key] = app
            }
            let wd = T.workDay(s.start)
            days.insert(wd)
            if let p = prev, s.start.timeIntervalSince(p.end) <= 30 && (p.app != s.app || p.title != s.title) {
                r.switches += 1
                if perDay[wd] == nil { dayOrder.append(wd) }
                perDay[wd, default: 0] += 1
            }
            prev = s
        }
        r.activityDays = days.count
        r.apps = appOrder.enumerated().sorted { apps[$0.element]! != apps[$1.element]! ? apps[$0.element]! > apps[$1.element]! : $0.offset < $1.offset }
            .map { StatApp(name: appName[$0.element]!, seconds: apps[$0.element]!) }
        if let top = firstMax(winOrder, { windows[$0]! }) {
            r.topWindow = String(top[top.index(after: top.firstIndex(of: "\u{1}")!)...])
            r.topWindowApp = winApp[top]
            r.topWindowSec = windows[top]!
        }
        if let busiest = firstMax(dayOrder, { Double(perDay[$0]!) }) {
            r.switchiestDay = busiest; r.switchiestCount = perDay[busiest]!
        }
    }

    private static let rxWs = Rx("\\s+")
    private static func sameAsApp(_ title: String, _ app: String) -> Bool {
        if title.isEmpty { return true }
        let a = rxWs.replace(title, with: "").lowercased(), b = rxWs.replace(app, with: "").lowercased()
        return !b.isEmpty && (a.contains(b) || b.contains(a))
    }

    // MARK: words

    static func num(_ v: Double) -> String {
        if v >= 100 { return L.N(rnd(v)) }
        if v >= 10 { return L.N1(v.rounded(.toNearestOrEven)) }
        return L.N1(v)
    }

    /// The headline: one plain sentence about the range.
    static func headline(_ r: StatsResult) -> String {
        if r.isEmpty { return r.range == .week ? L.tr("Nothing logged this week yet.") : L.tr("Nothing logged in this range yet.") }
        let span = r.range == .week ? L.tr("This week:") : r.range == .month ? L.tr("Last 30 days:") : L.tr("So far:")
        var s = span + " " + L.p(r.workDays, "{1} of work over {0} day.", "{1} of work over {0} days.", T.hm(r.workMin))
        if let top = r.projects.first, r.workMin > 0 && r.projects.count > 1 {
            s += "  " + L.f("{0} took {1}% of it.", top.name, rnd(100.0 * Double(top.minutes) / Double(r.workMin)))
        }
        return s
    }

    /// A second, lighter line: the most remarkable thing in the data.
    static func funLine(_ r: StatsResult) -> String {
        if r.isEmpty { return L.tr("Clock in and check in a few times — the charts fill up as you go.") }
        if r.habitIsLunch, let avg = r.habitAvg, avg >= 16 * 60 {
            return L.f("Lunch happens around {0} on average. That's not lunch, that's linner.", clock(avg))
        }
        if r.switches > 200 && r.trackedSec / Double(r.switches) < 60 {
            return L.f("You switch windows every {0} seconds on average. Multitasking: confirmed.", rnd(r.trackedSec / Double(r.switches)))
        }
        let late = r.days.compactMap { $0.last }.max() ?? 0
        if late >= 23 * 60 { return L.f("Latest finish: {0}. The night shift has entered the chat.", clock(late)) }
        if r.checkins >= 20 { return L.f("{0} check-ins answered. That's a lot of honest hours.", L.N(r.checkins)) }
        return L.tr("Every check-in you answer makes these charts a little sharper.")
    }

    static func habitCaption(_ r: StatsResult) -> String {
        guard let m = r.habitAvg else { return "" }
        if !r.habitIsLunch { return L.tr("Your most frequent break, and when it usually starts.") }
        if m >= 16 * 60 { return L.tr("Officially linner territory.") }
        if m >= 15 * 60 { return L.tr("A proud member of the late-lunch club.") }
        if m >= 13 * 60 + 30 { return L.tr("Fashionably late.") }
        return L.tr("Right on schedule.")
    }

    static func driftCaption(_ r: StatsResult) -> String {
        guard let s = r.habitSlope else { return r.habit.count < 4 ? L.tr("A few more to see which way it drifts.") : "" }
        if abs(s) < 6 { return L.tr("Steady — barely drifts week to week.") }
        return s > 0 ? L.f("Drifting later by about {0} min a week.", rnd(abs(s))) : L.f("Creeping earlier by about {0} min a week.", rnd(abs(s)))
    }
}
