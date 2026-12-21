# App Review notes (paste into App Store Connect > App Review Information > Notes)

MyWhisper is a free menu bar dictation app. It has no account, no in-app purchases and no
ads.

HOW TO TEST
1. Launch the app. A microphone icon appears in the menu bar. The onboarding window asks
   for Microphone access.
2. Press Option+Space once to start recording. Speak, then press Option+Space again to
   stop. You can also use the menu bar icon > "Start Recording".
3. The text is transcribed on-device and COPIED TO THE CLIPBOARD. Press Cmd+V in any text
   field to paste it. This is the default.
4. Past transcriptions are in the main window > History (click any entry to copy it).

DEFAULT ENGINE: Apple Live on macOS 26+ (Apple Speech on older macOS). Both work with no download. The optional Whisper engine
downloads a 142 MB open-source model (MIT licence) from huggingface.co when the user
clicks "Download". The bundled "whisper-cli" helper is whisper.cpp (MIT). It is built from
source, signed with our certificate, sandboxed (app-sandbox + inherit), and contained
in the app bundle. It downloads or runs no other code.
The optional Parakeet engine (Apple Silicon) downloads the open Parakeet Ultra speech model
(about 600 MB, CC BY 4.0) from huggingface.co when the user clicks "Download Parakeet". It
is a Core ML model data file that runs on-device. No code is downloaded.

PERMISSIONS
- Microphone: required, to record speech.
- Input Monitoring: NOT used. Fixed in this build after the 2.4.5(v) rejection: the optional
  "double-tap Fn" and "right Option / right Command" triggers were removed from the Mac App
  Store version, and the app no longer requests Input Monitoring. All hotkeys (Option+Space,
  Escape to cancel, the AI shortcuts) use RegisterEventHotKey and need no permission.
- Accessibility: OPTIONAL, off by default. Only if the user turns on Settings > General >
  "Paste Automatically", the app asks for it (CGRequestPostEventAccess) and then sends a
  single Cmd+V keystroke after each dictation to paste the text into the focused field.
  It does not read other apps' content or UI. Without it, the text is just copied.

OPENAI (OPTIONAL, BRING YOUR OWN KEY)
"Cloud" transcription and "AI processing" are off by default. They need the user's own
OpenAI API key. Before the first request, the app shows a consent dialog that explains
that audio/text will be sent to OpenAI. The user can revoke consent in Settings > AI
Processing. The key is stored in the Keychain. No demo key is needed to review the app's
core features.

Privacy policy: https://mywhisper.cloud/privacy

Support / contact: indbarssoft@gmail.com
