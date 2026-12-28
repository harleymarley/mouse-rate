// Access.swift
// Input Monitoring, and living in Applications, which that permission depends on.
//
// Since 2.1 almost nobody sees this part, because GameMouse.swift counts without a permission. It's for macOS 13, and for
// a Mac where nothing arrives that way.
//
// Mouse Rate isn't signed with a paid Apple certificate yet, so macOS ties the permission to one exact build of the
// app. Three things used to go wrong, and all of them looked like "I turned it on and it still asks":
//
//   1. An entry from an earlier version stays in the list, switched on, but it doesn't count for the new version.
//      So before anyone is sent to the list, Mouse Rate removes its own old entry (only its own, by bundle ID).
//   2. With an old copy in Applications and a new one running from the download window, macOS can give the permission
//      to the old copy. So Mouse Rate moves itself into Applications first and replaces the old one.
//   3. macOS answers "is it allowed?" once per process and then repeats that answer. So while it waits, Mouse Rate
//      asks from a fresh process (this same app, started with --check-access, which only asks and quits).
//
// Mouse Rate gets into the list by asking macOS for the permission. Nobody has to drag it there. Since macOS 27.3 the
// privacy lists don't take a dragged app anymore.

import AppKit
import Security
import IOKit.hid

enum Access {
    enum Answer: Int32 { case granted = 0, denied = 1, unknown = 2 }

    static let bundleID = Bundle.main.bundleIdentifier ?? "com.almostperfecttech.mouserate"

    /// What macOS says to this process. It never changes while the app is open.
    static func answer() -> Answer {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: return .granted
        case kIOHIDAccessTypeDenied: return .denied
        default: return .unknown
        }
    }

    static let checkFlag = "--check-access"

    /// What macOS says right now. Takes about a tenth of a second, so call it off the main thread.
    static func freshAnswer() -> Answer {
        guard let me = Bundle.main.executableURL, let code = run(me, [checkFlag]) else { return .unknown }
        return Answer(rawValue: code) ?? .unknown
    }

    /// Removes Mouse Rate's own entry with Apple's tccutil. The bundle ID is always passed, so no other app is touched.
    static func forget() {
        _ = run(URL(fileURLWithPath: "/usr/bin/tccutil"), ["reset", "ListenEvent", bundleID])
    }

    /// Asks macOS for the permission. macOS puts this copy into its list with the switch off. Some versions also show a
    /// question of their own, with a button to System Settings. macOS 27.3.1 doesn't. Call it off the main thread.
    static func ask() {
        #if TESTING
        if UserDefaults.standard.bool(forKey: "robotQuiet") { return }
        #endif
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    static func openList() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") { NSWorkspace.shared.open(url) }
    }

    private static func run(_ tool: URL, _ arguments: [String]) -> Int32? {
        let p = Process()
        p.executableURL = tool
        p.arguments = arguments
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        p.waitUntilExit()
        return p.terminationStatus
    }

    // MARK: coming back to where we were

    private static let resumeKey = "resume", resumeAtKey = "resumeAt"

    /// Remembers which screen to show if the app is opened again within a few minutes.
    static func resume(at screen: Screen?) {
        let d = UserDefaults.standard
        d.set(screen?.rawValue, forKey: resumeKey)
        d.set(Date(), forKey: resumeAtKey)
        d.synchronize()
    }

    static func takeResume() -> Screen? {
        let d = UserDefaults.standard
        defer { d.removeObject(forKey: resumeKey); d.removeObject(forKey: resumeAtKey) }
        guard let s = d.string(forKey: resumeKey), let at = d.object(forKey: resumeAtKey) as? Date, abs(at.timeIntervalSinceNow) < 600 else { return nil }
        return Screen(rawValue: s)
    }

    /// Opens a copy of the app and quits this one.
    static func reopen(_ app: URL = Bundle.main.bundleURL, failed: @escaping () -> Void = {}) {
        let c = NSWorkspace.OpenConfiguration()
        c.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: app, configuration: c) { _, error in
            DispatchQueue.main.async { if error == nil { NSApp.terminate(nil) } else { failed() } }
        }
    }
}

// MARK: - living in Applications

enum Home {
    static let applications = URL(fileURLWithPath: "/Applications", isDirectory: true)
    static let personal = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)

    static var here: URL { Bundle.main.bundleURL }
    static var installed: Bool { isHome(here.path) }

    static func isHome(_ path: String) -> Bool { path.hasPrefix(applications.path + "/") || path.hasPrefix(personal.path + "/") }

    /// The copy that is already in Applications, if it's a different one.
    static var older: URL? {
        [applications, personal].map { $0.appendingPathComponent(here.lastPathComponent) }.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    enum Trouble: Error { case cannotCopy(String) }

    /// Copies this app into Applications, in place of an older copy, and returns where it is. Call it off the main thread.
    static func moveIn() throws -> URL {
        let fm = FileManager.default, name = here.lastPathComponent
        var last = "Applications can’t be changed on this Mac."
        for folder in [applications, personal] {
            do {
                if folder == personal { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
                guard fm.isWritableFile(atPath: folder.path) else { continue }
                let place = folder.appendingPathComponent(name)
                let desk = try fm.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: place, create: true)
                defer { try? fm.removeItem(at: desk) }
                let copy = desk.appendingPathComponent(name)
                try fm.copyItem(at: here, to: copy)
                clearDownloadMark(copy)
                if fm.fileExists(atPath: place.path) { _ = try fm.replaceItemAt(place, withItemAt: copy) } else { try fm.moveItem(at: copy, to: place) }
                LSRegisterURL(place as CFURL, true)
                return place
            } catch { last = error.localizedDescription }
        }
        throw Trouble.cannotCopy(last)
    }

    /// You already told macOS to open this app. Without this, it would ask you all over again for the copy.
    private static func clearDownloadMark(_ app: URL) {
        var files = [app.path]
        if let all = FileManager.default.enumerator(atPath: app.path) { for case let f as String in all { files.append(app.path + "/" + f) } }
        for f in files { removexattr(f, "com.apple.quarantine", XATTR_NOFOLLOW) }
    }

    /// Ejects the download window this app came in, if it's still open.
    static func ejectDownload() {
        guard installed else { return }
        for v in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: [.volumeIsReadOnlyKey], options: .skipHiddenVolumes) ?? [] where v.path.hasPrefix("/Volumes/") {
            let inside = v.appendingPathComponent(here.lastPathComponent)
            guard (try? v.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true,
                  Bundle(url: inside)?.bundleIdentifier == Access.bundleID else { continue }
            DispatchQueue.global(qos: .utility).async { try? NSWorkspace.shared.unmountAndEjectDevice(at: v) }
        }
    }

    /// Other copies of Mouse Rate that macOS knows about and could mix up with this one. Copies of this very build don't matter.
    static func strays() -> [URL] {
        let mine = signature(here)
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: Access.bundleID).filter {
            $0.resolvingSymlinksInPath().path != here.resolvingSymlinksInPath().path && !$0.path.contains("/.Trash/") && !$0.path.contains("/AppTranslocation/")
                && FileManager.default.fileExists(atPath: $0.path) && signature($0) != mine
        }
    }

    /// The hash in the app's code signature, which is what macOS ties the permission to.
    static func signature(_ app: URL) -> Data? {
        var code: SecStaticCode?, info: CFDictionary?
        guard SecStaticCodeCreateWithPath(app as CFURL, SecCSFlags(), &code) == errSecSuccess, let c = code,
              SecCodeCopySigningInformation(c, SecCSFlags(), &info) == errSecSuccess else { return nil }
        return (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
    }
}
