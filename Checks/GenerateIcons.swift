import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Original vector artwork; run from the repository root to regenerate assets.
func icon(width: Int, height: Int) -> Data {
    let space = CGColorSpaceCreateDeviceRGB()
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let colors = [CGColor(red: 0.36, green: 0.36, blue: 0.91, alpha: 1), CGColor(red: 0.19, green: 0.21, blue: 0.64, alpha: 1)]
    let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: height), end: CGPoint(x: width, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    let unit = CGFloat(min(width, height)) / 1024
    context.translateBy(x: (CGFloat(width) - 1024 * unit) / 2, y: (CGFloat(height) - 1024 * unit) / 2)
    context.scaleBy(x: unit, y: unit)
    context.setStrokeColor(CGColor(gray: 1, alpha: 1))
    context.setLineWidth(34)
    context.addPath(CGPath(roundedRect: CGRect(x: 230, y: 250, width: 545, height: 525), cornerWidth: 80, cornerHeight: 80, transform: nil))
    context.strokePath()
    context.setLineCap(.round)
    context.move(to: CGPoint(x: 238, y: 635)); context.addLine(to: CGPoint(x: 767, y: 635))
    for x in [365, 635] {
        context.move(to: CGPoint(x: x, y: 735)); context.addLine(to: CGPoint(x: x, y: 823))
    }
    context.strokePath()
    context.setFillColor(CGColor(gray: 1, alpha: 1))
    for x in [345, 465] {
        for y in [405, 520] {
            context.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: 50, height: 50), cornerWidth: 14, cornerHeight: 14, transform: nil)); context.fillPath()
        }
    }
    let clock = CGRect(x: 532, y: 180, width: 300, height: 300)
    context.setFillColor(CGColor(red: 0.22, green: 0.24, blue: 0.72, alpha: 1)); context.fillEllipse(in: clock)
    context.setLineWidth(32); context.strokeEllipse(in: clock)
    context.setLineWidth(31); context.setLineJoin(.round)
    context.move(to: CGPoint(x: 682, y: 418)); context.addLine(to: CGPoint(x: 682, y: 330)); context.addLine(to: CGPoint(x: 742, y: 292)); context.strokePath()
    let result = NSMutableData()
    let destination = CGImageDestinationCreateWithData(result, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination))
    return result as Data
}

for directory in ["Scheduly/Scheduly/Assets.xcassets/AppIcon.appiconset", "Scheduly/SchedulyMessages/Assets.xcassets/iMessage App Icon.stickersiconset"] {
    let path = URL(fileURLWithPath: directory).appendingPathComponent("Contents.json")
    var json = try JSONSerialization.jsonObject(with: Data(contentsOf: path)) as! [String: Any]
    var entries = json["images"] as! [[String: Any]]
    entries = entries.filter { $0["appearances"] == nil }
    for index in entries.indices {
        let size = (entries[index]["size"] as! String).split(separator: "x").map { Double($0)! }
        let scale = Double((entries[index]["scale"] as? String ?? "1x").dropLast())!
        let width = Int(size[0] * scale), height = Int(size[1] * scale)
        let filename = "findtime-\(width)x\(height).png"
        try icon(width: width, height: height).write(to: URL(fileURLWithPath: directory).appendingPathComponent(filename))
        entries[index]["filename"] = filename
    }
    json["images"] = entries
    try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]).write(to: path)
}
print("Generated FindTime app and Messages icons.")
