import AppKit

/// Opens the authenticated website in Chrome, independently of the default browser.
@MainActor enum StudyWebsite {
    static func url(origin: String, route: String) -> URL? {
        guard let base = URL(string: origin), let host = base.host, !host.isEmpty,
              base.user == nil, base.password == nil,
              base.scheme == "https" || (base.scheme == "http" && ["localhost", "127.0.0.1", "::1"].contains(host)),
              let url = URL(string: route, relativeTo: base)?.absoluteURL,
              url.host == base.host, url.scheme == base.scheme, url.port == base.port,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    static func calendarRoute(day: String, taskID: String? = nil) -> String {
        var route = URLComponents()
        route.path = "/calendar"
        route.queryItems = [.init(name: "date", value: day)]
        if let taskID { route.queryItems?.append(.init(name: "task", value: taskID)) }
        return route.string ?? "/calendar"
    }

    static func open(_ url: URL, failed: @escaping @MainActor (String) -> Void) {
        guard let chrome = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") else {
            failed("Google Chrome is unavailable. Install Chrome to open Study Tracker.")
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: chrome, configuration: .init()) { _, error in
            if error != nil {
                Task { @MainActor in failed("Couldn’t open Study Tracker in Chrome. Try again.") }
            }
        }
    }
}
