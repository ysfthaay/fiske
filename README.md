<div align="center">

# 👆 Fiske

### Custom trackpad gestures for macOS: move windows, take screenshots and control volume, brightness and video.

<p>
  <img src="https://img.shields.io/badge/macOS-14%2B-000000?logo=apple&logoColor=white" alt="macOS 14+" />
  <img src="https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white" alt="Swift" />
  <img src="https://img.shields.io/badge/Gesture%20engine-C-A8B9CC?logo=c&logoColor=black" alt="C" />
  <img src="https://img.shields.io/badge/License-MIT-green" alt="MIT License" />
</p>

<p>
  <a href="#-gestures">Gestures</a> •
  <a href="#-getting-started">Getting Started</a> •
  <a href="#-settings">Settings</a> •
  <a href="#-architecture">Architecture</a> •
  <a href="#-limitations">Limitations</a> •
  <a href="README.tr.md">Türkçe</a>
</p>

</div>

---

## ✨ Overview

**Fiske** is a small menu bar app that adds new gestures to your MacBook's trackpad. Window gestures act on the window **under the cursor**, so you don't have to click it first.

The name is Turkish for *"flick"*.

> 🇹🇷 The app's menu is in **Turkish**.

---

## 🚀 Gestures

### 🪟 Windows (3 fingers)

| Gesture | Action |
|---|---|
| Swipe left / right | Snap the window to that half of the screen |
| Swipe down | Minimize the window |
| Swipe up | Restore the last minimized window |
| Tap | Fill the desktop, tap again to go back to the previous size |

### 📸 Screenshots (3 fingers)

Rest three fingers for 0.25 seconds, then drag to select an area. Lift your fingers to capture it.

- The selection starts at the cursor
- The image is copied to the clipboard and saved in `~/Pictures/Fiske`
- To cancel, lift without dragging or add a fourth finger

### 🎚 Trackpad edges (1 finger)

| Edge | Slide | Action |
|---|---|---|
| Right | Up / down | ☀️ Brightness |
| Left | Up / down | 🔊 Volume |
| Top | Left / right | ⏩ Seek the playing video (sends arrow keys) |

The cursor is held in place while you slide along an edge.

---

## 🛠 Getting Started

### Prerequisites

- macOS 14 or later
- Xcode Command Line Tools: `xcode-select --install`

### 1️⃣ Build and install

```bash
git clone https://github.com/ysfthaay/fiske.git
cd fiske
bash build.sh
```

The script builds the app, installs it to `/Applications` and opens it.

### 2️⃣ Grant permissions

In **System Settings → Privacy & Security**, add Fiske to these lists, then quit and reopen it:

| Permission | Used for |
|---|---|
| **System & App Protection Override** | Moving windows and pressing keys. Allow control of all apps |
| **Screen & System Audio Recording** | Screenshots |

The first one is called *Device Control and Data Access* on macOS 27.0–27.2 and *Accessibility* on macOS 26 and earlier.

### 3️⃣ Free up the three-finger gestures

In **System Settings → Trackpad → More Gestures**, set these to **four fingers**:

- Swipe between full-screen applications
- Mission Control
- App Exposé

Also turn off three-finger *Look up*, three-finger *Swipe between pages* and three-finger drag.

> 💡 **A gesture is detected but nothing happens?** Rebuilding can invalidate the permissions. Remove Fiske from both lists and add it again.

---

## ⚙️ Settings

Click the hand icon in the menu bar to change:

- Swipe sensitivity
- How long to hold before a screenshot
- Edge controls on or off
- Whether a tap fills the desktop or enters full screen
- Launch at login

The first line of the menu shows the last detected gesture, which helps when something doesn't work.

To change what a gesture does, edit `handle` in `AppDelegate.swift`. Thresholds are in `gesture.h`.

---

## 🏗 Architecture

```mermaid
flowchart LR
    A[Trackpad] -->|raw finger positions| B[CGesture<br/>C state machine]
    B -->|gesture events| C[AppDelegate]
    C --> D[WindowMover<br/>Accessibility API]
    C --> E[AreaScreenshot<br/>ScreenCaptureKit]
    C --> F[EdgeControls<br/>media and arrow keys]
```

The gesture engine is plain C with no macOS dependency, so it can be tested on any machine:

```bash
cc -I Sources/CGesture/include Sources/CGesture/gesture.c Tests/gesture_test.c -lm -o /tmp/t && /tmp/t
```

### 📁 Project Structure

```
fiske/
├── build.sh                     # Build, install and open the app
├── Sources/
│   ├── CGesture/                # Turns finger positions into gestures (C)
│   └── Fiske/
│       ├── Trackpad.swift       # Reads raw touches
│       ├── AppDelegate.swift    # Menu and gesture → action mapping
│       ├── WindowMover.swift    # Snap, fill, minimize, restore
│       ├── AreaScreenshot.swift # Area selection and capture
│       └── EdgeControls.swift   # Brightness, volume, video
└── Tests/
    └── gesture_test.c           # Gesture engine tests
```

---

## ⚠️ Limitations

- Finger positions come from Apple's private `MultitouchSupport` framework. A macOS update could break it, and the app can't be distributed on the App Store.
- Only the default trackpad is read.
- Fiske needs permission to control your Mac. It contains no networking code, and you can read the source before building.

---

## 🤝 Contributing

Contributions, issues and feature requests are welcome!

## 📄 License

[MIT](LICENSE)

---

<div align="center">

Made by **[@ysfthaay](https://github.com/ysfthaay)**

⭐ If you like this project, give it a star!

</div>
