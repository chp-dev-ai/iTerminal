import AppKit

let size = 1024
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 180, yRadius: 180)
NSColor.white.setFill()
tile.fill()
let border = NSColor(srgbRed: 0.88, green: 0.92, blue: 0.91, alpha: 1)
border.setStroke()
tile.lineWidth = 5
tile.stroke()

let terminal = NSBezierPath(roundedRect: NSRect(x: 236, y: 303, width: 552, height: 418), xRadius: 100, yRadius: 100)
NSColor(srgbRed: 0.08, green: 0.16, blue: 0.17, alpha: 1).setFill()
terminal.fill()

let prompt = NSBezierPath()
prompt.move(to: NSPoint(x: 345, y: 576))
prompt.line(to: NSPoint(x: 428, y: 512))
prompt.line(to: NSPoint(x: 345, y: 448))
prompt.lineWidth = 34
prompt.lineCapStyle = .round
prompt.lineJoinStyle = .round
let mint = NSColor(srgbRed: 0.40, green: 0.89, blue: 0.72, alpha: 1)
mint.setStroke()
prompt.stroke()
let cursor = NSBezierPath(roundedRect: NSRect(x: 491, y: 432, width: 146, height: 32), xRadius: 16, yRadius: 16)
mint.setFill()
cursor.fill()

NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
