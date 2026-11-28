import Foundation

/// Reconcile local desktop turns even if a hook was missed, including on app launch.
actor CodexTurns {
    struct Event: Sendable { let id: String; let action: String; let date: Date }
    private let root: URL
    private var files: Set<URL> = []
    private var offsets: [URL: Int] = [:]
    private var nextDiscovery = Date.distantPast
    private let formatter = ISO8601DateFormatter()

    init(root: URL? = nil) {
        let home = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        self.root = root ?? home.appendingPathComponent("sessions")
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    }

    func changes(now: Date = Date()) -> [Event] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let recent = now.addingTimeInterval(-86400)
        // Revisit older date folders as Codex can resume an old chat at any time.
        if now >= nextDiscovery {
            nextDiscovery = now.addingTimeInterval(45)
            if let all = fm.enumerator(at: root, includingPropertiesForKeys: keys) {
                files = Set(all.compactMap { value in
                    guard let url = value as? URL, url.pathExtension == "jsonl",
                          (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast > recent else { return nil }
                    return url
                })
            }
        }
        let today = DateFormatter()
        today.locale = Locale(identifier: "en_US_POSIX")
        today.dateFormat = "yyyy/MM/dd"
        let folder = root.appendingPathComponent(today.string(from: now))
        if let urls = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys) {
            files.formUnion(urls.filter { $0.pathExtension == "jsonl" })
        }
        var changes: [Event] = []
        for url in files {
            guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size != offsets[url],
                  let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { continue }
            let old = offsets[url]
            let start = old.map { $0 <= data.count ? $0 : 0 } ?? 0
            let id = String(url.deletingPathExtension().lastPathComponent.suffix(36))
            guard UUID(uuidString: id) != nil else { continue }
            var cursor = start
            var batch: [Event] = []
            while cursor < data.count, let newline = data[cursor...].firstIndex(of: 10) {
                let line = data[cursor..<newline]
                cursor = newline + 1
                guard line.range(of: Data(#""type":"event_msg","payload":{"type":""#.utf8)) != nil,
                      ["task_started","task_complete","turn_aborted"].contains(where: { line.range(of: Data(("\"payload\":{\"type\":\"" + $0 + "\"").utf8)) != nil }),
                      let raw = try? JSONSerialization.jsonObject(with: line) as? [String:Any],
                      let payload = raw["payload"] as? [String:Any], let type = payload["type"] as? String,
                      let time = raw["timestamp"] as? String, let date = formatter.date(from: time) else { continue }
                batch.append(Event(id: id, action: type == "task_started" ? "start" : type == "task_complete" ? "stop" : "cancel", date: date))
            }
            offsets[url] = cursor
            if old == nil {
                if let last = batch.last, last.action == "start", last.date >= recent { changes.append(last) }
            } else { changes += batch }
        }
        return changes.sorted { $0.date < $1.date }
    }
}
