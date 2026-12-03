import Cocoa
import FlutterMacOS
import ImageIO

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    let coverChannel = FlutterMethodChannel(
      name: "hongguo/cover_image", binaryMessenger: flutterViewController.engine.binaryMessenger)
    coverChannel.setMethodCallHandler { call, result in
      guard call.method == "decode" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let bytes = call.arguments as? FlutterStandardTypedData,
            !bytes.data.isEmpty, bytes.data.count <= 8 * 1024 * 1024 else {
        result(FlutterError(code: "invalid_image", message: "Invalid cover data", details: nil))
        return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        let converted = Self.decodeCover(bytes.data)
        DispatchQueue.main.async {
          if let converted = converted {
            result(FlutterStandardTypedData(bytes: converted))
          } else {
            result(FlutterError(code: "system_decode_failed",
              message: "macOS could not decode this cover", details: nil))
          }
        }
      }
    }

    super.awakeFromNib()
  }

  private static func decodeCover(_ data: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
          let height = properties[kCGImagePropertyPixelHeight] as? NSNumber,
          width.doubleValue > 0, height.doubleValue > 0,
          width.doubleValue * height.doubleValue <= 4_000_000,
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(
      output as CFMutableData, "public.png" as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination), output.length <= 16_000_000 else { return nil }
    return output as Data
  }
}
