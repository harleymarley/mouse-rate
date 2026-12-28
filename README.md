<p align="center"><img src="Resources/icon.png" width="128" alt="The Mouse Rate icon, a white mouse in a yellow ring"></p>

# Mouse Rate for Mac

Mouse Rate is a free, open source Mac app from [Almost Perfect Tech](https://www.youtube.com/@AlmostPerfectReviews). It shows your mouse's real polling rate in Hz, then checks the buttons, the scroll wheel and how fast you can click. The test takes about a minute and ends with a grade.

**[Download Mouse Rate](https://github.com/harleymarley/mouse-rate/releases/latest/download/MouseRate.dmg)** for macOS 13 Ventura or newer, on Apple silicon or Intel.

![Mouse Rate after the speed step. It says 1,000 Hz, that's great, and shows where that sits between slow and overkill.](docs/speed.jpg)

## Why a website can't show it on a Mac

On a Mac, every polling rate website shows about 60 or 120, whatever mouse you have. That number is your screen's refresh rate. Your Mac receives every update the mouse sends, but it only passes the newest position to the browser once per screen refresh.

Mouse Rate reads the mouse itself, below the browser, and counts how many updates arrive each second. We measured these on one MacBook Pro in October 2026. In a browser on that Mac, the Keychron read 120.

| Mouse | Connection | Real polling rate |
| --- | --- | --- |
| Keychron M3 Mini | 2.4 GHz receiver | 1,000 Hz |
| iBUYPOWER gaming mouse | USB cable | 1,000 Hz |
| Logitech MX Master 3 | Bluetooth | 125 Hz |
| Logitech MX Master 3S for Mac | Bluetooth | 125 Hz |
| Apple Magic Mouse | Bluetooth | 66 to 67 Hz |

## Install it

1. Open the download and drag Mouse Rate into Applications.
2. Open it from there. macOS says it can't check the app, because the app has no paid Apple certificate yet. Click Done.
3. Go to System Settings > Privacy & Security, scroll down and click Open Anyway.

After that, press Start the test and move your mouse. On macOS 14 and newer the app needs no privacy permission.

## What it checks

- The polling rate, while you move the mouse in circles for a few seconds.
- The left and right buttons. If one click arrives as two, the switch inside is wearing out.
- The scroll wheel. If it jumps backwards while you roll it one way, there's dust inside or it's worn.
- How many times a second you can click.

You can save the result as a picture, copy it as a YouTube comment, or share it on the [leaderboard](https://mouse.almostperfecttech.com/#board). Cheeky mode makes the mouse talk back. There's a switch for it.

![The results screen with a grade, the speed, the buttons, the wheel and the clicks a second.](docs/result.jpg)

## What it can see, and what it sends

- It counts how many updates each mouse sends, through [Apple's framework for games](https://developer.apple.com/documentation/gamecontroller/gcmouse). macOS only passes them on while Mouse Rate is the app in front. They also say how far the mouse moved, and the app doesn't look at that part. It doesn't look at your keyboard either.
- The button and wheel checks use the ordinary mouse events in the app's own window.
- It has no network code. The [build script](scripts/build.sh) stops if any turns up, in the source or in the finished app.
- Sharing is optional and happens in your browser. The app opens the website with your numbers after the # in the address, and nothing is sent until you press Share there.

Versions before 2.1 needed Input Monitoring. If you turned it on for one of them, you can turn it off again in System Settings > Privacy & Security > Input Monitoring.

## On macOS 13

That way of counting isn't reliable on macOS 13, so there Mouse Rate reads the mouse directly, and macOS asks for Input Monitoring. Press Open the list, and turn on the switch next to Mouse Rate. The list talks about your keyboard because the same permission covers both. The app offers to move itself into Applications first, because macOS only keeps the permission for apps that live there.

If it keeps asking, select Mouse Rate in the list, remove it with the minus button, and press Open the list again. If Mouse Rate isn't in the list, click the plus button and pick it in Applications. This clears the old entry in Terminal:

```
tccutil reset ListenEvent com.almostperfecttech.mouserate
```

## How it compares

| | Mouse Rate | A website | [PollingRateTester](https://github.com/HIRBOWD/PollingRateTester) |
| --- | --- | --- | --- |
| Real polling rate on a Mac | Yes | No, it shows 60 or 120 | Yes |
| Buttons and scroll wheel | Yes | Most of them | Not listed |
| Clicks counted twice | Yes | Some of them | Not listed |
| Graphs and jitter | No | Some of them | Yes |
| Needs a privacy permission | No, on macOS 14 and newer | No | Input Monitoring, for the direct reading |
| Intel Macs | Yes | Yes | If you build it yourself |

PollingRateTester is another free, open source Mac app. We compared it by its GitHub page on December 27, 2026.

On Windows you don't need an app. [mouse.almostperfecttech.com](https://mouse.almostperfecttech.com) runs the same test in the browser, and Chrome and Edge see the real number there.

## Build it yourself

You need a Mac with the Xcode Command Line Tools (`xcode-select --install`).

```
git clone https://github.com/harleymarley/mouse-rate.git
cd mouse-rate
bash scripts/build.sh
```

That builds the app for Apple silicon and Intel, makes `build/MouseRate.dmg`, puts the app in Applications and opens it. With `INSTALL=0` in front it only makes the file. `bash scripts/test.sh` checks the measuring rules with made-up mice.

The downloads up to 1.0.3 were built by GitHub Actions. The ones since 2.0.0 were built on our own Mac with this script, because GitHub has retired the machine the old job ran on. Every download has its SHA-256 checksum next to it.

| File | What it does |
| --- | --- |
| [GameMouse.swift](Sources/GameMouse.swift) | Counts the updates, on a queue of its own so drawing can't slow it down |
| [HIDMonitor.swift](Sources/HIDMonitor.swift) | Counts them straight from the mouse, for macOS 13 |
| [Probe.swift](Sources/Probe.swift) | The rules for the speed, the clicks, the wheel and the grade |
| [Access.swift](Sources/Access.swift) | The permission for macOS 13, and moving into Applications |
| [Flow.swift](Sources/Flow.swift) | The test, screen by screen |
| [Stage.swift](Sources/Stage.swift) | The mouse on the screen and everything that moves |

## License

MIT, see [LICENSE](LICENSE). The typeface is [Gabarito](https://github.com/naipefoundry/gabarito), under the [SIL Open Font License](Resources/OFL.txt).

Mouse Rate was made for our [video about choosing a mouse for a Mac](https://youtu.be/xiBbThhUgvY). It isn't related to the older Java program called Mouse Rate.
