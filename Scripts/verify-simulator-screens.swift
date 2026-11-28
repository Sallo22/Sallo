import AppKit

for filename in CommandLine.arguments.dropFirst() {
    guard let bytes = FileManager.default.contents(atPath: filename),
          let bitmap = NSBitmapImageRep(data: bytes),
          let color = bitmap.colorAt(x: bitmap.pixelsWide / 30, y: bitmap.pixelsHigh / 34)?
            .usingColorSpace(.deviceRGB),
          max(color.redComponent, color.greenComponent, color.blueComponent) < 0.20 else {
        fatalError("Expected a dark status-bar background in \(filename)")
    }
}
