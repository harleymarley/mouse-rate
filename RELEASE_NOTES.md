This version fixes the permission step on macOS 27.3. Apple no longer lets you drag an app into the privacy lists, so the icon that 2.0.0 showed under the list did nothing there. Mouse Rate now adds itself to the list, and you only turn on its switch.

If 2.0.0 already works for you, you don't need this update.

**What's new since version 1**

- It has the look of [mouse.almostperfecttech.com](https://mouse.almostperfecttech.com) and shows one step at a time. The mouse on the screen copies your hand and shows you the next move.
- It moves itself into Applications and replaces an older copy. In version 1 you could turn on Input Monitoring and still be asked for it, because macOS had given it to the older copy.
- The results are a grade and four boxes. You can save them as a picture, copy them as a YouTube comment or share them on the leaderboard.

**How to install it**

1. Open the download and drag Mouse Rate into Applications.
2. Open it from there. macOS says it can't check the app, because the app has no paid Apple certificate yet. Click Done.
3. Go to System Settings > Privacy & Security, scroll down and click Open Anyway.
4. Press Start the test, then Open the list, and turn on the switch next to Mouse Rate. If macOS asks about keystrokes first, click Open System Settings. The same permission covers keyboards.

If you had an earlier version, macOS asks for Input Monitoring once more, because it treats every new version as a new app.

It works on macOS 13 and newer, on Apple silicon and Intel. It has no network code. This version was built on our own Mac with `scripts/build.sh`, because GitHub has retired the machine that built the earlier ones. The SHA-256 checksum is attached.
