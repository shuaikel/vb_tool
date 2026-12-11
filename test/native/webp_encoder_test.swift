// Appended to the production encoder by run_webp_encoder_tests.py.
// This file never enters the app bundle.
func chunk(_ data: Data, named name: String) -> Data? {
  let bytes = [UInt8](data)
  var offset = 12
  while offset + 8 <= bytes.count {
    let size = (0..<4).reduce(0) { $0 | (Int(bytes[offset + 4 + $1]) << (8 * $1)) }
    guard offset + 8 + size <= bytes.count else { return nil }
    if String(bytes: bytes[offset..<offset + 4], encoding: .ascii) == name {
      return Data(bytes[offset + 8..<offset + 8 + size])
    }
    offset += 8 + size + (size % 2)
  }
  return nil
}

func png(space: CGColorSpace, alpha: Bool) -> Data {
  let info = (alpha ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue
  let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8,
    bytesPerRow: 128, space: space, bitmapInfo: info)!
  let components: [CGFloat] = space.model == .monochrome
    ? [0.4, 1] : [1, 0.2, 0, alpha ? 0.75 : 1]
  context.setFillColor(CGColor(colorSpace: space, components: components)!)
  context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
  let bytes = NSMutableData()
  let destination = CGImageDestinationCreateWithData(bytes, "public.png" as CFString, 1, nil)!
  CGImageDestinationAddImage(destination, context.makeImage()!, nil)
  precondition(CGImageDestinationFinalize(destination))
  return bytes as Data
}

if CommandLine.arguments.count == 5 && CommandLine.arguments[1] == "--convert" {
  let bytes = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
  let encoded = try WebPImageEncoder.encode(data: bytes,
    quality: Float(CommandLine.arguments[4])!)
  // Validate the full bitstream with libwebp, including compressed alpha.
  var width: Int32 = 0
  var height: Int32 = 0
  let decoded = encoded.withUnsafeBytes { raw in
    WebPDecodeRGBA(raw.bindMemory(to: UInt8.self).baseAddress, encoded.count, &width, &height)
  }
  guard let decoded, width > 0, height > 0 else {
    fatalError("Production encoder emitted an invalid WebP bitstream")
  }
  WebPFree(decoded)
  try encoded.write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
} else {
  var failures = [String]()
  func check(_ condition: Bool, _ message: String) {
    if !condition { failures.append(message) }
  }
  for (name, space, alpha) in [
    ("P3 alpha", CGColorSpace(name: CGColorSpace.displayP3)!, true),
    ("P3 opaque", CGColorSpace(name: CGColorSpace.displayP3)!, false),
    ("sRGB opaque", CGColorSpace(name: CGColorSpace.sRGB)!, false),
    ("gray opaque", CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, false),
  ] {
    let encoded = try WebPImageEncoder.encode(data: png(space: space, alpha: alpha), quality: 100)
    let expectedSpace = space.model == .rgb ? space : CGColorSpace(name: CGColorSpace.sRGB)!
    check(chunk(encoded, named: "ICCP") == expectedSpace.copyICCData()! as Data,
      "\(name): missing or mismatched RGB ICC profile")
    var width: Int32 = 0
    var height: Int32 = 0
    let pixels = encoded.withUnsafeBytes { raw in
      WebPDecodeRGBA(raw.bindMemory(to: UInt8.self).baseAddress, encoded.count, &width, &height)
    }!
    check(width == 32 && height == 32, "\(name): dimensions changed")
    for index in stride(from: 0, to: 32 * 32 * 4, by: 4) {
      if space.model == .rgb {
        check(abs(Int(pixels[index]) - 255) <= 5 &&
              abs(Int(pixels[index + 1]) - 51) <= 5 && Int(pixels[index + 2]) <= 5,
              "\(name): RGB components clipped, reordered, or corrupted")
      } else {
        check(abs(Int(pixels[index]) - Int(pixels[index + 1])) <= 3 &&
              abs(Int(pixels[index + 1]) - Int(pixels[index + 2])) <= 3,
              "\(name): gray developed a color cast")
      }
      check(abs(Int(pixels[index + 3]) - (alpha ? 191 : 255)) <= 1,
        "\(name): alpha changed")
    }
    WebPFree(pixels)
  }
  if failures.isEmpty {
    print("PASS: P3 alpha/opaque, sRGB, gray, ICC payloads, RGB values, dimensions and alpha")
  } else {
    for message in Set(failures).sorted() { print("FAIL: \(message)") }
    exit(1)
  }
}
