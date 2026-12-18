import Foundation
import AVFoundation
import QuartzCore

/// AVAudioEngine -> AVAudioSourceNode(ClickRenderer) -> main mixer.
/// The engine only exists while running, so the app can suspend when stopped.
@MainActor
final class AudioEngine: MetronomeEngine {
    private(set) var isRunning = false
    var onStop: ((EngineStopReason) -> Void)?

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var parameterBox: ParameterBox?
    private var queue: BeatEventQueue?
    private let latency = AtomicDouble()
    private var lastBeat: BeatEvent?
    private var lastParameters: EngineParameters?
    private var cachedSamples: (rate: Double, pair: ClickSamples.Pair)?
    private var observers: [NSObjectProtocol] = []
    /// A configuration-change handler is scheduled for the next main-queue turn.
    private var configChangePending = false
    /// Bumped by `teardownEngine()` so a scheduled handler for a torn-down engine is dropped.
    private var engineEpoch = 0
    /// Whether the output was a private or external port when the engine last started.
    private var outputWasExternal = false

    init() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        // iOS 27 replaced the interruption notification with "did become inactive".
        observers.append(center.addObserver(forName: AVAudioSession.didBecomeInactiveNotification,
                                            object: session, queue: .main) { [weak self] note in
            // Our own setActive(false) posts this too (possibly late, after a quick restart).
            // With a context, only a system deactivation is an interruption.
            let context = note.userInfo?[AVAudioSession.deactivationContextKey] as? AVAudioSession.DeactivationContext
            let source = context?.source
            MainActor.assumeIsolated {
                if source == .app { return }
                self?.systemStop(.interruption)
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                            object: session, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated { self?.handleRouteChange(reasonRaw: raw) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: session, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleMediaServicesReset() }
        })
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange,
                                            object: nil, queue: .main) { [weak self] note in
            let sender = note.object.map { ObjectIdentifier($0 as AnyObject) }
            MainActor.assumeIsolated { self?.configurationChanged(from: sender) }
        })
    }

    // MARK: MetronomeEngine

    func start(with parameters: EngineParameters) throws {
        if isRunning {
            update(parameters)
            return
        }
        lastParameters = parameters
        try activateSession()
        do {
            try buildAndStart(parameters)
        } catch {
            teardownEngine()
            deactivateSession()
            throw error
        }
        isRunning = true
        outputWasExternal = Self.currentOutputIsExternal()
    }

    func stop() {
        guard isRunning || engine != nil else { return }
        isRunning = false
        teardownEngine()
        deactivateSession()
    }

    func update(_ parameters: EngineParameters) {
        lastParameters = parameters
        parameterBox?.write(parameters)
    }

    func currentBeat(at now: TimeInterval) -> BeatEvent? {
        guard isRunning, let queue else { return nil }
        while let next = queue.peek(), next.hostTime <= now {
            lastBeat = queue.pop()
        }
        return lastBeat
    }

    // MARK: Session and graph

    private func activateSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func buildAndStart(_ parameters: EngineParameters) throws {
        let session = AVAudioSession.sharedInstance()
        let engine = AVAudioEngine()
        var rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if rate <= 0 { rate = session.sampleRate }
        if rate <= 0 { rate = 48_000 }

        let pair: ClickSamples.Pair
        if let cached = cachedSamples, cached.rate == rate {
            pair = cached.pair
        } else {
            pair = try ClickSamples.load(sampleRate: rate)
            cachedSamples = (rate, pair)
        }
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                         channels: 1, interleaved: false) else {
            throw ClickSamples.LoadError.conversionFailed
        }

        let box = ParameterBox(parameters)
        let events = BeatEventQueue()
        latency.value = session.outputLatency
        let renderer = ClickRenderer(sampleRate: rate, normal: pair.normal, accent: pair.accent,
                                     parameters: box, events: events)
        let node = AVAudioSourceNode(format: format,
                                     renderBlock: Self.makeRenderBlock(renderer: renderer, latency: latency))
        engine.attach(node)
        try engine.connectNode(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try engine.start()

        self.engine = engine
        sourceNode = node
        parameterBox = box
        queue = events
        lastBeat = nil
    }

    private func teardownEngine() {
        configChangePending = false
        engineEpoch &+= 1
        if let engine {
            engine.stop()
            if let sourceNode { engine.detach(sourceNode) }
        }
        engine = nil
        sourceNode = nil
        parameterBox = nil
        queue = nil
        lastBeat = nil
    }

    /// Built in a nonisolated context so the closure is not MainActor-bound.
    nonisolated private static func makeRenderBlock(renderer: ClickRenderer,
                                                    latency: AtomicDouble) -> AVAudioSourceNodeRenderBlock {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        let toSeconds = Double(base.numer) / Double(base.denom) / 1_000_000_000.0
        return { _, timestamp, frameCount, audioBufferList in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard let first = buffers.first, let data = first.mData else { return noErr }
            let out = data.assumingMemoryBound(to: Float.self)
            let ts = timestamp.pointee
            let host = ts.mFlags.contains(.hostTimeValid) ? ts.mHostTime : mach_absolute_time()
            renderer.render(into: out, frames: Int(frameCount),
                            hostTime: Double(host) * toSeconds,
                            outputLatency: latency.value)
            var i = 1
            while i < buffers.count {
                if let other = buffers[i].mData {
                    memcpy(other, data, Int(frameCount) * MemoryLayout<Float>.size)
                }
                i += 1
            }
            return noErr
        }
    }

    // MARK: Notifications

    private func systemStop(_ reason: EngineStopReason) {
        guard isRunning else { return }
        stop()
        onStop?(reason)
    }

    private func handleRouteChange(reasonRaw: UInt?) {
        guard isRunning else { return }
        latency.value = AVAudioSession.sharedInstance().outputLatency
        if let reasonRaw, AVAudioSession.RouteChangeReason(rawValue: reasonRaw) == .oldDeviceUnavailable {
            systemStop(.routeChange)
            return
        }
        // Headphones connected without a rebuild would leave this stale, and unplugging them
        // would then rebuild onto the speaker instead of stopping.
        outputWasExternal = Self.currentOutputIsExternal()
    }

    private func handleMediaServicesReset() {
        guard isRunning else { return }
        rebuild()
    }

    /// Notices for engines other than the current one are stale. A burst for the current
    /// engine collapses into one handler on the next main-queue turn.
    private func configurationChanged(from sender: ObjectIdentifier?) {
        guard isRunning, let engine, sender == ObjectIdentifier(engine), !configChangePending else { return }
        configChangePending = true
        let epoch = engineEpoch
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.handleConfigurationChange(epoch: epoch) }
        }
    }

    private func handleConfigurationChange(epoch: Int) {
        guard epoch == engineEpoch else { return }
        configChangePending = false
        guard isRunning else { return }
        // The route-change notice is not ordered against this one. If the output fell back
        // from headphones or similar to the built-in speaker, stop instead of rebuilding onto it.
        if outputWasExternal && !Self.currentOutputIsExternal() && Self.currentOutputIsBuiltIn() {
            systemStop(.routeChange)
            return
        }
        rebuild()
    }

    private static let externalPorts: Set<AVAudioSession.Port> = [
        .headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE, .usbAudio, .carAudio, .airPlay
    ]

    private static func currentOutputIsExternal() -> Bool {
        AVAudioSession.sharedInstance().currentRoute.outputs.contains { externalPorts.contains($0.portType) }
    }

    private static func currentOutputIsBuiltIn() -> Bool {
        let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
        return !outputs.isEmpty && outputs.allSatisfy { $0.portType == .builtInSpeaker || $0.portType == .builtInReceiver }
    }

    /// Recreate the whole graph with the latest parameters.
    private func rebuild() {
        guard let parameters = lastParameters else { return }
        teardownEngine()
        do {
            try activateSession()
            try buildAndStart(parameters)
            outputWasExternal = Self.currentOutputIsExternal()
        } catch {
            isRunning = false
            teardownEngine()
            deactivateSession()
            onStop?(.failure)
        }
    }
}
