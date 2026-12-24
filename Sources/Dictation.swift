// Long dictation: speak as long as you want, the whole text shows as you speak. Apple's speech engine of macOS 26, on this Mac: no sound leaves it.
// Before macOS 26, the bar falls back to the dictation of the keyboard.
import AVFoundation
import Speech

@available(macOS 26.0, *)
final class Dictation {
    static var works: Bool { SpeechTranscriber.isAvailable }  // not on every Mac
    private let engine = AVAudioEngine()
    private var analyzer: SpeechAnalyzer?, input: AsyncStream<AnalyzerInput>.Continuation?, reader: Task<Void, Error>?
    private(set) var text = ""  // what is certain
    var onText: @MainActor (String) -> Void = { _ in }  // certain, then what is still being heard
    var onLevel: @MainActor (Float) -> Void = { _ in }
    var onInstall: @MainActor () -> Void = {}  // the language has to be downloaded, once

    /// The languages of the Mac, in order: the first one that the engine knows.
    static func locale() async -> Locale {
        let known = await SpeechTranscriber.supportedLocales
        for l in Locale.preferredLanguages.map(Locale.init(identifier:)) {
            if let m = known.first(where: { $0.identifier(.bcp47) == l.identifier(.bcp47) }) ?? known.first(where: { $0.language.languageCode == l.language.languageCode && $0.region?.identifier == l.language.languageCode?.identifier.uppercased() }) ?? known.first(where: { $0.language.languageCode == l.language.languageCode }) { return m }
        }
        return Locale(identifier: "en-US")
    }
    private func prepare() async throws -> AVAudioFormat {
        let t = SpeechTranscriber(locale: await Self.locale(), transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { await onInstall(); try await r.downloadAndInstall() }
        guard let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw Headless.Failure(text: T("Dictation is not available for this language.", "La dictée n'existe pas pour cette langue.")) }
        let a = SpeechAnalyzer(modules: [t]), (stream, c) = AsyncStream<AnalyzerInput>.makeStream(); analyzer = a; input = c
        reader = Task { [weak self] in
            for try await r in t.results {
                guard let self else { return }
                let s = String(r.text.characters); if r.isFinal { self.text += s }
                await self.onText(r.isFinal ? self.text : self.text + s)
            }
        }
        try await a.start(inputSequence: stream); return f
    }
    private func converter(_ from: AVAudioFormat, _ to: AVAudioFormat) -> (AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let c = AVAudioConverter(from: from, to: to); c?.primeMethod = .none
        return { b in
            guard let c, let o = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * to.sampleRate / from.sampleRate) + 32) else { return nil }
            var given = false, e: NSError?
            c.convert(to: o, error: &e) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }
            return e == nil && o.frameLength > 0 ? o : nil
        }
    }
    func start() async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Headless.Failure(text: T("Allow the microphone for Piaf in System Settings, Privacy.", "Autorise le micro pour Piaf dans Réglages Système, Confidentialité.")) }
        let f = try await prepare(), n = engine.inputNode, from = n.outputFormat(forBus: 0), convert = converter(from, f)
        n.installTap(onBus: 0, bufferSize: 4096, format: from) { [weak self] b, _ in
            guard let self else { return }
            if let c = b.floatChannelData?[0] { var s: Float = 0; for i in stride(from: 0, to: Int(b.frameLength), by: 8) { s += c[i] * c[i] }; let l = min(1, (s / max(1, Float(b.frameLength / 8))).squareRoot() * 9); Task { await self.onLevel(l) } }
            if let o = convert(b) { self.input?.yield(AnalyzerInput(buffer: o)) }
        }
        engine.prepare(); try engine.start()
    }
    /// The same path with a sound file instead of the microphone, to test it.
    func read(_ url: URL) async throws {
        let f = try await prepare(), file = try AVAudioFile(forReading: url), convert = converter(file.processingFormat, f)
        while file.framePosition < file.length { let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!; try file.read(into: b); if let o = convert(b) { input?.yield(AnalyzerInput(buffer: o)) } }
    }
    /// Stops listening, waits for the last words, gives the whole text.
    func stop() async -> String {
        if engine.isRunning { engine.inputNode.removeTap(onBus: 0); engine.stop() }
        input?.finish(); try? await analyzer?.finalizeAndFinishThroughEndOfInput(); _ = try? await reader?.value
        return text
    }
}
