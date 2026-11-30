import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Updates from GitHub Releases, same repo as Windows. A release carries HarvestNudge.exe for Windows and
/// HarvestNudge-mac.zip (the app bundle, zipped) for the Mac. The app downloads the zip, checks the bundle inside
/// really is Harvest Nudge at that version, then swaps itself and restarts.
enum Updates {
    static let repo = "0xMusicTim/Harvest-Nudge"
    static let assetName = "HarvestNudge-mac.zip"
    static let bundleId = "agency.mom.harvestnudge"
    static var repoPage: String { return "https://github.com/" + repo }
    static var latestApi: String { return "https://api.github.com/repos/" + repo + "/releases/latest" }

    struct Version: Comparable, CustomStringConvertible {
        var parts: [Int]
        init(_ a: Int, _ b: Int, _ c: Int) { parts = [a, b, c] }
        static func < (x: Version, y: Version) -> Bool { return x.parts.lexicographicallyPrecedes(y.parts) }
        var description: String { return parts.map(String.init).joined(separator: ".") }
    }

    struct Release {
        var version: Version
        var tag: String
        var url: String
        var size: Int
        var page: String?
    }

    private static let rxVer = Rx("(\\d+)\\.(\\d+)(?:\\.(\\d+))?")

    /// "v3.4.1", "3.4", "Harvest Nudge 3.10.0" → version; nil if there isn't one.
    static func parseTag(_ tag: String?) -> Version? {
        guard let t = tag, let m = rxVer.match(t) else { return nil }
        return Version(Int(m[1]) ?? 0, Int(m[2]) ?? 0, Int(m[3]) ?? 0)
    }

    static var current: Version {
        let s = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return parseTag(s) ?? Version(0, 0, 0)
    }

    /// Reads GitHub's "latest release" JSON. Nil when it has no Mac zip attached.
    static func parse(_ json: Data) -> Release? {
        guard let root = (try? JSONSerialization.jsonObject(with: json)) as? [String: Any] else { return nil }
        let tag = root["tag_name"] as? String ?? ""
        guard let v = parseTag(tag) ?? parseTag(root["name"] as? String) else { return nil }
        guard let assets = root["assets"] as? [[String: Any]] else { return nil }
        var pick: [String: Any]?
        for a in assets {
            let n = (a["name"] as? String ?? "").lowercased()
            if n == assetName.lowercased() { pick = a; break }
            if pick == nil && n.hasSuffix(".zip") && n.contains("mac") { pick = a }
        }
        guard let p = pick, let url = p["browser_download_url"] as? String, !url.isEmpty else { return nil }
        let size = (p["size"] as? Int) ?? Int((p["size"] as? Double) ?? 0)
        return Release(version: v, tag: tag, url: url, size: size, page: root["html_url"] as? String)
    }

    private static func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url)
        r.setValue("HarvestNudge-mac/\(current) (+\(repoPage))", forHTTPHeaderField: "User-Agent")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        r.timeoutInterval = 30
        return r
    }

    /// Test builds (version 0.x, from the "mac-test" pre-release) also look at that pre-release, so a tester
    /// gets each new test build; everyone else only ever sees published releases.
    static var testChannel: Bool { return current.parts[0] == 0 }
    static var testApi: String { return "https://api.github.com/repos/" + repo + "/releases/tags/mac-test" }

    /// The newest release for this copy (nil when there's none yet or it has no Mac build). Calls back on the main queue.
    static func fetchLatest(_ done: @escaping (Release?, Error?) -> Void) {
        fetch(latestApi) { rel, err in
            if !testChannel { done(rel, err); return }
            fetch(testApi) { test, _ in
                var best = rel
                if let t = test, best == nil || t.version > best!.version { best = t }
                done(best, best == nil ? err : nil)
            }
        }
    }

    private static func fetch(_ api: String, _ done: @escaping (Release?, Error?) -> Void) {
        guard let url = URL(string: api) else { done(nil, nil); return }
        URLSession.shared.dataTask(with: request(url)) { data, resp, err in
            var rel: Release?
            var e = err
            if e == nil, let http = resp as? HTTPURLResponse {
                if http.statusCode == 200, let d = data { rel = parse(d) }
                else if http.statusCode != 404 { e = NSError(domain: "GitHub", code: http.statusCode) }
            }
            DispatchQueue.main.async { done(rel, e) }
        }.resume()
    }

    /// Where the running app lives, and whether it can replace itself there.
    static var appURL: URL { return Bundle.main.bundleURL }
    /// macOS runs apps opened straight from Downloads from a random read-only copy until they're moved.
    static var translocated: Bool { return appURL.path.contains("/AppTranslocation/") }

    /// Downloads and unpacks the release into a staging folder; calls back with the new .app or a problem.
    static func download(_ r: Release, into dir: URL, _ done: @escaping (URL?, String?) -> Void) {
        guard let url = URL(string: r.url) else { done(nil, L.tr("the download was incomplete")); return }
        var req = request(url)
        req.setValue("application/octet-stream", forHTTPHeaderField: "Accept")
        req.timeoutInterval = 300
        URLSession.shared.downloadTask(with: req) { tmp, resp, err in
            var app: URL?
            var problem: String?
            defer { DispatchQueue.main.async { done(app, problem) } }
            if let e = err { problem = L.f("download failed ({0})", e.localizedDescription); return }
            guard let tmp = tmp else { problem = L.tr("the download was incomplete"); return }
            let fm = FileManager.default
            let size = (try? fm.attributesOfItem(atPath: tmp.path)[.size] as? Int) ?? nil ?? 0
            if size < 50000 || (r.size > 0 && size != r.size) { problem = L.tr("the download was incomplete"); return }
            let stage = dir.appendingPathComponent("Update")
            try? fm.removeItem(at: stage)
            try? fm.createDirectory(at: stage, withIntermediateDirectories: true)
            let zip = stage.appendingPathComponent("update.zip")
            do { try fm.moveItem(at: tmp, to: zip) } catch { problem = L.f("download failed ({0})", error.localizedDescription); return }
            // ditto keeps the bundle intact (permissions, symlinks)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-x", "-k", zip.path, stage.path]
            do { try p.run(); p.waitUntilExit() } catch { problem = L.f("download failed ({0})", error.localizedDescription); return }
            guard p.terminationStatus == 0 else { problem = L.tr("the download was incomplete"); return }
            let found = ((try? fm.contentsOfDirectory(atPath: stage.path)) ?? []).first { $0.hasSuffix(".app") }
            guard let name = found else { problem = L.tr("the download isn't a Harvest Nudge program"); return }
            let newApp = stage.appendingPathComponent(name)
            if let v = verify(newApp, r) { problem = v; return }
            app = newApp
        }.resume()
    }

    /// The unpacked bundle must be Harvest Nudge, at exactly the release's version.
    static func verify(_ app: URL, _ r: Release) -> String? {
        let plist = app.appendingPathComponent("Contents/Info.plist")
        guard let d = try? Data(contentsOf: plist),
              let info = (try? PropertyListSerialization.propertyList(from: d, options: [], format: nil)) as? [String: Any] else {
            return L.tr("the download isn't a Harvest Nudge program")
        }
        if (info["CFBundleIdentifier"] as? String) != bundleId { return L.tr("the download isn't a Harvest Nudge program") }
        let v = parseTag(info["CFBundleShortVersionString"] as? String)
        if v != r.version { return L.f("the release says {0} but the file is {1}", r.version.description, v?.description ?? "?") }
        return nil
    }

    /// Swaps the running app for the new one and restarts it once this process has quit.
    static func install(_ newApp: URL) -> Bool {
        let target = appURL.path
        let pid = ProcessInfo.processInfo.processIdentifier
        func q(_ s: String) -> String { return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        let script = """
        #!/bin/sh
        # Harvest Nudge self-update: wait for the old app to quit, swap the bundle, start the new one.
        n=0
        while kill -0 \(pid) 2>/dev/null; do sleep 0.5; n=$((n+1)); [ $n -gt 60 ] && break; done
        rm -rf \(q(target + ".old"))
        mv \(q(target)) \(q(target + ".old")) && mv \(q(newApp.path)) \(q(target)) || { mv \(q(target + ".old")) \(q(target)) 2>/dev/null; }
        xattr -dr com.apple.quarantine \(q(target)) 2>/dev/null
        rm -rf \(q(target + ".old"))
        open \(q(target)) --args --updated
        """
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("harvestnudge-update.sh")
        do {
            try script.write(to: url, atomically: true, encoding: .utf8)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = [url.path]
            try p.run()
            return true
        } catch {
            Log.error("update install", error)
            return false
        }
    }
}
