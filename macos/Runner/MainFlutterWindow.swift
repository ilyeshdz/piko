import Cocoa
import FlutterMacOS
import WebKit

class MainFlutterWindow: NSWindow {
  private var browserBridge: PikoNativeBrowserBridge?
  private var windowChannel: FlutterMethodChannel?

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
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    self.windowChannel = winChannel

    let browserChannel = FlutterMethodChannel(
      name: "dev.piko/native_browser",
      binaryMessenger: messenger
    )
    let bridge = PikoNativeBrowserBridge(hostWindow: self, channel: browserChannel)
    self.browserBridge = bridge
    browserChannel.setMethodCallHandler { [weak bridge] call, result in
      bridge?.handle(call, result: result)
    }

    super.awakeFromNib()
  }

  @IBAction func openPikoSettings(_ sender: Any?) {
    windowChannel?.invokeMethod("openSettings", arguments: nil)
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
      openAuthWindow(urlString: urlString, title: title)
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

    case "openExternalUrl":
      guard
        let args = call.arguments as? [String: Any],
        let urlString = args["url"] as? String,
        let url = URL(string: urlString)
      else {
        result(false)
        return
      }
      result(NSWorkspace.shared.open(url))

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func openAuthWindow(urlString: String, title: String) {
    closeAuthWindow(notifyDart: false)

    guard let url = URL(string: urlString) else {
      channel.invokeMethod("onAuthWindowClosed", arguments: nil)
      return
    }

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
    let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
      self?.probeStorage()
    }
    RunLoop.main.add(timer, forMode: .common)
    pollTimer = timer
  }

  private func probeStorage() {
    guard let webView = authWebView else { return }
    let script = """
      (function() {
        try {
          return JSON.stringify({
            obf: localStorage.getItem('yp:1n00fw'),
            raw: localStorage.getItem('sb-dnfkuqzddwvtdojzgmdm-auth-token')
          });
        } catch (e) {
          return '{}';
        }
      })()
    """
    webView.evaluateJavaScript(script) { [weak self] value, _ in
      guard
        let self = self,
        let jsonString = value as? String,
        let data = jsonString.data(using: .utf8),
        let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      else {
        return
      }

      let obf = parsed["obf"] as? String
      let raw = parsed["raw"] as? String
      guard obf != nil || raw != nil else { return }

      let snapshotKey = "\(obf ?? "")|\(raw ?? "")"
      guard snapshotKey != self.lastSnapshotKey else { return }
      self.lastSnapshotKey = snapshotKey

      var payload: [String: Any] = [:]
      if let obf = obf { payload["obf"] = obf }
      if let raw = raw { payload["raw"] = raw }
      self.channel.invokeMethod("onStorageSnapshot", arguments: payload)
    }
  }

  private func closeAuthWindow(notifyDart: Bool) {
    pollTimer?.invalidate()
    pollTimer = nil
    lastSnapshotKey = nil

    if let popup = popupWindow {
      popupWindow = nil
      popup.delegate = nil
      popup.close()
    }

    if let window = authWindow {
      authWindow = nil
      authWebView?.navigationDelegate = nil
      authWebView?.uiDelegate = nil
      authWebView = nil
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
      popupWindow?.close()
      popupWindow = nil
      authWebView?.navigationDelegate = nil
      authWebView?.uiDelegate = nil
      authWebView = nil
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
