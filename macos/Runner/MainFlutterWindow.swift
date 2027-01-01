import AVFoundation
import Cocoa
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

private final class PikoVoiceAudioBridge {
  private let captureGain = PikoVoiceCaptureGain()
  private var gainAttached = false
  private var testPlayer: AVAudioPlayer?
  private let audioQueue = DispatchQueue(label: "dev.piko.voice-audio.devices", qos: .userInitiated)

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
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
            let id = args["id"] as? String,
            let deviceModule = FlutterWebRTCPlugin.sharedSingleton()?.peerConnectionFactory?.audioDeviceModule
      else {
        result(FlutterError(code: "device_unavailable", message: "The voice audio device is unavailable.", details: nil))
        return
      }
      audioQueue.async {
        let devices = input ? deviceModule.inputDevices : deviceModule.outputDevices
        let device = devices.first { $0.deviceId == id }
        let current = input ? deviceModule.inputDevice : deviceModule.outputDevice
        let switched = current.deviceId == id || (device.map {
          input ? deviceModule.trySetInputDevice($0) : deviceModule.trySetOutputDevice($0)
        } ?? false)
        DispatchQueue.main.async {
          if switched {
            result(true)
          } else {
            result(FlutterError(code: "device_unavailable", message: "Could not switch audio devices.", details: nil))
          }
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

    let voiceAudio = PikoVoiceAudioBridge()
    let voiceChannel = FlutterMethodChannel(name: "dev.piko/voice-audio", binaryMessenger: messenger)
    voiceChannel.setMethodCallHandler(voiceAudio.handle)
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
