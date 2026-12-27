// MouseRateApp.swift
// Mouse Rate: is your mouse any good? A free test for the Mac that also shows the mouse's real polling rate.
// Free and open source, by Almost Perfect Tech.

import SwiftUI
import AppKit

@main
enum Main {
    static func main() {
        // A second, invisible copy that only answers one question and quits. See Access.swift.
        if CommandLine.arguments.contains(Access.checkFlag) { exit(Access.answer().rawValue) }
        #if TESTING
        if Harness.run() { return }
        #endif
        MouseRateApp.main()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let flow = Flow()

    func applicationDidFinishLaunching(_ note: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        // An older copy that is still open would hold on to its window and confuse System Settings.
        for other in NSRunningApplication.runningApplications(withBundleIdentifier: Access.bundleID) where other.processIdentifier != getpid() { other.terminate() }
        Home.ejectDownload()
        flow.helper = Helper(flow: flow)
        flow.stage.icon = Brand.icon
        flow.arrive()
        #if TESTING
        if Robot.start(flow) { return }
        #endif
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ note: Notification) { flow.leaving() }
}

struct MouseRateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var app

    var body: some Scene {
        Window("Mouse Rate", id: "main") {
            MainView(flow: app.flow).frame(minWidth: 940, minHeight: 620)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appInfo) {
                Button("About Mouse Rate") {
                    let credits = NSAttributedString(string: "Free and open source, by Almost Perfect Tech.\nIt has no network code, so it can’t send anything.\nBuilt \(AppConfig.built).",
                                                     attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
                    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
                    NSApp.activate(ignoringOtherApps: true)
                }
                Link("Look for a newer version", destination: URL(string: AppConfig.repoURL + "/releases/latest")!)
            }
            CommandGroup(replacing: .help) {
                Link("Mouse Rate on the web", destination: URL(string: AppConfig.siteURL + "/mouse-rate")!)
                Link("Source code", destination: URL(string: AppConfig.repoURL)!)
                Link("Report a problem", destination: URL(string: AppConfig.repoURL + "/issues")!)
            }
        }
    }
}
