import Foundation
import IslandCore

struct SleepOverrideService: Sendable {
    static let directory = "/Library/Application Support/WaitaSecondIsland-KeepAwake"
    static let label = "com.waitasecond.island.keep-awake"
    static let installedHelper = directory + "/island-keep-awake"
    static let plistPath = "/Library/LaunchDaemons/" + label + ".plist"

    enum Failure: Error { case unavailable, operation }

    static var bundledHelper: URL {
        Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("island-keep-awake")
    }

    func status() async throws -> SleepOverrideRecord? {
        let helper = Self.bundledHelper
        // Development and previews may run before the companion executable is built.
        guard FileManager.default.isExecutableFile(atPath: helper.path) else {
            throw Failure.unavailable
        }
        let data = try await Self.execute(helper, arguments: ["status"])
        return try JSONDecoder().decode(SleepOverrideRecord?.self, from: data)
    }

    func change(seconds: Int?, stop: Bool = false) async throws {
        let helper = Self.bundledHelper
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw Failure.unavailable }
        let script = try Self.installer(source: helper.path, seconds: seconds, stop: stop)
        let appleScript = "do shell script \(Self.appleScriptLiteral(script)) with administrator privileges"
        _ = try await Self.execute(URL(fileURLWithPath: "/usr/bin/osascript"), arguments: ["-e", appleScript])
    }

    /// Fixed commands and validated integers only. No shell evaluation of journal contents.
    static func installer(source: String, seconds: Int?, stop: Bool) throws -> String {
        if let seconds, !(1...7_200).contains(seconds) { throw Failure.operation }
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [installedHelper, "recover"],
            "RunAtLoad": true,
            "StartInterval": 5,
            "ProcessType": "Background"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        let operation = stop ? "stop" : "start \(seconds ?? 0)"
        return """
        set -eu
        umask 077
        d=\(shellQuote(directory))
        h=\(shellQuote(installedHelper))
        p=\(shellQuote(plistPath))
        [ ! -L "$d" ]
        if [ ! -e "$d" ]; then /bin/mkdir "$d"; /usr/sbin/chown root:wheel "$d"; /bin/chmod 755 "$d"; fi
        [ -d "$d" ]
        [ "$(/usr/bin/stat -f '%u:%Lp' "$d")" = '0:755' ]
        [ ! -L "$h" ]
        [ ! -d "$h" ]
        [ ! -L "$p" ]
        [ ! -d "$p" ]
        t=$(/usr/bin/mktemp "$d/helper.XXXXXX")
        q=$(/usr/bin/mktemp /Library/LaunchDaemons/com.waitasecond.keep-awake.XXXXXX)
        trap '/bin/rm -f "$t" "$q"' EXIT
        /bin/cp \(shellQuote(source)) "$t"
        /usr/sbin/chown root:wheel "$t"
        /bin/chmod 755 "$t"
        /bin/mv -f "$t" "$h"
        /usr/bin/printf '%s' '\(data.base64EncodedString())' | /usr/bin/base64 -D > "$q"
        /usr/sbin/chown root:wheel "$q"
        /bin/chmod 644 "$q"
        /bin/mv -f "$q" "$p"
        /bin/launchctl print system/\(label) >/dev/null 2>&1 || /bin/launchctl bootstrap system "$p"
        /bin/launchctl print system/\(label) >/dev/null
        "$h" \(operation)
        """
    }

    static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    static func appleScriptLiteral(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    private static func execute(_ url: URL, arguments: [String]) async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            let output = Pipe()
            process.executableURL = url
            process.arguments = arguments
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { throw Failure.operation }
            return data
        }.value
    }
}
