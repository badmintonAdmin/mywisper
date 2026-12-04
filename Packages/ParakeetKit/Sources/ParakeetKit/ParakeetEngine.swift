import Foundation
import FluidAudio

/// Local speech recognition with Parakeet Ultra, a post-trained NVIDIA Parakeet TDT 0.6B v3 (25 European languages,
/// including Russian, German and English) running on the Apple Neural Engine via FluidAudio.
///
/// Batch, not streaming: the app hands over the finished recording. Parakeet is fast enough
/// (~100x real time on Apple Silicon) that a typical dictation comes back in a fraction of a
/// second once the models are loaded — so `prepare()` should be called ahead of time (app
/// launch / engine switch) to keep the first dictation instant.
public actor ParakeetEngine {
    public static let shared = ParakeetEngine()

    /// Parakeet Ultra (moondream, CC-BY-4.0): post-training of NVIDIA parakeet-tdt-0.6b-v3 —
    /// same 25 languages and speed, lower WER everywhere (Russian FLEURS 5.9% → 5.2%).
    static let version: AsrModelVersion = .ultra

    /// Approximate one-time download, for UI copy.
    public static let downloadSizeDescription = "≈600 MB"

    public enum Phase: Sendable, Equatable {
        case downloading(Double)   // 0...1
        case compiling             // first load: CoreML compiles the models for this Mac
    }

    public enum EngineError: LocalizedError {
        case notLoaded
        public var errorDescription: String? { "Parakeet model is not loaded" }
    }

    private var manager: AsrManager?
    private var loadTask: Task<AsrManager, Error>?

    /// True when the model files are fully on disk (an interrupted download doesn't count).
    public nonisolated static var isDownloaded: Bool {
        AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: version), version: version)
    }

    /// True once the models are loaded in memory and a transcription won't wait on loading.
    public var isReady: Bool { manager != nil }

    /// Download (if needed) and load the models. Safe to call repeatedly and concurrently:
    /// all callers share one load.
    public func prepare(progress: (@Sendable (Phase) -> Void)? = nil) async throws {
        if manager != nil { return }
        if let running = loadTask {
            _ = try await running.value
            return
        }
        let task = Task { () throws -> AsrManager in
            let models = try await AsrModels.downloadAndLoad(
                version: Self.version,
                progressHandler: { p in
                    switch p.phase {
                    case .compiling: progress?(.compiling)
                    default: progress?(.downloading(p.fractionCompleted))
                    }
                })
            let asr = AsrManager(config: .default)
            try await asr.loadModels(models)
            return asr
        }
        loadTask = task
        do {
            manager = try await task.value
            loadTask = nil
        } catch {
            loadTask = nil
            throw error
        }
    }

    /// Transcribe an audio file (any format AVFoundation reads; resampled internally).
    /// - Parameter languageCode: e.g. "ru-RU" / "en". A hint that keeps the decoder in the
    ///   right script; `nil` (or an unsupported code) lets Parakeet detect the language.
    public func transcribe(fileURL: URL, languageCode: String?) async throws -> String {
        try await prepare()
        guard let asr = manager else { throw EngineError.notLoaded }
        var state = try TdtDecoderState()
        let language = languageCode.flatMap { Language(rawValue: String($0.prefix(2)).lowercased()) }
        let result = try await asr.transcribe(fileURL, decoderState: &state, language: language)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Delete the downloaded model files and unload (frees ~600 MB).
    public func deleteModel() throws {
        manager = nil
        let dir = AsrModels.defaultCacheDirectory(for: Self.version)
        if FileManager.default.fileExists(atPath: dir.path) {
            try FileManager.default.removeItem(at: dir)
        }
    }
}
