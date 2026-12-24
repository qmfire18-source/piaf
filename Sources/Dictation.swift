// Long dictation: speak as long as you want, the whole text shows as you speak. Apple's speech engine of macOS 26, on this Mac: no sound leaves it.
// Before macOS 26, the bar falls back to the dictation of the keyboard.
import AVFoundation
import Speech

/// The sound on its way to the engine. It is kept until the engine is ready, so that the first words count.
@available(macOS 26.0, *)
private final class Ear: @unchecked Sendable {
    private let queue = DispatchQueue(label: "piaf.ear"); private var kept: [AVAudioPCMBuffer] = [], out: AsyncStream<AnalyzerInput>.Continuation?, to: AVAudioFormat?, converter: AVAudioConverter?
    func hear(_ b: AVAudioPCMBuffer) { queue.async { if self.out == nil { self.kept.append(b) } else { self.pass(b) } } }
    func open(_ f: AVAudioFormat, _ c: AsyncStream<AnalyzerInput>.Continuation) { queue.async { self.to = f; self.out = c; self.kept.forEach(self.pass); self.kept = [] } }
    func close() async { await withCheckedContinuation { k in queue.async { self.out?.finish(); self.kept = []; k.resume() } } }
    private func pass(_ b: AVAudioPCMBuffer) {
        guard let to else { return }
        if converter?.inputFormat != b.format { converter = AVAudioConverter(from: b.format, to: to); converter?.primeMethod = .none }  // another microphone
        guard let c = converter, let o = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * to.sampleRate / b.format.sampleRate) + 32) else { return }
        var given = false, e: NSError?
        c.convert(to: o, error: &e) { _, s in if given { s.pointee = .noDataNow; return nil }; given = true; s.pointee = .haveData; return b }
        if e == nil, o.frameLength > 0 { out?.yield(AnalyzerInput(buffer: o)) }
    }
}

@available(macOS 26.0, *)
@MainActor final class Dictation {
    static var works: Bool { SpeechTranscriber.isAvailable }  // not on every Mac
    struct Refused: Error {}  // the microphone is closed to Piaf
    private let engine = AVAudioEngine(), ear = Ear()
    private var analyzer: SpeechAnalyzer?, reader: Task<Void, Never>?, opening: Task<Void, Never>?, change: NSObjectProtocol?
    private var text = "", tail = ""  // what is certain, then what is still being heard
    private var spoken = 0, skip = 0  // words of the sentence being heard: all of them, and the ones before your correction
    private var installing = false, loud = false
    var onText: (String) -> Void = { _ in }
    var onLevel: (Float) -> Void = { _ in }
    var onInstall: () -> Void = {}  // the language has to be downloaded, once
    var onSilence: () -> Void = {}  // four seconds without any sound: the microphone is probably muted
    var onFail: (Error) -> Void = { _ in }

    /// The languages of the Mac, in order: the first one that the engine knows.
    static func locale() async -> Locale {
        let known = await SpeechTranscriber.supportedLocales
        for l in Locale.preferredLanguages.map(Locale.init(identifier:)) {
            if let m = known.first(where: { $0.identifier(.bcp47) == l.identifier(.bcp47) }) ?? known.first(where: { $0.language.languageCode == l.language.languageCode && $0.region?.identifier == l.language.languageCode?.identifier.uppercased() }) ?? known.first(where: { $0.language.languageCode == l.language.languageCode }) { return m }
        }
        return Locale(identifier: "en-US")
    }
    /// The engine takes about a second to get ready. The microphone does not wait for it.
    private func open() { opening = Task { do { try await prepare() } catch { onFail(error) } } }
    private func prepare() async throws {
        let t = SpeechTranscriber(locale: await Self.locale(), transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        if let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { installing = true; Task { try? await Task.sleep(for: .seconds(1.5)); if installing { onInstall() } }; try await r.downloadAndInstall(); installing = false }  // already there, it takes no time
        guard let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]) else { throw Headless.Failure(text: T("Dictation is not available for this language.", "La dictée n'existe pas pour cette langue.")) }
        let a = SpeechAnalyzer(modules: [t]), (stream, c) = AsyncStream<AnalyzerInput>.makeStream(); analyzer = a
        reader = Task { [weak self] in do { for try await r in t.results { self?.got(String(r.text.characters), final: r.isFinal) } } catch { self?.onFail(error) } }
        try await a.start(inputSequence: stream); ear.open(f, c)
    }
    private func got(_ s: String, final: Bool) {
        let words = s.split(separator: " "), new = skip == 0 ? s : " " + words.dropFirst(skip).joined(separator: " ")
        if final { text += new; tail = ""; skip = max(0, skip - words.count); spoken = 0 } else { tail = new; spoken = words.count }
        onText(text + tail)
    }
    /// You corrected the text by hand: what is written is yours, and only the next words are added.
    func cut() { skip = max(skip, spoken); text = ""; tail = "" }

    static var file: URL?  // a sound file instead of the microphone, for the tests
    func start() async throws {
        if let f = Self.file { Task { try? await read(f, live: true) }; return }
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Refused() }
        try listen(); open()
        // headphones plugged in or taken off: macOS stops the engine, it starts again with the new microphone
        change = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in MainActor.assumeIsolated { guard let self else { return }; do { try self.listen() } catch { self.onFail(error) } } }
        Task { [weak self] in try? await Task.sleep(for: .seconds(4)); if let self, !self.loud, self.engine.isRunning { self.onSilence() } }
    }
    private func listen() throws {
        let n = engine.inputNode, f = n.outputFormat(forBus: 0); n.removeTap(onBus: 0)
        guard f.sampleRate > 0, f.channelCount > 0 else { throw Headless.Failure(text: T("No microphone found.", "Aucun micro trouvé.")) }
        n.installTap(onBus: 0, bufferSize: 4096, format: f) { [weak self, ear] b, _ in
            if let c = b.copy() as? AVAudioPCMBuffer { ear.hear(c) }
            guard let c = b.floatChannelData?[0] else { return }
            var s: Float = 0; for i in stride(from: 0, to: Int(b.frameLength), by: 8) { s += c[i] * c[i] }
            let l = (s / max(1, Float(b.frameLength / 8))).squareRoot(); Task { @MainActor in guard let self else { return }; if l > 0.0004 { self.loud = true }; self.onLevel(min(1, l * 9)) }
        }
        engine.prepare(); try engine.start()
    }
    /// The same path with a sound file instead of the microphone, to test it. « live »: at the speed of the voice.
    func read(_ url: URL, live: Bool) async throws {
        open(); let file = try AVAudioFile(forReading: url)
        while file.framePosition < file.length {
            let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)!; try file.read(into: b); ear.hear(b)
            if live { try await Task.sleep(for: .seconds(Double(b.frameLength) / file.processingFormat.sampleRate)) }
        }
    }
    /// Stops listening, waits for the last words, gives the text. If the engine does not answer, what was heard is kept.
    func stop() async -> String {
        if let c = change { NotificationCenter.default.removeObserver(c); change = nil }
        if engine.isRunning { try? await Task.sleep(for: .milliseconds(250)); engine.inputNode.removeTap(onBus: 0); engine.stop() }  // the end of the last word
        if installing { return "" }
        let late = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { await analyzer?.cancelAndFinishNow() } }
        await opening?.value; await ear.close(); try? await analyzer?.finalizeAndFinishThroughEndOfInput(); await reader?.value; late.cancel()
        return text + tail
    }
}
