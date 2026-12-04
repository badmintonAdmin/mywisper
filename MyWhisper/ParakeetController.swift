//
//  ParakeetController.swift
//  MyWhisper
//
//  UI-facing state for the Parakeet engine (Parakeet Ultra via FluidAudio).
//  Apple Silicon only: on Intel the engine is not offered and every call is a no-op.
//

import Foundation
#if arch(arm64)
import ParakeetKit
#endif

/// Not actor-isolated (DictationManager isn't either); call it from the main thread.
/// All async work hops back to the main actor before touching `state`.
final class ParakeetController: ObservableObject {
    static let shared = ParakeetController()

    enum State: Equatable {
        case notDownloaded
        case downloading(Double)   // 0...1
        case compiling             // first load after download: CoreML optimizes for this Mac
        case loading
        case ready
        case failed(String)
    }

    /// Parakeet runs only on Apple Silicon (Neural Engine); the Intel build hides it.
    nonisolated static var isSupported: Bool {
        #if arch(arm64)
        return true
        #else
        return false
        #endif
    }

    static var downloadSizeDescription: String {
        #if arch(arm64)
        return ParakeetEngine.downloadSizeDescription
        #else
        return ""
        #endif
    }

    @Published private(set) var state: State

    private init() {
        #if arch(arm64)
        state = ParakeetEngine.isDownloaded ? .loading : .notDownloaded
        #else
        state = .notDownloaded
        #endif
    }

    var isDownloaded: Bool {
        #if arch(arm64)
        return ParakeetEngine.isDownloaded
        #else
        return false
        #endif
    }

    var isBusy: Bool {
        switch state {
        case .downloading, .compiling, .loading: return true
        default: return false
        }
    }

    /// Download (if needed) and load the model into memory so the next dictation is instant.
    /// `userInitiated: false` (app launch / engine switch) only loads an already-downloaded
    /// model — it never starts a 600 MB download on its own.
    func prepare(userInitiated: Bool) {
        #if arch(arm64)
        guard userInitiated || ParakeetEngine.isDownloaded else {
            state = .notDownloaded
            return
        }
        if state == .ready || isBusy && state != .loading { return }
        state = ParakeetEngine.isDownloaded ? .loading : .downloading(0)
        Task { @MainActor in
            do {
                try await ParakeetEngine.shared.prepare { phase in
                    DispatchQueue.main.async {
                        switch phase {
                        case .downloading(let f): ParakeetController.shared.state = .downloading(f)
                        case .compiling: ParakeetController.shared.state = .compiling
                        }
                    }
                }
                state = .ready
            } catch {
                DebugLog.log("Parakeet prepare failed: \(error)")
                state = .failed(error.localizedDescription)
            }
        }
        #endif
    }

    /// Transcribe a finished recording. Completion is called on the main thread.
    func transcribe(fileURL: URL, languageCode: String?, completion: @escaping (Result<String, Error>) -> Void) {
        #if arch(arm64)
        Task { @MainActor in
            do {
                let text = try await ParakeetEngine.shared.transcribe(fileURL: fileURL, languageCode: languageCode)
                state = .ready
                completion(.success(text))
            } catch {
                completion(.failure(error))
            }
        }
        #else
        completion(.failure(NSError(domain: "MyWhisper", code: 1,
                                    userInfo: [NSLocalizedDescriptionKey: "Parakeet requires Apple Silicon"])))
        #endif
    }

    func deleteModel() {
        #if arch(arm64)
        Task { @MainActor in
            try? await ParakeetEngine.shared.deleteModel()
            state = .notDownloaded
        }
        #endif
    }
}
