# QR Studio — Offline-First Flutter QR Toolkit & Puzzle Game

A fast, clean, and 100% offline-first mobile utility app built with **Flutter (Material 3)**. Designed with zero ads, zero trackers, no unnecessary storage permissions, and smooth performance even on budget Android devices.

---

## App Preview

| Home | Smart Scanner | QR Generator | Path Flow Game |
| :---: | :---: | :---: | :---: |
| <img src="screenshots/home.jpeg" width="200"/> | <img src="screenshots/scanner.jpeg" width="200"/> | <img src="screenshots/generator.jpeg" width="200"/> | <img src="screenshots/game.jpeg" width="200"/> |

---

## Key Features & Engineering Highlights

### 1. Smart QR Scanner (`mobile_scanner` + Custom Parsers)
- **Camera & Gallery Scanning:** Uses Android's modern **Photo Picker** (`useAndroidPhotoPicker = true`) so users can scan images from Gallery without granting full storage permissions.
- **Custom vCard 3.0 & Wi-Fi Parsers:** Parses raw QR strings with an escape-safe tokenizer (`_splitUnescaped`) to handle special characters (`;`, `:`, `\`) reliably, rendering structured Contact and Wi-Fi cards with one-tap Call, Email, Copy, and Password toggle actions.
- **Custom Scanner Overlay:** Built with `CustomPainter` (`PathOperation.difference`) for a GPU-friendly translucent frame, paired with an animated laser line and double-detection protection.

### 2. Real-Time QR Generator & Native Android Save
- **3 Generation Modes:** Supports **Text / URL**, **Wi-Fi** (WPA/WPA2, WEP, Open, Hidden), and **vCard 3.0 Contacts** with live real-time preview.
- **Custom Styling:** High-contrast dark color presets and Square/Dots module styles with Medium (`M`) error correction and gapless rendering.
- **3x HD PNG Export via Custom `MethodChannel`:** Captures the QR widget at `pixelRatio: 3.0` using `RepaintBoundary` and saves directly to the Android Gallery through a custom native `MethodChannel` (`com.qrstudio/gallery`) — avoiding bloated third-party gallery plugins.

### 3. Offline History Engine
- **Local JSON Persistence:** Built on `SharedPreferences` with JSON serialization, a 100-item storage cap, automatic consecutive duplicate merging, and `All / Scanned / Generated` filtering.
- **Interactive Details Sheet:** Powered by `StatefulBuilder` for in-sheet password visibility toggling, copy feedback, and one-tap link launching.

### 4. Built-in Procedural Puzzle Game ("Path Flow")
- **No Game Engine Required:** Rendered entirely on a custom `Canvas` (`CustomPainter`) using double-stroke neon glow lines (zero expensive GPU blur).
- **100% Solvable Level Generator:** Generates unique full-grid Hamiltonian paths dynamically (`4x4` → `5x5` → `6x6`) using **DFS Backtracking + Warnsdorff's Heuristic**, with Manhattan-distance touch validation, smart undo/backtracking, and a live hint system.

### 5. Performance Optimization
- **GPU-Cached Navigation:** Uses a custom `PageRouteBuilder` (`fastRoute`) combining `RepaintBoundary` and `SlideTransition` for fast, low-jank transitions on older Android GPUs.

---

## Tech Stack

- **Framework:** Flutter & Dart (Material 3)
- **Architecture:** Offline-first client-side architecture (UI Layer + Business Logic + Local Persistence)
- **Packages:** `mobile_scanner`, `qr_flutter`, `image_picker`, `shared_preferences`, `url_launcher`, `path_provider`, `share_plus`
- **Native Integration:** Android `MethodChannel` for direct Gallery image saving

---

## Getting Started

```bash
git clone https://github.com/zubayer14730/qr_studio_app.git
cd qr_studio_app
flutter pub get
flutter run
```
---
## Available for Freelance Flutter Projects

I build fast, clean, offline-ready Flutter apps and MVPs for startups and businesses. If you need a custom utility app, business tool, or polished mobile UI, let's connect:

- **LinkedIn:** [linkedin.com/in/zubayer30](https://www.linkedin.com/in/zubayer30/)
- **X (Twitter):** [x.com/Zubayerme](https://x.com/Zubayerme)
- **GitHub:** [github.com/zubayer14730](https://github.com/zubayer14730)