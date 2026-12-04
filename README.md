<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/banner_dark.png">
  <img alt="MyWhisper" src="docs/banner_light.png" width="640">
</picture>

### Private, local‑first dictation for macOS

Press a hotkey, speak, and your words are transcribed **on your Mac** and pasted into whatever you’re typing in — no cloud required.

[![macOS](https://img.shields.io/badge/macOS-14%2B-111111?logo=apple&logoColor=white)](#install)
[![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-Metal-0A84FF?logo=apple&logoColor=white)](#install)
[![Swift 5](https://img.shields.io/badge/Swift-5-F05138?logo=swift&logoColor=white)](#build-from-source)
[![Latest release](https://img.shields.io/github/v/release/badmintonAdmin/mywisper?color=success)](https://github.com/badmintonAdmin/mywisper/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/badmintonAdmin/mywisper/total?color=blue)](https://github.com/badmintonAdmin/mywisper/releases)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

[**Download**](#install) · [Features](#features) · [How it works](#how-it-works) · [Build from source](#build-from-source)

</div>

<p align="center">
  <img src="docs/screenshot.png" alt="MyWhisper main window" width="900">
</p>

---

## Why MyWhisper

Most dictation tools send your voice to a server. **MyWhisper runs Whisper locally** via a bundled, self‑contained [`whisper.cpp`](https://github.com/ggerganov/whisper.cpp) engine (GPU‑accelerated with Metal on Apple Silicon). Your audio never has to leave the machine. When you *want* more, you can opt into cloud transcription or AI clean‑up — but the default is private and offline.

It lives in your menu bar, fires on a global hotkey from **any** app, and pastes the result straight into the focused text field.

## Features

- 🎙️ **Global‑hotkey dictation** — press **⌥Space** (or double‑tap **Fn**) anywhere; speak; the text is pasted into the focused field. Fully customizable shortcut.
- 🔒 **Local‑first & private** — transcribe on‑device with bundled `whisper.cpp`. No account, no network needed.
- 🧠 **Several engines** — **Parakeet Ultra** (on‑device, fast and accurate, 25 languages, Apple Silicon), **Apple Speech / Apple Live** (instant, on‑device), local **Whisper**, or **Cloud** (OpenAI `gpt-4o-transcribe`). Pick per your needs.
- ⚡ **Tuned for Apple Silicon** — Metal + flash‑attention, performance‑core threading, and a `large‑v3‑turbo` model option for near‑large quality at a fraction of the latency.
- ✨ **AI post‑processing (optional)** — clean up, reformat, translate, or restyle your dictation with OpenAI models, including the latest **GPT‑5 family** (default stays the cheap‑and‑plenty `gpt‑4o‑mini`).
- 📄 **Transcribe files** — drag in audio or video (MP3, WAV, M4A, MP4, MOV…) and get a transcript; saved to history with a **File** tag.
- 🗂️ **History** — searchable log of everything you’ve transcribed, with one‑click copy.
- 🌍 **14 languages + auto‑detect** — English, Russian, Spanish, French, German, and more.
- 📖 **Custom dictionary & vocabulary** — teach it your names, jargon, and replacements.
- 🔊 **Sound library** — pick your start/finish cue, with a dedicated error sound.
- 🧩 **Native menu‑bar app** — `LSUIElement`, launch‑at‑login, optional Dock icon.

## Install

> **Apple Silicon (M1–M4)** is the recommended, fully‑tested build. The Intel build is experimental (cross‑built, not hardware‑tested).

1. Download the DMG for your Mac from the [**latest release**](https://github.com/badmintonAdmin/mywisper/releases/latest):
   - **Apple Silicon** → `MyWhisper-x.y.z-AppleSilicon.dmg`
   - **Intel** → `MyWhisper-x.y.z-Intel.dmg` *(experimental)*
2. Open the DMG and drag **MyWhisper** into **Applications**.
3. Launch it. The setup guide walks you through the two permissions macOS asks every dictation app for: **Microphone** (one click) and **Accessibility** (one switch in System Settings, needed to paste into other apps). The buttons open the right settings page, and the guide ticks each step off on its own.

Since **v1.8.0** the app is signed with an Apple Developer ID and notarized by Apple, so it opens like any other downloaded app: no “damaged” warning, no right‑click tricks, no Terminal.

> **Upgrading from “mywisper” (v1.6.5 or older)?** The app was renamed to MyWhisper in v1.7.0. On first launch it moves your settings, history and downloaded models over automatically and puts the old `mywisper.app` in the Trash. macOS sees it as a new app, so grant **Accessibility** and **Microphone** once more (and re‑enable *Launch at login* if you used it).
>
> **Upgrading from v1.7.0 or older to v1.8.0+?** The signing identity changed, so macOS may ask for Accessibility once more. If pasting stops working, remove MyWhisper from **System Settings → Privacy & Security → Accessibility** with **−** and add it again. After this one time, updates keep the permission.

## How it works

```
Hotkey (⌥Space / double‑tap Fn) → DictationManager (orchestrator)
  ├── AudioRecorder (AVAudioEngine)         → mic capture + 16 kHz mono
  ├── WhisperTranscriber (whisper.cpp CLI)  → local transcription (Metal)
  ├── SpeechTranscriber (SFSpeechRecognizer)→ on‑device alternative
  ├── Cloud / OpenAIService                 → cloud STT + AI post‑processing
  ├── RecordingOverlay (floating panel)     → visual feedback
  └── TextPaster (NSPasteboard + ⌘V)        → paste into the focused field
```

Record → stop → convert to 16 kHz mono → transcribe the full clip with Whisper → (optionally refine with AI) → paste. Whisper isn’t streaming: it processes the complete recording after you stop.

## Transcription engines

| Engine | Privacy | Speed | Quality | Needs |
|---|---|---|---|---|
| **Parakeet Ultra** (Apple Silicon) | 🟢 fully on‑device | Near‑instant (Neural Engine) | Very high, 25 languages incl. Russian | One‑time ≈600 MB download |
| **Local Whisper** | 🟢 fully on‑device | Slower | Standard (model‑dependent) | One‑time model download |
| **Apple Speech** | 🟢 on‑device | Very fast | Good | — |
| **Cloud** (gpt-4o-transcribe) | 🟡 sent to OpenAI | Fast | Top | OpenAI API key |

Whisper models from **Tiny (75 MB)** to **Large‑v3 / Large‑v3‑turbo** are downloadable in‑app.

## Privacy

- Parakeet, local Whisper and Apple Speech never send audio off the device.
- Cloud transcription and AI post‑processing are **opt‑in** and only used when you enable them and provide an OpenAI key.
- History is stored locally in `~/Library/Application Support/MyWhisper/`.

## Build from source

Requires full **Xcode** (Metal + `xcodebuild`).

```bash
# Resolve dependencies, then build & run
xcodebuild -project MyWhisper.xcodeproj -scheme MyWhisper -resolvePackageDependencies
xcodebuild -project MyWhisper.xcodeproj -scheme MyWhisper build
```

Package a distributable DMG (builds a self‑contained `whisper.cpp` and bundles it into the app):

```bash
# Apple Silicon (arm64, Metal)
bash scripts/create_dmg.sh
# Intel (x86_64, CPU)
ARCH=x86_64 bash scripts/create_dmg.sh
```

The DMG lands in `installation/Silicon/` or `installation/Intel/`.

## Tech

Swift 5 · SwiftUI + AppKit · `MenuBarExtra` · whisper.cpp (Metal) · `SFSpeechRecognizer` · OpenAI API · FluidAudio (Parakeet, Core ML) · macOS 14+. App sandbox is disabled (required for synthetic ⌘V paste via `CGEvent`).

## License

[MIT](LICENSE) © barssoft
