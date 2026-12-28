// AppConfig.swift
// build.sh rewrites the values below at build time. The defaults are used for local builds.

enum AppConfig {
    static let version = "2.1.0"
    static let repoURL = "https://github.com/harleymarley/mouse-rate"
    static let siteURL = "https://mouse.almostperfecttech.com"
    /// Where "Copy for YouTube" sends people: the Almost Perfect Mac mouse video.
    static let videoURL = "https://youtu.be/xiBbThhUgvY"
    /// The tip jar, a Buy Me a Coffee page.
    static let coffeeURL = "https://buymeacoffee.com/almostperfecttech"
    static let channelURL = "https://www.youtube.com/@AlmostPerfectReviews"
    /// When this copy was built. The About window shows it.
    static let built = "dev build"
}
