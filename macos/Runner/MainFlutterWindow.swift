import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let desiredSize = NSSize(width: 1200, height: 780)
    var windowFrame = self.frame
    windowFrame.size = desiredSize
    self.contentViewController = flutterViewController
    self.title = "Piko"
    self.minSize = NSSize(width: 900, height: 600)
    self.setFrame(windowFrame, display: true)
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
