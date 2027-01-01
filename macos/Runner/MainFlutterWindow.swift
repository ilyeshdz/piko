import AVFoundation
import AudioToolbox
import Cocoa
import CoreAudio
import FlutterMacOS
import UniformTypeIdentifiers
import WebKit
import WebRTC
import flutter_webrtc

private final class PikoVoiceCaptureGain: NSObject, ExternalAudioProcessingDelegate {
  private let lock = NSLock()
  private var gain: Float = 1

  func update(_ value: Float) {
    lock.lock()
    gain = value
    lock.unlock()
  }

  func audioProcessingInitialize(withSampleRate sampleRateHz: Int, channels: Int) {}
  func audioProcessingRelease() {}

  func audioProcessingProcess(_ audioBuffer: RTCAudioBuffer) {
    lock.lock()
    let multiplier = gain
    lock.unlock()
    guard multiplier != 1 else { return }
    for channel in 0..<audioBuffer.channels {
      let samples = audioBuffer.rawBuffer(forChannel: channel)
      for frame in 0..<audioBuffer.frames {
        samples[frame] = min(32767, max(-32768, samples[frame] * multiplier))
      }
    }
  }
}

private final class PikoNativeMicTester {
  private let queue = DispatchQueue(label: "dev.piko.voice-audio.mic-test", qos: .userInteractive)
  private let stateLock = NSLock()
  private var engine: AVAudioEngine?
  private var playerNode: AVAudioPlayerNode?
  private var inputGain: Float = 1
  private var outputGain: Float = 1
  private var loopback = false
  private var smoothedLevel: Float = 0
  private var lastEmitTime: CFAbsoluteTime = 0
  private var pendingBuffers = 0
  private var activeInputId = ""
  private var activeOutputId = ""
  private weak var channel: FlutterMethodChannel?

  var isRunning: Bool {
    stateLock.lock()
    defer { stateLock.unlock() }
    return engine != nil
  }

  init(channel: FlutterMethodChannel?) {
    self.channel = channel
  }

  func attach(channel: FlutterMethodChannel) {
    stateLock.lock()
    self.channel = channel
    stateLock.unlock()
  }

  func currentConfig() -> (inputId: String, outputId: String, inputGain: Double, outputGain: Double, loopback: Bool)? {
    stateLock.lock()
    defer { stateLock.unlock() }
    guard engine != nil else { return nil }
    return (activeInputId, activeOutputId, Double(inputGain), Double(outputGain), loopback)
  }

  func update(inputGain: Double, outputGain: Double, loopback: Bool) {
    let clampedIn = Float(min(2.0, max(0.0, inputGain)))
    let clampedOut = Float(min(2.0, max(0.0, outputGain)))
    stateLock.lock()
    self.inputGain = clampedIn
    self.outputGain = clampedOut
    self.loopback = loopback
    let currentEngine = engine
    stateLock.unlock()
    if let currentEngine = currentEngine {
      currentEngine.mainMixerNode.outputVolume = loopback ? clampedOut : 0.0
    }
  }

  func start(
    inputId: String,
    outputId: String,
    inputGain: Double,
    outputGain: Double,
    loopback: Bool,
    resolveDeviceID: @escaping (String, Bool) -> AudioDeviceID?,
    completion: @escaping (FlutterError?) -> Void
  ) {
    let status = AVCaptureDevice.authorizationStatus(for: .audio)
    switch status {
    case .authorized:
      startAuthorized(
        inputId: inputId,
        outputId: outputId,
        inputGain: inputGain,
        outputGain: outputGain,
        loopback: loopback,
        resolveDeviceID: resolveDeviceID,
        completion: completion
      )
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
        guard let self = self else { return }
        if !granted {
          DispatchQueue.main.async {
            completion(FlutterError(
              code: "mic_permission_denied",
              message: "Allow microphone access for Piko in macOS System Settings → Privacy & Security → Microphone.",
              details: nil
            ))
          }
          return
        }
        self.startAuthorized(
          inputId: inputId,
          outputId: outputId,
          inputGain: inputGain,
          outputGain: outputGain,
          loopback: loopback,
          resolveDeviceID: resolveDeviceID,
          completion: completion
        )
      }
    default:
      DispatchQueue.main.async {
        completion(FlutterError(
          code: "mic_permission_denied",
          message: "Allow microphone access for Piko in macOS System Settings → Privacy & Security → Microphone.",
          details: nil
        ))
      }
    }
  }

  private func startAuthorized(
    inputId: String,
    outputId: String,
    inputGain: Double,
    outputGain: Double,
    loopback: Bool,
    resolveDeviceID: @escaping (String, Bool) -> AudioDeviceID?,
    completion: @escaping (FlutterError?) -> Void
  ) {
    queue.async { [weak self] in
      guard let self = self else { return }
      self.stopLocked()

      let engine = AVAudioEngine()
      let inputNode = engine.inputNode
      let outputNode = engine.outputNode

      if !inputId.isEmpty, var deviceID = resolveDeviceID(inputId, true), let inputUnit = inputNode.audioUnit {
        AudioUnitSetProperty(
          inputUnit,
          kAudioOutputUnitProperty_CurrentDevice,
          kAudioUnitScope_Global,
          0,
          &deviceID,
          UInt32(MemoryLayout<AudioDeviceID>.size)
        )
      }
      if !outputId.isEmpty, var deviceID = resolveDeviceID(outputId, false), let outputUnit = outputNode.audioUnit {
        AudioUnitSetProperty(
          outputUnit,
          kAudioOutputUnitProperty_CurrentDevice,
          kAudioUnitScope_Global,
          0,
          &deviceID,
          UInt32(MemoryLayout<AudioDeviceID>.size)
        )
      }

      let format = inputNode.outputFormat(forBus: 0)
      guard format.sampleRate > 0 && format.channelCount > 0 else {
        DispatchQueue.main.async {
          completion(FlutterError(
            code: "device_unavailable",
            message: "The selected microphone is unavailable or reports an invalid audio format.",
            details: nil
          ))
        }
        return
      }

      let clampedIn = Float(min(2.0, max(0.0, inputGain)))
      let clampedOut = Float(min(2.0, max(0.0, outputGain)))
      let player = AVAudioPlayerNode()
      engine.attach(player)
      engine.connect(player, to: engine.mainMixerNode, format: format)
      engine.mainMixerNode.outputVolume = loopback ? clampedOut : 0.0

      self.stateLock.lock()
      self.inputGain = clampedIn
      self.outputGain = clampedOut
      self.loopback = loopback
      self.smoothedLevel = 0
      self.lastEmitTime = 0
      self.pendingBuffers = 0
      self.activeInputId = inputId
      self.activeOutputId = outputId
      self.engine = engine
      self.playerNode = player
      self.stateLock.unlock()

      inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
        self?.handleTapBuffer(buffer, format: format, player: player)
      }

      do {
        engine.prepare()
        try engine.start()
        player.play()
        DispatchQueue.main.async {
          completion(nil)
        }
      } catch {
        self.stopLocked()
        DispatchQueue.main.async {
          completion(FlutterError(
            code: "mic_test_failed",
            message: "Could not start the microphone test.",
            details: error.localizedDescription
          ))
        }
      }
    }
  }

  private func handleTapBuffer(_ buffer: AVAudioPCMBuffer, format: AVAudioFormat, player: AVAudioPlayerNode) {
    guard let channelData = buffer.floatChannelData else { return }
    let frameCount = Int(buffer.frameLength)
    let channelCount = Int(format.channelCount)
    guard frameCount > 0 && channelCount > 0 else { return }

    stateLock.lock()
    let gain = inputGain
    let shouldLoopback = loopback
    let currentPending = pendingBuffers
    let activeEngine = engine
    let targetChannel = channel
    stateLock.unlock()

    guard activeEngine != nil else { return }

    var sumSquares: Float = 0
    var peak: Float = 0
    for ch in 0..<channelCount {
      let src = channelData[ch]
      for i in 0..<frameCount {
        let s = max(-1.0, min(1.0, src[i] * gain))
        let absVal = abs(s)
        if absVal > peak { peak = absVal }
        sumSquares += s * s
      }
    }
    let rms = sqrt(sumSquares / Float(frameCount * channelCount))
    let rawLevel = min(1.0, max(peak, rms * 2.2))

    if shouldLoopback && currentPending < 3,
       let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: buffer.frameLength),
       let dstData = copy.floatChannelData {
      copy.frameLength = buffer.frameLength
      for ch in 0..<channelCount {
        let src = channelData[ch]
        let dst = dstData[ch]
        for i in 0..<frameCount {
          dst[i] = max(-1.0, min(1.0, src[i] * gain))
        }
      }
      stateLock.lock()
      pendingBuffers += 1
      stateLock.unlock()
      player.scheduleBuffer(copy, completionCallbackType: .dataPlayedBack) { [weak self] _ in
        guard let self = self else { return }
        self.stateLock.lock()
        self.pendingBuffers = max(0, self.pendingBuffers - 1)
        self.stateLock.unlock()
      }
    }

    let now = CFAbsoluteTimeGetCurrent()
    var levelToEmit: Double?
    stateLock.lock()
    let next = rawLevel > smoothedLevel
      ? smoothedLevel + (rawLevel - smoothedLevel) * 0.65
      : smoothedLevel * 0.78
    smoothedLevel = next
    if now - lastEmitTime >= 0.04 {
      lastEmitTime = now
      levelToEmit = Double(next)
    }
    stateLock.unlock()

    if let level = levelToEmit, let targetChannel = targetChannel {
      DispatchQueue.main.async {
        targetChannel.invokeMethod("onMicTestLevel", arguments: level)
      }
    }
  }

  func stop(completion: (() -> Void)? = nil) {
    queue.async { [weak self] in
      self?.stopLocked()
      if let completion = completion {
        DispatchQueue.main.async(execute: completion)
      }
    }
  }

  private func stopLocked() {
    stateLock.lock()
    let currentEngine = engine
    let currentPlayer = playerNode
    engine = nil
    playerNode = nil
    pendingBuffers = 0
    smoothedLevel = 0
    stateLock.unlock()

    if let currentEngine = currentEngine {
      currentEngine.inputNode.removeTap(onBus: 0)
      currentPlayer?.stop()
      currentEngine.stop()
      currentEngine.reset()
    }
  }
}

private final class PikoVoiceAudioBridge {
  private let captureGain = PikoVoiceCaptureGain()
  private var gainAttached = false
  private var testPlayer: AVAudioPlayer?
  private let audioQueue = DispatchQueue(label: "dev.piko.voice-audio.devices", qos: .userInitiated)
  private weak var channel: FlutterMethodChannel?
  private var micTester: PikoNativeMicTester
  private var appIconCache: [pid_t: Data] = [:]
  private var listenerBlocks: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
  private var deviceNotifyWorkItem: DispatchWorkItem?

  init(channel: FlutterMethodChannel? = nil) {
    self.channel = channel
    self.micTester = PikoNativeMicTester(channel: channel)
    if channel != nil {
      installCoreAudioListeners()
    }
  }

  func attach(channel: FlutterMethodChannel) {
    self.channel = channel
    self.micTester.attach(channel: channel)
    if listenerBlocks.isEmpty {
      installCoreAudioListeners()
    }
  }

  deinit {
    removeCoreAudioListeners()
    micTester.stop()
  }

  private func installCoreAudioListeners() {
    let systemObject = AudioObjectID(kAudioObjectSystemObject)
    let selectors: [AudioObjectPropertySelector] = [
      kAudioHardwarePropertyDevices,
      kAudioHardwarePropertyDefaultInputDevice,
      kAudioHardwarePropertyDefaultOutputDevice,
    ]
    for selector in selectors {
      var address = AudioObjectPropertyAddress(
        mSelector: selector,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
      )
      let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.handleCoreAudioPropertyChange(selector: selector)
      }
      let status = AudioObjectAddPropertyListenerBlock(systemObject, &address, audioQueue, block)
      if status == noErr {
        listenerBlocks.append((address, block))
      }
    }
  }

  private func removeCoreAudioListeners() {
    let systemObject = AudioObjectID(kAudioObjectSystemObject)
    for (var address, block) in listenerBlocks {
      AudioObjectRemovePropertyListenerBlock(systemObject, &address, audioQueue, block)
    }
    listenerBlocks.removeAll()
  }

  private func handleCoreAudioPropertyChange(selector: AudioObjectPropertySelector) {
    if let config = micTester.currentConfig(),
       (selector == kAudioHardwarePropertyDefaultInputDevice && config.inputId.isEmpty) ||
         (selector == kAudioHardwarePropertyDefaultOutputDevice && config.outputId.isEmpty) {
      micTester.start(
        inputId: config.inputId,
        outputId: config.outputId,
        inputGain: config.inputGain,
        outputGain: config.outputGain,
        loopback: config.loopback,
        resolveDeviceID: { [weak self] id, input in
          self?.resolveCoreAudioDeviceID(matching: id, input: input)
        },
        completion: { _ in }
      )
    }
    deviceNotifyWorkItem?.cancel()
    let work = DispatchWorkItem { [weak self] in
      self?.channel?.invokeMethod("onDevicesChanged", arguments: nil)
    }
    deviceNotifyWorkItem = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
  }

  private func defaultCoreAudioDeviceName(input: Bool) -> String? {
    var address = AudioObjectPropertyAddress(
      mSelector: input ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    var deviceID = AudioDeviceID(kAudioObjectUnknown)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    guard AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &size,
      &deviceID
    ) == noErr, deviceID != kAudioObjectUnknown else {
      return nil
    }
    return coreAudioDeviceStringProperty(deviceID: deviceID, selector: kAudioObjectPropertyName)
  }

  private func coreAudioDeviceStringProperty(
    deviceID: AudioDeviceID,
    selector: AudioObjectPropertySelector
  ) -> String? {
    var address = AudioObjectPropertyAddress(
      mSelector: selector,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &value) == noErr,
          let unmanaged = value else {
      return nil
    }
    let string = unmanaged.takeRetainedValue() as String
    let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
  }

  private func coreAudioDeviceHasStreams(deviceID: AudioDeviceID, input: Bool) -> Bool {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyStreams,
      mScope: input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput,
      mElement: kAudioObjectPropertyElementMain
    )
    var size: UInt32 = 0
    return AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr && size > 0
  }

  private func resolveCoreAudioDeviceID(matching id: String, input: Bool) -> AudioDeviceID? {
    guard !id.isEmpty else { return nil }
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioHardwarePropertyDevices,
      mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain
    )
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &size
    ) == noErr, size > 0 else {
      return nil
    }
    let count = Int(size) / MemoryLayout<AudioDeviceID>.size
    var devices = [AudioDeviceID](repeating: AudioDeviceID(kAudioObjectUnknown), count: count)
    guard AudioObjectGetPropertyData(
      AudioObjectID(kAudioObjectSystemObject),
      &address,
      0,
      nil,
      &size,
      &devices
    ) == noErr else {
      return nil
    }
    let candidates = devices.filter { coreAudioDeviceHasStreams(deviceID: $0, input: input) }
    for deviceID in candidates {
      if let uid = coreAudioDeviceStringProperty(deviceID: deviceID, selector: kAudioDevicePropertyDeviceUID),
         uid == id {
        return deviceID
      }
      if String(deviceID) == id {
        return deviceID
      }
    }
    for deviceID in candidates {
      if let name = coreAudioDeviceStringProperty(deviceID: deviceID, selector: kAudioObjectPropertyName),
         name == id {
        return deviceID
      }
    }
    return nil
  }

  private func convertThumbnailToJPEG(_ tiffData: Data, maxSize: NSSize = NSSize(width: 360, height: 202)) -> Data? {
    guard !tiffData.isEmpty, let image = NSImage(data: tiffData) else { return nil }
    let srcSize = image.size
    guard srcSize.width > 0 && srcSize.height > 0 else { return nil }
    let scale = min(1.0, min(maxSize.width / srcSize.width, maxSize.height / srcSize.height))
    let targetW = max(1, Int(round(srcSize.width * scale)))
    let targetH = max(1, Int(round(srcSize.height * scale)))
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: targetW,
      pixelsHigh: targetH,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else {
      return nil
    }
    rep.size = NSSize(width: targetW, height: targetH)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSGraphicsContext.current?.imageInterpolation = .high
    image.draw(
      in: NSRect(x: 0, y: 0, width: targetW, height: targetH),
      from: NSRect(origin: .zero, size: srcSize),
      operation: .copy,
      fraction: 1.0
    )
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .jpeg, properties: [.compressionFactor: 0.78])
  }

  private func appIconPNG(for pid: pid_t) -> Data? {
    if let cached = appIconCache[pid] { return cached }
    guard let app = NSRunningApplication(processIdentifier: pid), let icon = app.icon else {
      return nil
    }
    let size = 32
    guard let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: size,
      pixelsHigh: size,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: 0,
      bitsPerPixel: 0
    ) else {
      return nil
    }
    rep.size = NSSize(width: size, height: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    icon.draw(in: NSRect(x: 0, y: 0, width: size, height: size))
    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { return nil }
    appIconCache[pid] = png
    return png
  }

  private func backingScaleForRect(_ rect: CGRect) -> CGFloat {
    let center = CGPoint(x: rect.midX, y: rect.midY)
    for screen in NSScreen.screens where screen.frame.contains(center) {
      return screen.backingScaleFactor
    }
    return NSScreen.main?.backingScaleFactor ?? 2.0
  }

  private func enrichDesktopSources(_ rawSources: [[String: Any]]) -> [[String: Any]] {
    var windowInfoByID: [Int64: [String: Any]] = [:]
    if let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] {
      for info in list {
        if let num = info[kCGWindowNumber as String] as? NSNumber {
          windowInfoByID[num.int64Value] = info
        }
      }
    }

    var screenInfoByID: [UInt32: (name: String, width: Int, height: Int)] = [:]
    for screen in NSScreen.screens {
      if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
        let displayID = CGDirectDisplayID(number.uint32Value)
        var pixelWidth = Int(round(screen.frame.width * screen.backingScaleFactor))
        var pixelHeight = Int(round(screen.frame.height * screen.backingScaleFactor))
        if let mode = CGDisplayCopyDisplayMode(displayID) {
          pixelWidth = mode.pixelWidth
          pixelHeight = mode.pixelHeight
        }
        screenInfoByID[number.uint32Value] = (
          name: screen.localizedName,
          width: pixelWidth,
          height: pixelHeight
        )
      }
    }

    var output: [[String: Any]] = []
    for raw in rawSources {
      guard let id = raw["id"] as? String,
            let kind = raw["kind"] as? String else {
        continue
      }
      var entry: [String: Any] = [
        "id": id,
        "name": (raw["name"] as? String) ?? "",
        "kind": kind,
        "skip": false,
      ]

      if kind == "screen" {
        if let displayID = UInt32(id), let screenInfo = screenInfoByID[displayID] {
          if !screenInfo.name.isEmpty {
            entry["name"] = screenInfo.name
          }
          entry["width"] = screenInfo.width
          entry["height"] = screenInfo.height
        }
      } else if kind == "window" {
        if let windowNum = Int64(id), let info = windowInfoByID[windowNum] {
          let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0
          let boundsDict = info[kCGWindowBounds as String] as? [String: Any]
          var rect = CGRect.zero
          if let boundsDict = boundsDict,
             let parsed = CGRect(dictionaryRepresentation: boundsDict as CFDictionary) {
            rect = parsed
          }
          if layer != 0 || rect.width < 80 || rect.height < 48 {
            entry["skip"] = true
            output.append(entry)
            continue
          }
          let scale = backingScaleForRect(rect)
          entry["width"] = Int(round(rect.width * scale))
          entry["height"] = Int(round(rect.height * scale))
          if let ownerName = info[kCGWindowOwnerName as String] as? String, !ownerName.isEmpty {
            entry["appName"] = ownerName
          }
          if let pid = (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value,
             let iconData = appIconPNG(for: pid) {
            entry["appIcon"] = FlutterStandardTypedData(bytes: iconData)
          }
        }
      }

      if let thumbTyped = raw["thumbnail"] as? FlutterStandardTypedData,
         let jpegData = convertThumbnailToJPEG(thumbTyped.data) {
        entry["thumbnail"] = FlutterStandardTypedData(bytes: jpegData)
      }
      output.append(entry)
    }
    return output
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "ensureMicrophonePermission":
      let status = AVCaptureDevice.authorizationStatus(for: .audio)
      switch status {
      case .authorized:
        result(true)
      case .notDetermined:
        AVCaptureDevice.requestAccess(for: .audio) { granted in
          DispatchQueue.main.async { result(granted) }
        }
      default:
        result(false)
      }
    case "listDevices":
      guard let deviceModule = FlutterWebRTCPlugin.sharedSingleton()?.peerConnectionFactory?.audioDeviceModule else {
        result(nil)
        return
      }
      audioQueue.async { [weak self] in
        guard let self = self else { return }
        let microphones = deviceModule.inputDevices
          .filter { !$0.isDefault && !$0.deviceId.isEmpty }
          .map { ["id": $0.deviceId, "label": $0.name] }
        let speakers = deviceModule.outputDevices
          .filter { !$0.isDefault && !$0.deviceId.isEmpty }
          .map { ["id": $0.deviceId, "label": $0.name] }
        let defaultMic = self.defaultCoreAudioDeviceName(input: true)
        let defaultSpeaker = self.defaultCoreAudioDeviceName(input: false)
        DispatchQueue.main.async {
          result([
            "microphones": microphones,
            "speakers": speakers,
            "defaultMicrophone": defaultMic as Any,
            "defaultSpeaker": defaultSpeaker as Any,
          ])
        }
      }
    case "setInputGain":
      guard let gain = call.arguments as? Double, gain.isFinite, (0...2).contains(gain) else {
        result(FlutterError(code: "invalid_gain", message: "Expected microphone gain between 0 and 2.", details: nil))
        return
      }
      captureGain.update(Float(gain))
      let mixer = AudioManager.sharedInstance().capturePostProcessingAdapter
      if gain != 1 && !gainAttached {
        mixer.addProcessing(captureGain)
        gainAttached = true
      } else if gain == 1 && gainAttached {
        mixer.removeProcessing(captureGain)
        gainAttached = false
      }
      result(nil)
    case "switchDevice":
      guard let args = call.arguments as? [String: Any],
            let input = args["input"] as? Bool,
            let id = args["id"] as? String
      else {
        result(FlutterError(code: "device_unavailable", message: "The voice audio device is unavailable.", details: nil))
        return
      }
      audioQueue.async { [weak self] in
        guard let deviceModule = FlutterWebRTCPlugin.sharedSingleton()?.peerConnectionFactory?.audioDeviceModule else {
          DispatchQueue.main.async {
            result(FlutterError(code: "device_unavailable", message: "The voice audio device is unavailable.", details: nil))
          }
          return
        }
        let switched: Bool
        let current = input ? deviceModule.inputDevice : deviceModule.outputDevice
        if id.isEmpty {
          if current.isDefault {
            switched = true
          } else {
            let target = RTCIODevice.defaultDevice(with: input ? .input : .output)
            if input {
              deviceModule.inputDevice = target
            } else {
              deviceModule.outputDevice = target
            }
            switched = true
          }
        } else {
          let devices = input ? deviceModule.inputDevices : deviceModule.outputDevices
          let device = devices.first { !$0.isDefault && $0.deviceId == id }
            ?? devices.first { $0.deviceId == id }
          if !current.isDefault && current.deviceId == id {
            switched = true
          } else if let target = device {
            // Use the property setter on audioQueue (matching flutter_webrtc's
            // selectAudioInput/selectAudioOutput) because trySet* returns false
            // during AVAudioEngine route transitions on macOS.
            if input {
              deviceModule.inputDevice = target
            } else {
              deviceModule.outputDevice = target
            }
            switched = true
          } else {
            NSLog("[PikoVoice] switchDevice failed: %@ id=%@ not found among %lu devices", input ? "input" : "output", id, devices.count)
            switched = false
          }
        }
        if switched, let self = self, let config = self.micTester.currentConfig() {
          self.micTester.start(
            inputId: input ? id : config.inputId,
            outputId: input ? config.outputId : id,
            inputGain: config.inputGain,
            outputGain: config.outputGain,
            loopback: config.loopback,
            resolveDeviceID: { [weak self] devId, isIn in
              self?.resolveCoreAudioDeviceID(matching: devId, input: isIn)
            },
            completion: { _ in }
          )
        }
        DispatchQueue.main.async {
          if switched {
            result(true)
          } else {
            result(FlutterError(code: "device_unavailable", message: "Could not switch audio devices.", details: nil))
          }
        }
      }
    case "startMicTest":
      guard let args = call.arguments as? [String: Any] else {
        result(FlutterError(code: "invalid_arguments", message: "Expected microphone test settings.", details: nil))
        return
      }
      let inputId = args["inputId"] as? String ?? ""
      let outputId = args["outputId"] as? String ?? ""
      let inputGain = args["inputGain"] as? Double ?? 1.0
      let outputGain = args["outputGain"] as? Double ?? 1.0
      let loopback = args["loopback"] as? Bool ?? false
      micTester.start(
        inputId: inputId,
        outputId: outputId,
        inputGain: inputGain,
        outputGain: outputGain,
        loopback: loopback,
        resolveDeviceID: { [weak self] id, input in
          self?.resolveCoreAudioDeviceID(matching: id, input: input)
        },
        completion: { error in
          if let error = error {
            result(error)
          } else {
            result(nil)
          }
        }
      )
    case "updateMicTest":
      guard let args = call.arguments as? [String: Any] else {
        result(nil)
        return
      }
      let inputGain = args["inputGain"] as? Double ?? 1.0
      let outputGain = args["outputGain"] as? Double ?? 1.0
      let loopback = args["loopback"] as? Bool ?? false
      micTester.update(inputGain: inputGain, outputGain: outputGain, loopback: loopback)
      result(nil)
    case "stopMicTest":
      micTester.stop {
        result(nil)
      }
    case "enrichDesktopSources":
      guard let rawSources = call.arguments as? [[String: Any]] else {
        result([])
        return
      }
      audioQueue.async { [weak self] in
        guard let self = self else { return }
        let enriched = self.enrichDesktopSources(rawSources)
        DispatchQueue.main.async {
          result(enriched)
        }
      }
    case "stopMicTestRecording":
      guard let deviceModule = FlutterWebRTCPlugin.sharedSingleton()?.peerConnectionFactory?.audioDeviceModule else {
        result(nil)
        return
      }
      audioQueue.async {
        if deviceModule.isRecording { _ = deviceModule.stopRecording() }
        DispatchQueue.main.async { result(nil) }
      }
    case "playTestSample":
      guard let wav = call.arguments as? FlutterStandardTypedData else {
        result(FlutterError(code: "invalid_sample", message: "Expected an audio sample.", details: nil))
        return
      }
      do {
        testPlayer?.stop()
        let player = try AVAudioPlayer(data: wav.data)
        testPlayer = player
        if !player.play() {
          result(FlutterError(code: "playback_failed", message: "Could not play the microphone sample.", details: nil))
        } else {
          result(nil)
        }
      } catch {
        result(FlutterError(code: "playback_failed", message: "Could not open the microphone sample.", details: nil))
      }
    case "stopTestSample":
      testPlayer?.stop()
      testPlayer = nil
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}

class MainFlutterWindow: NSWindow, NSDraggingDestination {
  private var browserBridge: PikoNativeBrowserBridge?
  private var browserChannel: FlutterMethodChannel?
  private var mediaBridge: PikoNativeMediaBridge?
  private var windowChannel: FlutterMethodChannel?
  private var mediaChannel: FlutterMethodChannel?
  private var voiceAudioChannel: FlutterMethodChannel?
  private var voiceAudioBridge: PikoVoiceAudioBridge?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    // Native macOS full-size content view with integrated traffic lights.
    self.styleMask.insert(.fullSizeContentView)
    self.titleVisibility = .hidden
    self.titlebarAppearsTransparent = true
    self.isMovableByWindowBackground = false
    self.toolbarStyle = .unifiedCompact

    self.setContentSize(NSSize(width: 1280, height: 800))
    self.minSize = NSSize(width: 900, height: 600)
    self.backgroundColor = NSColor(
      calibratedRed: 0.02,
      green: 0.02,
      blue: 0.025,
      alpha: 1.0
    )
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    let messenger = flutterViewController.engine.binaryMessenger

    let voiceChannel = FlutterMethodChannel(name: "dev.piko/voice-audio", binaryMessenger: messenger)
    let voiceAudio = PikoVoiceAudioBridge(channel: voiceChannel)
    voiceChannel.setMethodCallHandler(voiceAudio.handle)
    self.voiceAudioBridge = voiceAudio
    self.voiceAudioChannel = voiceChannel

    let winChannel = FlutterMethodChannel(
      name: "dev.piko/window",
      binaryMessenger: messenger
    )
    winChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      switch call.method {
      case "startDragging":
        if let event = NSApp.currentEvent {
          self.performDrag(with: event)
        }
        result(nil)
      case "zoom":
        self.performZoom(nil)
        result(nil)
      case "setNativeTitleBar":
        guard let native = call.arguments as? Bool else {
          result(FlutterError(code: "invalid_arguments",
                              message: "Expected a titlebar preference.",
                              details: nil))
          return
        }
        if native {
          self.styleMask.remove(.fullSizeContentView)
        } else {
          self.styleMask.insert(.fullSizeContentView)
        }
        self.titleVisibility = native ? .visible : .hidden
        self.titlebarAppearsTransparent = !native
        result(true)
      case "quitApp":
        result(nil)
        DispatchQueue.main.async {
          NSApp.terminate(nil)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.windowChannel = winChannel

    let bChannel = FlutterMethodChannel(
      name: "dev.piko/native_browser",
      binaryMessenger: messenger
    )
    let bBridge = PikoNativeBrowserBridge(hostWindow: self, channel: bChannel)
    self.browserChannel = bChannel
    self.browserBridge = bBridge
    bChannel.setMethodCallHandler { [weak bBridge] call, result in
      bBridge?.handle(call, result: result)
    }

    let mChannel = FlutterMethodChannel(
      name: "dev.piko/media",
      binaryMessenger: messenger
    )
    let mBridge = PikoNativeMediaBridge(hostWindow: self, channel: mChannel)
    self.mediaChannel = mChannel
    self.mediaBridge = mBridge
    mChannel.setMethodCallHandler { [weak mBridge] call, result in
      mBridge?.handle(call, result: result)
    }
    super.awakeFromNib()
    self.registerForDraggedTypes([.fileURL])
  }

  @IBAction func openPikoSettings(_ sender: Any?) {
    windowChannel?.invokeMethod("openSettings", arguments: nil)
  }

  @IBAction func checkForUpdates(_ sender: Any?) {
    windowChannel?.invokeMethod("checkForUpdates", arguments: nil)
  }

  override func close() {
    browserBridge?.closeAuthWindowProgrammatically()
    super.close()
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    let urls = PikoNativeMediaBridge.extractFileURLs(from: sender)
    guard !urls.isEmpty else { return [] }
    mediaChannel?.invokeMethod("onDragStateChanged", arguments: true)
    return .copy
  }

  func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    return PikoNativeMediaBridge.extractFileURLs(from: sender).isEmpty ? [] : .copy
  }

  func prepareForDragOperation(_ sender: NSDraggingInfo) -> Bool {
    return !PikoNativeMediaBridge.extractFileURLs(from: sender).isEmpty
  }

  func draggingExited(_ sender: NSDraggingInfo?) {
    mediaChannel?.invokeMethod("onDragStateChanged", arguments: false)
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    mediaChannel?.invokeMethod("onDragStateChanged", arguments: false)
    let urls = PikoNativeMediaBridge.extractFileURLs(from: sender)
    guard !urls.isEmpty else { return false }
    let payload = urls.compactMap { PikoNativeMediaBridge.describeFile(url: $0) }
    guard !payload.isEmpty else { return false }
    mediaChannel?.invokeMethod("onFilesDropped", arguments: payload)
    return true
  }

  func concludeDragOperation(_ sender: NSDraggingInfo?) {
    mediaChannel?.invokeMethod("onDragStateChanged", arguments: false)
  }
}

private final class PikoNativeBrowserBridge: NSObject, NSWindowDelegate, WKNavigationDelegate, WKUIDelegate {
  private weak var hostWindow: NSWindow?
  private let channel: FlutterMethodChannel

  private var authWindow: NSWindow?
  private var authWebView: WKWebView?
  private var popupWindow: NSWindow?
  private var pollTimer: Timer?
  private var lastSnapshotKey: String?
  private var isClosingProgrammatically = false

  private let safariUserAgent =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

  private let storageProbeScript = """
    (function() {
      try {
        var h = location.hostname.toLowerCase();
        if (location.protocol !== 'https:' ||
            (h !== 'www.yapin.gg' && h !== 'yapin.gg' &&
             h !== 'www.yapper.website' && h !== 'yapper.website')) {
          return '';
        }
        var obf = localStorage.getItem('yp:1n00fw') || '';
        var raw = localStorage.getItem('sb-dnfkuqzddwvtdojzgmdm-auth-token') || '';
        if (!obf && !raw) return '';
        return JSON.stringify({ obf: obf, raw: raw, origin: location.origin });
      } catch (e) {
        return '';
      }
    })()
  """

  init(hostWindow: NSWindow, channel: FlutterMethodChannel) {
    self.hostWindow = hostWindow
    self.channel = channel
    super.init()
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "openAuthWindow":
      let args = call.arguments as? [String: Any]
      let urlString = args?["url"] as? String ?? "https://www.yapin.gg/?auth=in"
      let title = args?["title"] as? String ?? "Sign in to Yapin' — Piko"
      guard let url = URL(string: urlString), url.scheme == "https" else {
        result(
          FlutterError(
            code: "invalid_url",
            message: "Invalid sign-in URL.",
            details: nil
          )
        )
        return
      }
      openAuthWindow(url: url, title: title)
      result(true)

    case "setAuthWindowTitle":
      let args = call.arguments as? [String: Any]
      if let title = args?["title"] as? String {
        authWindow?.title = title
      }
      result(nil)

    case "closeAuthWindow":
      closeAuthWindow(notifyDart: false)
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func closeAuthWindowProgrammatically() {
    closeAuthWindow(notifyDart: false)
  }

  private func openAuthWindow(url: URL, title: String) {
    closeAuthWindow(notifyDart: false)

    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.preferences.javaScriptCanOpenWindowsAutomatically = true

    let frame = NSRect(x: 0, y: 0, width: 540, height: 740)
    let webView = WKWebView(frame: frame, configuration: config)
    webView.customUserAgent = safariUserAgent
    webView.navigationDelegate = self
    webView.uiDelegate = self
    webView.autoresizingMask = [.width, .height]

    let window = NSWindow(
      contentRect: frame,
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = title
    window.minSize = NSSize(width: 420, height: 520)
    window.backgroundColor = NSColor(
      calibratedRed: 0.02,
      green: 0.02,
      blue: 0.025,
      alpha: 1.0
    )
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.contentView = webView

    if let host = hostWindow {
      let hostFrame = host.frame
      let x = hostFrame.midX - frame.width / 2
      let y = hostFrame.midY - frame.height / 2
      window.setFrameOrigin(NSPoint(x: x, y: y))
    } else {
      window.center()
    }

    self.authWindow = window
    self.authWebView = webView
    self.lastSnapshotKey = nil

    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps: true)
    window.makeFirstResponder(webView)
    webView.load(URLRequest(url: url))

    startPolling()
  }

  private func startPolling() {
    pollTimer?.invalidate()
    let timer = Timer(timeInterval: 0.65, repeats: true) { [weak self] _ in
      self?.probeStorage()
    }
    RunLoop.main.add(timer, forMode: .common)
    pollTimer = timer
  }

  private func probeStorage() {
    guard let webView = authWebView else { return }
    webView.evaluateJavaScript(storageProbeScript) { [weak self] value, _ in
      guard
        let self = self,
        let jsonString = value as? String,
        !jsonString.isEmpty,
        jsonString != self.lastSnapshotKey
      else {
        return
      }
      self.lastSnapshotKey = jsonString
      self.channel.invokeMethod("onStorageSnapshot", arguments: ["json": jsonString])
    }
  }

  private func closeAuthWindow(notifyDart: Bool) {
    pollTimer?.invalidate()
    pollTimer = nil
    lastSnapshotKey = nil

    if let popup = popupWindow {
      popupWindow = nil
      popup.delegate = nil
      popup.contentView = nil
      popup.close()
    }

    if let window = authWindow {
      authWindow = nil
      if let webView = authWebView {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        window.contentView = nil
        authWebView = nil
      } else {
        window.contentView = nil
      }
      isClosingProgrammatically = true
      window.delegate = nil
      window.close()
      isClosingProgrammatically = false
    }

    if notifyDart {
      channel.invokeMethod("onAuthWindowClosed", arguments: nil)
    }
  }

  // MARK: - NSWindowDelegate

  func windowWillClose(_ notification: Notification) {
    guard let closing = notification.object as? NSWindow else { return }
    if closing === popupWindow {
      popupWindow = nil
      return
    }
    if closing === authWindow && !isClosingProgrammatically {
      pollTimer?.invalidate()
      pollTimer = nil
      lastSnapshotKey = nil
      if let popup = popupWindow {
        popupWindow = nil
        popup.delegate = nil
        popup.contentView = nil
        popup.close()
      }
      if let webView = authWebView {
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        closing.contentView = nil
        authWebView = nil
      } else {
        closing.contentView = nil
      }
      authWindow = nil
      channel.invokeMethod("onAuthWindowClosed", arguments: nil)
    }
  }

  // MARK: - WKNavigationDelegate

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    probeStorage()
  }

  // MARK: - WKUIDelegate

  func webView(
    _ webView: WKWebView,
    createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction,
    windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    let width = CGFloat(windowFeatures.width?.doubleValue ?? 500)
    let height = CGFloat(windowFeatures.height?.doubleValue ?? 660)
    let frame = NSRect(x: 0, y: 0, width: max(380, width), height: max(480, height))

    let popupWebView = WKWebView(frame: frame, configuration: configuration)
    popupWebView.customUserAgent = safariUserAgent
    popupWebView.navigationDelegate = self
    popupWebView.uiDelegate = self
    popupWebView.autoresizingMask = [.width, .height]

    let window = NSWindow(
      contentRect: frame,
      styleMask: [.titled, .closable, .miniaturizable, .resizable],
      backing: .buffered,
      defer: false
    )
    window.title = "Sign in"
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.contentView = popupWebView
    window.center()

    popupWindow?.close()
    popupWindow = window
    window.makeKeyAndOrderFront(nil)
    window.makeFirstResponder(popupWebView)
    return popupWebView
  }

  func webViewDidClose(_ webView: WKWebView) {
    if let popup = popupWindow, popup.contentView === webView {
      popupWindow = nil
      popup.close()
    }
  }
}

private final class PikoNativeMediaBridge: NSObject, AVAudioPlayerDelegate {
  private weak var hostWindow: NSWindow?
  private let channel: FlutterMethodChannel

  private var audioRecorder: AVAudioRecorder?
  private var recordingURL: URL?
  private var recordingStart: Date?
  private var recordingTimer: Timer?
  private var amplitudeSamples: [Double] = []

  private var audioPlayer: AVAudioPlayer?
  private var playbackKey: String?
  private var playbackTimer: Timer?
  private var playbackRequestId: Int = 0
  private var cachedDownloads: [String: URL] = [:]

  init(hostWindow: NSWindow, channel: FlutterMethodChannel) {
    self.hostWindow = hostWindow
    self.channel = channel
    super.init()
  }

  static func extractFileURLs(from info: NSDraggingInfo) -> [URL] {
    let pb = info.draggingPasteboard
    let classes: [AnyClass] = [NSURL.self]
    let options: [NSPasteboard.ReadingOptionKey: Any] = [
      .urlReadingFileURLsOnly: true
    ]
    guard let objects = pb.readObjects(forClasses: classes, options: options) as? [URL] else {
      return []
    }
    return objects.filter { $0.isFileURL }
  }

  static func describeFile(url: URL) -> [String: Any]? {
    guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path) else {
      return nil
    }
    let size = (attrs[.size] as? NSNumber)?.intValue ?? 0
    var mime = "application/octet-stream"
    if #available(macOS 11.0, *) {
      if let ut = UTType(filenameExtension: url.pathExtension.lowercased()),
         let preferred = ut.preferredMIMEType {
        mime = preferred
      }
    } else {
      switch url.pathExtension.lowercased() {
      case "png": mime = "image/png"
      case "jpg", "jpeg": mime = "image/jpeg"
      case "gif": mime = "image/gif"
      case "webp": mime = "image/webp"
      case "m4a": mime = "audio/mp4"
      case "mp3": mime = "audio/mpeg"
      case "wav": mime = "audio/wav"
      case "ogg": mime = "audio/ogg"
      case "pdf": mime = "application/pdf"
      case "txt": mime = "text/plain"
      default: break
      }
    }
    return [
      "path": url.path,
      "name": url.lastPathComponent,
      "size": size,
      "mime": mime
    ]
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "pickFiles":
      let args = call.arguments as? [String: Any]
      let multiple = args?["allowMultiple"] as? Bool ?? false
      pickFiles(allowMultiple: multiple, result: result)

    case "saveFile":
      let args = call.arguments as? [String: Any]
      let name = args?["suggestedName"] as? String ?? "download"
      guard let typed = args?["bytes"] as? FlutterStandardTypedData else {
        result(nil)
        return
      }
      saveFile(suggestedName: name, data: typed.data, result: result)

    case "saveFileFromPath":
      let args = call.arguments as? [String: Any]
      let name = args?["suggestedName"] as? String ?? "download"
      guard let path = args?["path"] as? String else {
        result(nil)
        return
      }
      saveFileFromPath(suggestedName: name, sourcePath: path, result: result)

    case "startVoiceRecording":
      startVoiceRecording(result: result)

    case "stopVoiceRecording":
      stopVoiceRecording(result: result)

    case "cancelVoiceRecording":
      cancelVoiceRecording()
      result(nil)

    case "playAudio":
      let args = call.arguments as? [String: Any]
      guard
        let key = args?["key"] as? String,
        let urlString = args?["url"] as? String
      else {
        result(nil)
        return
      }
      playAudio(key: key, urlString: urlString)
      result(nil)

    case "pauseAudio":
      pauseAudio()
      result(nil)

    case "seekAudio":
      let args = call.arguments as? [String: Any]
      let seconds = args?["seconds"] as? Double ?? 0
      seekAudio(seconds: seconds)
      result(nil)

    case "stopAudio":
      stopAudio()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func pickFiles(allowMultiple: Bool, result: @escaping FlutterResult) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = true
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = allowMultiple
    panel.resolvesAliases = true

    let handle: (NSApplication.ModalResponse) -> Void = { response in
      guard response == .OK else {
        result([])
        return
      }
      let out = panel.urls.compactMap { Self.describeFile(url: $0) }
      result(out)
    }

    if let host = hostWindow {
      panel.beginSheetModal(for: host, completionHandler: handle)
    } else {
      handle(panel.runModal())
    }
  }

  private func saveFileFromPath(
    suggestedName: String,
    sourcePath: String,
    result: @escaping FlutterResult
  ) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = suggestedName
    panel.canCreateDirectories = true

    let handle: (NSApplication.ModalResponse) -> Void = { response in
      guard response == .OK, let dest = panel.url else {
        result(nil)
        return
      }
      do {
        if FileManager.default.fileExists(atPath: dest.path) {
          try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(
          at: URL(fileURLWithPath: sourcePath),
          to: dest
        )
        result(dest.path)
      } catch {
        result(nil)
      }
    }

    if let window = hostWindow {
      panel.beginSheetModal(for: window, completionHandler: handle)
    } else {
      handle(panel.runModal())
    }
  }

  private func saveFile(
    suggestedName: String,
    data: Data,
    result: @escaping FlutterResult
  ) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = suggestedName
    panel.canCreateDirectories = true

    let handle: (NSApplication.ModalResponse) -> Void = { response in
      guard response == .OK, let dest = panel.url else {
        result(nil)
        return
      }
      do {
        try data.write(to: dest, options: .atomic)
        result(dest.path)
      } catch {
        result(nil)
      }
    }

    if let host = hostWindow {
      panel.beginSheetModal(for: host, completionHandler: handle)
    } else {
      handle(panel.runModal())
    }
  }

  private func startVoiceRecording(result: @escaping FlutterResult) {
    let status = AVCaptureDevice.authorizationStatus(for: .audio)
    switch status {
    case .authorized:
      result(beginRecorder())
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
        DispatchQueue.main.async {
          guard let self = self, granted else {
            result(false)
            return
          }
          result(self.beginRecorder())
        }
      }
    default:
      result(false)
    }
  }

  private func beginRecorder() -> Bool {
    cancelVoiceRecording()
    let tempURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("piko-voice-\(UUID().uuidString).m4a")
    let settings: [String: Any] = [
      AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
      AVSampleRateKey: 48000.0,
      AVNumberOfChannelsKey: 1,
      AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
    ]
    do {
      let recorder = try AVAudioRecorder(url: tempURL, settings: settings)
      recorder.isMeteringEnabled = true
      guard recorder.record() else { return false }
      audioRecorder = recorder
      recordingURL = tempURL
      recordingStart = Date()
      amplitudeSamples = []

      let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
        self?.tickRecording()
      }
      RunLoop.main.add(timer, forMode: .common)
      recordingTimer = timer
      return true
    } catch {
      return false
    }
  }

  private func tickRecording() {
    guard let recorder = audioRecorder, recorder.isRecording else { return }
    recorder.updateMeters()
    let db = recorder.averagePower(forChannel: 0)
    let linear = pow(10.0, Double(db) / 20.0)
    let normalized = min(1.0, max(0.05, linear * 2.2))
    amplitudeSamples.append(normalized)
    let duration = Date().timeIntervalSince(recordingStart ?? Date())
    let bars = Array(amplitudeSamples.suffix(36))
    channel.invokeMethod(
      "onRecordingTick",
      arguments: [
        "durationSecs": duration,
        "level": normalized,
        "bars": bars
      ]
    )
    if duration >= 300.0 {
      channel.invokeMethod("onRecordingTick", arguments: [
        "durationSecs": 300.0,
        "level": normalized,
        "bars": bars
      ])
    }
  }

  private func stopVoiceRecording(result: @escaping FlutterResult) {
    recordingTimer?.invalidate()
    recordingTimer = nil
    guard let recorder = audioRecorder, let url = recordingURL else {
      result(nil)
      return
    }
    let duration = max(0.2, min(305.0, Date().timeIntervalSince(recordingStart ?? Date())))
    recorder.stop()
    audioRecorder = nil
    recordingURL = nil
    recordingStart = nil

    let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
    let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
    let waveform = Self.encodeWaveform(amplitudeSamples, maxBars: 36)
    amplitudeSamples = []

    result([
      "path": url.path,
      "name": url.lastPathComponent,
      "size": size,
      "mime": "audio/mp4",
      "durationSecs": duration,
      "waveform": waveform
    ])
  }

  private func cancelVoiceRecording() {
    recordingTimer?.invalidate()
    recordingTimer = nil
    audioRecorder?.stop()
    audioRecorder = nil
    if let url = recordingURL {
      try? FileManager.default.removeItem(at: url)
    }
    recordingURL = nil
    recordingStart = nil
    amplitudeSamples = []
  }

  private static func encodeWaveform(_ samples: [Double], maxBars: Int) -> String {
    if samples.isEmpty {
      return Data(repeating: 24, count: 8)
        .base64EncodedString()
        .replacingOccurrences(of: "+", with: "-")
        .replacingOccurrences(of: "/", with: "_")
        .replacingOccurrences(of: "=", with: "")
    }
    let count = min(maxBars, 48)
    var bytes: [UInt8] = []
    if samples.count <= count {
      bytes = samples.map { UInt8(min(255, max(0, Int($0 * 255.0)))) }
    } else {
      let step = Double(samples.count) / Double(count)
      for i in 0..<count {
        let start = Int(Double(i) * step)
        let end = min(samples.count, Int(Double(i + 1) * step) + 1)
        let peak = samples[start..<end].max() ?? 0.1
        bytes.append(UInt8(min(255, max(0, Int(peak * 255.0)))))
      }
    }
    return Data(bytes)
      .base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  private func playAudio(key: String, urlString: String) {
    if playbackKey == key, let player = audioPlayer {
      if player.isPlaying {
        player.pause()
      } else {
        player.play()
        startPlaybackTimer()
      }
      emitPlaybackState()
      return
    }

    stopAudio()
    playbackKey = key
    playbackRequestId += 1
    let requestId = playbackRequestId

    if let cached = cachedDownloads[urlString],
       FileManager.default.fileExists(atPath: cached.path) {
      startPlayer(url: cached)
      return
    }

    if urlString.hasPrefix("/") {
      startPlayer(url: URL(fileURLWithPath: urlString))
      return
    }

    guard let url = URL(string: urlString) else { return }
    if url.isFileURL {
      startPlayer(url: url)
      return
    }

    URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
      guard let data = data, !data.isEmpty else { return }
      let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
      let tmp = FileManager.default.temporaryDirectory
        .appendingPathComponent("piko-audio-\(abs(urlString.hashValue)).\(ext)")
      try? data.write(to: tmp, options: .atomic)
      DispatchQueue.main.async {
        guard let self = self, self.playbackRequestId == requestId else { return }
        self.cachedDownloads[urlString] = tmp
        self.startPlayer(url: tmp)
      }
    }.resume()
  }

  private func startPlayer(url: URL) {
    do {
      let player = try AVAudioPlayer(contentsOf: url)
      player.delegate = self
      player.prepareToPlay()
      player.play()
      audioPlayer = player
      startPlaybackTimer()
      emitPlaybackState()
    } catch {
      stopAudio()
    }
  }

  private func pauseAudio() {
    audioPlayer?.pause()
    playbackTimer?.invalidate()
    playbackTimer = nil
    emitPlaybackState()
  }

  private func seekAudio(seconds: Double) {
    guard let player = audioPlayer else { return }
    player.currentTime = min(max(0, seconds), player.duration)
    emitPlaybackState()
  }

  private func stopAudio() {
    playbackRequestId += 1
    playbackTimer?.invalidate()
    playbackTimer = nil
    audioPlayer?.stop()
    audioPlayer = nil
    if let key = playbackKey {
      channel.invokeMethod(
        "onPlaybackState",
        arguments: [
          "key": key,
          "playing": false,
          "positionSecs": 0.0,
          "durationSecs": 0.0
        ]
      )
    }
    playbackKey = nil
  }

  private func startPlaybackTimer() {
    playbackTimer?.invalidate()
    let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
      self?.emitPlaybackState()
    }
    RunLoop.main.add(timer, forMode: .common)
    playbackTimer = timer
  }

  private func emitPlaybackState() {
    guard let key = playbackKey, let player = audioPlayer else { return }
    channel.invokeMethod(
      "onPlaybackState",
      arguments: [
        "key": key,
        "playing": player.isPlaying,
        "positionSecs": player.currentTime,
        "durationSecs": player.duration
      ]
    )
  }

  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    playbackTimer?.invalidate()
    playbackTimer = nil
    let duration = player.duration
    let key = playbackKey
    if audioPlayer === player {
      audioPlayer?.stop()
      audioPlayer = nil
    }
    if let key = key {
      playbackKey = nil
      channel.invokeMethod(
        "onPlaybackState",
        arguments: [
          "key": key,
          "playing": false,
          "positionSecs": 0.0,
          "durationSecs": duration
        ]
      )
    }
  }
}
