import Foundation
// Mirror of test/RefDump.cs: same lines, so the Mac port can be diffed against the Windows app.
func F2(_ v: Double) -> String { return String(format: "%.2f", v) }
func o(_ v: Int?) -> String { return v.map(String.init) ?? "" }
func mk(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0) -> Date {
    return T.cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: mi))!
}
let args = CommandLine.arguments
let data = URL(fileURLWithPath: args[1])
L.set(args.count > 2 ? args[2] : "en")
let now = mk(2026, 11, 30, 17, 30)
for s in ["45", "45m", "45 min", "1:15", "1h", "1h15", "1h 15m", "1.5", "1.5h", "1,5", ".5", "2 hours", "abc", "", "30:00", "999"] {
    print("dur " + s + " = " + (T.parseDuration(s).map(String.init) ?? "null"))
}
for s in ["9:30", "09:30", "930", "0930", "9.30", "9", "24:00", "7:5", "23:59"] {
    print("clock " + s + " = " + (T.parseClock(s, T.startOfDay(now)).map(T.iso) ?? "null"))
}
for m in [0.0, 2.4, 2.5, 7.5, 12.4, 62.5] { print("round5 " + F2(m) + " = \(T.round5(m))") }
for d in [[0.5, 0.5], [0.7, 0.2, 0.1], [0.33, 0.33, 0.34], [1.0], [0.9, 0.05, 0.05]] {
    for t in [60, 47, 5, 125] {
        print("dist " + d.map(F2).joined(separator: ",") + " / \(t) = " + Suggestion.distribute(d, t).map(String.init).joined(separator: ","))
    }
}
for n in [0, 1, 2, 3, 5, 11, 21, 22, 101, 102, 104] { print("p \(n) " + L.p(n, "{0} day", "{0} days") + " | " + L.p(n, "{1} of {0} day", "{1} of {0} days", "X")) }
for m in [0, 5, 60, 75, 600] { print("long \(m) " + L.long(m)) }
for d in [0, 1, 3, 8, 20] { print("ago \(d) " + L.ago(T.addDays(now, -d), now)) }
print("f " + L.f("on {0} since {1}", "Proj", "10:00") + " | " + L.f("Today {0} work", "3:00"))

let st = Store(dir: data); st.load(now: now)
print("entries \(st.data.entries.count) projects \(st.data.projects.count)")
print("last " + (st.lastProject() ?? ""))
for q in ["", "mo", "mom v", "sun", "brk", "adaptive video"] {
    print("suggest '" + q + "' = " + st.suggest(q, exclude: nil, max: 6).map { $0.name }.joined(separator: " / "))
}
for ws in [mk(2026, 11, 16), mk(2026, 11, 23), mk(2026, 11, 30)] {
    print("=== report " + T.dayKey(ws))
    print(st.weekReport(ws), terminator: "")
    print("totals " + st.totals(st.work(st.entriesInWeek(ws))).map { $0.name + "=\($0.minutes)" }.joined(separator: " / "))
}
let today = st.entriesOn(T.workDay(now))
let todayParts: [String] = today.map { e in "\(e.start ?? "")-\(e.end ?? "") \(e.project) \(e.minutes)\(e.idle ? " idle" : "")" }
print("today " + todayParts.joined(separator: " / "))
print("notes " + st.notesFor(st.entriesOn(mk(2026, 11, 24)), "Nansen Hype Video"))

for (range, name) in [(StatRange.week, "Week"), (.month, "Month"), (.all, "All")] {
    let r = StatsEngine.compute(st, range, now: now, activity: nil)
    print("=== stats " + name)
    print("head " + StatsEngine.headline(r))
    print("fun " + StatsEngine.funLine(r))
    print("nums work \(r.workMin) break \(r.breakMin) idle \(r.idleMin) bc \(r.breakCount) ci \(r.checkins) notes \(r.notes) entries \(r.entries) prev \(o(r.prevWorkMin)) streak \(r.streak) days \(r.days.count) workdays \(r.workDays) avgday \(F2(r.avgDay))")
    let wsText = r.workShare.map(F2).joined(separator: ",")
    print("prof start \(o(r.avgStart)) end \(o(r.avgEnd)) timed \(r.timedDays) peak \(o(r.peakHour)) \(F2(r.peakShare)) ws \(wsText)")
    let pts: [String] = r.habit.map { p in "\(T.dayKey(p.day))@\(p.minute)+\(p.length)" }
    print("habit \(r.habitName ?? "") \(r.habitIsLunch ? "True" : "False") avg \(o(r.habitAvg)) slope \(r.habitSlope.map(F2) ?? "") pts \(pts.joined(separator: ","))")
    print("cap " + StatsEngine.habitCaption(r) + " | " + StatsEngine.driftCaption(r))
    let wk: [String] = r.weeks.map { w in "\(T.dayKey(w.start))=\(w.minutes)" }
    let wda: [String] = r.weekdayAvg.map(F2)
    let wdd: [String] = r.weekdayDays.map { String($0) }
    print("weeks \(wk.joined(separator: ",")) wd \(wda.joined(separator: ",")) / \(wdd.joined(separator: ","))")
    for p in r.projects { print("proj " + p.name + " \(p.minutes) \(p.days) \(p.entries) " + T.dayKey(p.lastDay)) }
    for b in r.breaks { print("brk " + b.name + " \(b.count) \(b.minutes) " + F2(b.avg) + " " + o(b.usual) + " " + F2(b.spread)) }
    for a in r.awards { print("award " + a.title + " | " + a.big + " | " + a.detail) }
    for d in r.days { print("day \(T.dayKey(d.day)) w\(d.work) b\(d.brk) i\(d.idle) u\(d.untimed) n\(d.notes) \(o(d.first))-\(o(d.last)) segs \(d.segs.count) p\(d.projects.count) c\(d.checkins.count)") }
}

let lr = Learner(dataDir: data); lr.load()
let t0 = mk(2026, 11, 30, 15, 0)
var spans: [Span] = []
let w: [[String]] = [["Premiere Pro", "Solana Lil Timmy cut v3 - Premiere Pro"], ["Chrome", "Slack | mom-operational"],
    ["Chrome", "Nansen hype brief - Google Docs"], ["Figma", "Adaptive Video storyboard"], ["Telegram", "Yers"], ["Premiere Pro", "Solana Lil Timmy cut v3 - Premiere Pro"]]
let len = [600.0, 120, 900, 400, 60, 1200]
var tt = t0
for i in 0..<w.count { spans.append(Span(start: tt, end: tt.addingTimeInterval(len[i]), app: w[i][0], title: ActivityTracker.cleanTitle(w[i][1], w[i][0]))); tt = tt.addingTimeInterval(len[i] + 5) }
for s in spans { let g = lr.classify(s.title, st.data.projects); let gs: String = g.map { "\($0.project) \(F2($0.score)) \(F2($0.margin))" } ?? "null"; print("classify \(s.title) = \(gs)") }
for t in ["Inbox - Google Chrome", "Google Chrome - Inbox", "draft*", "Chrome", " x | Chrome "] { print("clean '" + t + "' = '" + ActivityTracker.cleanTitle(t, "Google Chrome") + "'") }
for a in ["Adobe Premiere Pro 2025", "Google Chrome", "Blender 4.2", "Slack Desktop", "DaVinci Resolve (x64)"] { print("short " + a + " = " + ActivityTracker.shortApp(a)) }
print("tok " + Learner.tok("Solana_Lil-Timmy v3 cut 1080p FINAL (copy).prproj — MOM").joined(separator: ","))
let sws = [SwitchEvent(at: T.iso(T.addMinutes(t0, 40)), project: "MOM Viral", note: "client call")]
for sw in [[], sws] {
    let sg = Suggestion.build(st, lr, spans, sw, context: nil, start: t0, end: T.addMinutes(t0, 60))
    let rows: [String] = sg.rows.map { r in "\(r.name) \(F2(r.share)) \(r.note ?? "")" }
    print("sugg basis \(sg.basis) first \(sg.firstSwitch.map(T.iso) ?? "") tracked \(F2(sg.trackedSeconds)) rows \(rows.joined(separator: " / "))")
    for e in sg.seen { print("  seen \(e.app) | \(e.title) | \(e.project ?? "") | \(e.source ?? "") | \(F2(e.seconds))") }
    print("  split " + Suggestion.distribute(sg.rows.map { $0.share }, 60).map(String.init).joined(separator: ","))
}
let res = StatsResult(); StatsEngine.summarize(res, spans)
let appsText: [String] = res.apps.map { a in "\(a.name)=\(F2(a.seconds))" }
print("act \(F2(res.trackedSec)) sw \(res.switches) days \(res.activityDays) apps \(appsText.joined(separator: ",")) top \(res.topWindow ?? "") @ \(res.topWindowApp ?? "") \(F2(res.topWindowSec))")
