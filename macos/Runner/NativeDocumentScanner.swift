import Cocoa
import CoreImage
import ImageIO
import Vision

enum NativeDocumentScanner {
  static func scan(inputPath: String, outputPath: String) throws -> [String: Any] {
    let startTime = Date()
    let inputURL = URL(fileURLWithPath: inputPath)
    let outputURL = URL(fileURLWithPath: outputPath)
    guard FileManager.default.fileExists(atPath: inputURL.path) else {
      throw NativeDocumentScannerError.imageNotFound(inputPath)
    }
    guard let rawImage = CIImage(contentsOf: inputURL) else {
      throw NativeDocumentScannerError.imageLoadFailed(inputPath)
    }

    let source = rawImage.oriented(imageOrientation(for: inputURL))
    try FileManager.default.createDirectory(
      at: outputURL.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    let stageDirectory = outputURL.deletingLastPathComponent().appendingPathComponent(
      "\(outputURL.deletingPathExtension().lastPathComponent)_stages",
      isDirectory: true
    )
    try FileManager.default.createDirectory(at: stageDirectory, withIntermediateDirectories: true)

    var stages = [[String: String]]()
    func saveStage(_ image: CIImage, label: String, index: Int) throws {
      let fileURL = stageDirectory.appendingPathComponent(
        String(format: "%02d_%@.jpg", index, label)
      )
      try write(image: image, to: fileURL)
      stages.append(["label": label, "path": fileURL.path])
    }

    try saveStage(source, label: "original", index: 1)
    let grayscale = grayscale(source)
    try saveStage(grayscale, label: "grayscale", index: 2)
    let blurred = blur(grayscale, croppedTo: source.extent)
    try saveStage(blurred, label: "blurred", index: 3)
    let edgeImage = edges(blurred, croppedTo: source.extent)
    try saveStage(edgeImage, label: "edges", index: 4)

    let rectangle = try detectDocumentRectangle(in: source)
    if let rectangle {
      try saveStage(drawQuadrilateral(over: source, rectangle: rectangle), label: "contour", index: 5)
    } else {
      try saveStage(source, label: "contour", index: 5)
    }

    let corrected = rectangle.map { perspectiveCorrect(source, rectangle: $0) } ?? source
    try saveStage(corrected, label: "corrected", index: 6)
    let enhanced = enhance(corrected)
    try write(image: enhanced, to: outputURL)
    stages.append(["label": "enhanced", "path": outputURL.path])

    let rendered = try renderedImage(enhanced)
    return [
      "inputPath": inputPath,
      "outputPath": outputPath,
      "wasDocumentDetected": rectangle != nil,
      "confidence": rectangle.map { Double($0.confidence) } ?? 0,
      "processingTimeMs": Int(Date().timeIntervalSince(startTime) * 1_000),
      "width": rendered.width,
      "height": rendered.height,
      "stages": stages,
    ]
  }

  private static func grayscale(_ image: CIImage) -> CIImage {
    let filter = CIFilter(name: "CIColorControls")!
    filter.setValue(image, forKey: kCIInputImageKey)
    filter.setValue(0, forKey: kCIInputSaturationKey)
    filter.setValue(0, forKey: kCIInputBrightnessKey)
    filter.setValue(1, forKey: kCIInputContrastKey)
    return filter.outputImage ?? image
  }

  private static func blur(_ image: CIImage, croppedTo extent: CGRect) -> CIImage {
    let filter = CIFilter(name: "CIGaussianBlur")!
    filter.setValue(image, forKey: kCIInputImageKey)
    filter.setValue(1.0, forKey: kCIInputRadiusKey)
    return (filter.outputImage ?? image).cropped(to: extent)
  }

  private static func edges(_ image: CIImage, croppedTo extent: CGRect) -> CIImage {
    let edgeFilter = CIFilter(name: "CIEdges")!
    edgeFilter.setValue(image, forKey: kCIInputImageKey)
    edgeFilter.setValue(1.0, forKey: kCIInputIntensityKey)
    let edgeImage = edgeFilter.outputImage ?? image

    let invert = CIFilter(name: "CIColorInvert")!
    invert.setValue(edgeImage, forKey: kCIInputImageKey)
    let inverted = invert.outputImage ?? edgeImage

    let contrast = CIFilter(name: "CIColorControls")!
    contrast.setValue(inverted, forKey: kCIInputImageKey)
    contrast.setValue(0, forKey: kCIInputSaturationKey)
    contrast.setValue(0.1, forKey: kCIInputBrightnessKey)
    contrast.setValue(4.0, forKey: kCIInputContrastKey)
    return (contrast.outputImage ?? inverted).cropped(to: extent)
  }

  private static func detectDocumentRectangle(in image: CIImage) throws -> VNRectangleObservation? {
    let detectionImage = detectionEnhancement(image)
    let candidates = try detectRectangles(in: image) + detectRectangles(in: detectionImage, suppressErrors: true)
    return candidates.max { rectangleScore($0) < rectangleScore($1) }
  }

  private static func detectRectangles(
    in image: CIImage,
    suppressErrors: Bool = false
  ) throws -> [VNRectangleObservation] {
    var observations = [VNRectangleObservation]()
    var callbackError: Error?
    let request = VNDetectRectanglesRequest { request, error in
      callbackError = error
      observations = request.results as? [VNRectangleObservation] ?? []
    }
    request.maximumObservations = 8
    request.minimumConfidence = 0.22
    request.minimumSize = 0.08
    request.minimumAspectRatio = 0.12
    request.maximumAspectRatio = 2.4
    request.quadratureTolerance = 35

    do {
      try VNImageRequestHandler(ciImage: image, orientation: .up, options: [:]).perform([request])
      if let callbackError { throw callbackError }
      return observations
    } catch {
      if suppressErrors { return [] }
      throw error
    }
  }

  private static func detectionEnhancement(_ image: CIImage) -> CIImage {
    let controls = CIFilter(name: "CIColorControls")!
    controls.setValue(image, forKey: kCIInputImageKey)
    controls.setValue(0, forKey: kCIInputSaturationKey)
    controls.setValue(0.02, forKey: kCIInputBrightnessKey)
    controls.setValue(1.45, forKey: kCIInputContrastKey)
    let contrasted = controls.outputImage ?? image

    let sharpen = CIFilter(name: "CISharpenLuminance")!
    sharpen.setValue(contrasted, forKey: kCIInputImageKey)
    sharpen.setValue(0.45, forKey: kCIInputSharpnessKey)
    return sharpen.outputImage ?? contrasted
  }

  private static func rectangleScore(_ rectangle: VNRectangleObservation) -> Double {
    let box = rectangle.boundingBox
    let width = Double(box.width)
    let height = Double(box.height)
    let area = width * height
    let centerDistance = hypot(Double(box.midX) - 0.5, Double(box.midY) - 0.5)
    let coverage = min(max((area - 0.05) / 0.65, 0), 1)
    let center = max(0, 1 - centerDistance * 1.8)
    let aspect = max(width / max(height, 0.001), height / max(width, 0.001))
    let aspectScore = max(0, 1 - max(0, aspect - 1.7) / 1.8)
    return Double(rectangle.confidence) * 0.48 + coverage * 0.30 + center * 0.14 + aspectScore * 0.08
  }

  private static func perspectiveCorrect(_ image: CIImage, rectangle: VNRectangleObservation) -> CIImage {
    let filter = CIFilter(name: "CIPerspectiveCorrection")!
    let extent = image.extent
    filter.setValue(image, forKey: kCIInputImageKey)
    filter.setValue(CIVector(cgPoint: imagePoint(rectangle.topLeft, extent: extent)), forKey: "inputTopLeft")
    filter.setValue(CIVector(cgPoint: imagePoint(rectangle.topRight, extent: extent)), forKey: "inputTopRight")
    filter.setValue(CIVector(cgPoint: imagePoint(rectangle.bottomRight, extent: extent)), forKey: "inputBottomRight")
    filter.setValue(CIVector(cgPoint: imagePoint(rectangle.bottomLeft, extent: extent)), forKey: "inputBottomLeft")
    return filter.outputImage ?? image
  }

  private static func enhance(_ image: CIImage) -> CIImage {
    let gamma = CIFilter(name: "CIGammaAdjust")!
    gamma.setValue(image, forKey: kCIInputImageKey)
    gamma.setValue(0.9, forKey: "inputPower")
    var result = gamma.outputImage ?? image

    if let clahe = CIFilter(name: "CICLAHE"), clahe.inputKeys.contains("inputTileGridSize") {
      clahe.setValue(result, forKey: kCIInputImageKey)
      clahe.setValue(CIVector(x: 12, y: 12), forKey: "inputTileGridSize")
      clahe.setValue(2.0, forKey: "inputClipLimit")
      result = clahe.outputImage ?? result
    }

    let sharpen = CIFilter(name: "CISharpenLuminance")!
    sharpen.setValue(result, forKey: kCIInputImageKey)
    sharpen.setValue(0.6, forKey: kCIInputSharpnessKey)
    result = sharpen.outputImage ?? result

    let noise = CIFilter(name: "CINoiseReduction")!
    noise.setValue(result, forKey: kCIInputImageKey)
    noise.setValue(0.02, forKey: "inputNoiseLevel")
    noise.setValue(0.4, forKey: kCIInputSharpnessKey)
    return noise.outputImage ?? result
  }

  private static func drawQuadrilateral(over image: CIImage, rectangle: VNRectangleObservation) -> CIImage {
    guard let cgImage = try? renderedImage(image),
          let context = CGContext(
            data: nil,
            width: cgImage.width,
            height: cgImage.height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          )
    else { return image }
    let bounds = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
    context.draw(cgImage, in: bounds)
    let points = [rectangle.topLeft, rectangle.topRight, rectangle.bottomRight, rectangle.bottomLeft]
      .map { imagePoint($0, extent: bounds) }
    context.setStrokeColor(NSColor.systemGreen.cgColor)
    context.setLineWidth(4)
    context.move(to: points[0])
    for point in points.dropFirst() { context.addLine(to: point) }
    context.closePath()
    context.strokePath()
    context.setFillColor(NSColor.systemGreen.cgColor)
    for point in points {
      context.fillEllipse(in: CGRect(x: point.x - 6, y: point.y - 6, width: 12, height: 12))
    }
    guard let overlay = context.makeImage() else { return image }
    return CIImage(cgImage: overlay)
  }

  private static func imagePoint(_ point: CGPoint, extent: CGRect) -> CGPoint {
    CGPoint(x: extent.origin.x + point.x * extent.width, y: extent.origin.y + point.y * extent.height)
  }

  private static func write(image: CIImage, to url: URL) throws {
    let representation = NSBitmapImageRep(cgImage: try renderedImage(image))
    let type: NSBitmapImageRep.FileType = ["jpg", "jpeg"].contains(url.pathExtension.lowercased()) ? .jpeg : .png
    let properties: [NSBitmapImageRep.PropertyKey: Any] = type == .jpeg ? [.compressionFactor: 0.92] : [:]
    guard let data = representation.representation(using: type, properties: properties) else {
      throw NativeDocumentScannerError.imageEncodeFailed
    }
    try data.write(to: url, options: .atomic)
  }

  private static func renderedImage(_ image: CIImage) throws -> CGImage {
    guard let rendered = CIContext().createCGImage(image, from: image.extent) else {
      throw NativeDocumentScannerError.imageEncodeFailed
    }
    return rendered
  }

  private static func imageOrientation(for url: URL) -> CGImagePropertyOrientation {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let raw = properties[kCGImagePropertyOrientation] as? UInt32,
          let orientation = CGImagePropertyOrientation(rawValue: raw)
    else { return .up }
    return orientation
  }
}

private enum NativeDocumentScannerError: LocalizedError {
  case imageNotFound(String)
  case imageLoadFailed(String)
  case imageEncodeFailed

  var errorDescription: String? {
    switch self {
    case .imageNotFound(let path): return "图片不存在：\(path)"
    case .imageLoadFailed(let path): return "无法读取图片：\(path)"
    case .imageEncodeFailed: return "文档纠偏图片编码失败"
    }
  }
}
