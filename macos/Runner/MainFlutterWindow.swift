import Cocoa
import FlutterMacOS
import StoreKit
import Vision

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    StoreKitLookupChannel.register(with: flutterViewController)
    VisionOcrChannel.register(with: flutterViewController)
    ImageDeskewChannel.register(with: flutterViewController)

    super.awakeFromNib()
  }
}

private enum ImageDeskewChannel {
  static func register(with flutterViewController: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "xw_tool/image_deskew",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )

    channel.setMethodCallHandler { call, result in
      guard call.method == "deskew" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard
        let arguments = call.arguments as? [String: Any],
        let inputPath = arguments["inputPath"] as? String,
        let outputPath = arguments["outputPath"] as? String
      else {
        result(
          FlutterError(
            code: "invalid_arguments",
            message: "inputPath and outputPath are required",
            details: nil
          )
        )
        return
      }

      let method = (arguments["method"] as? String) ?? "contour"
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let payload = try NativeImageDeskewer.deskew(
            inputPath: inputPath,
            outputPath: outputPath,
            method: method
          )
          DispatchQueue.main.async {
            result(payload)
          }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "image_deskew_failed",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    }
  }
}

private enum NativeImageDeskewer {
  static func deskew(
    inputPath: String,
    outputPath: String,
    method: String
  ) throws -> [String: Any] {
    let inputURL = URL(fileURLWithPath: inputPath)
    let outputURL = URL(fileURLWithPath: outputPath)
    guard FileManager.default.fileExists(atPath: inputURL.path) else {
      throw ImageDeskewError.imageNotFound(inputPath)
    }
    guard let image = NSImage(contentsOf: inputURL),
          let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    else {
      throw ImageDeskewError.imageLoadFailed(inputPath)
    }

    try FileManager.default.createDirectory(
      at: outputURL.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    let gray = try NativeDeskewGrayImage(cgImage: cgImage)
    let angle = method == "hough"
      ? estimateHoughAngle(gray: gray)
      : estimateContourAngle(gray: gray)
    let rotated = try rotate(cgImage: cgImage, angleDegrees: -angle)
    try write(cgImage: rotated, outputURL: outputURL)

    return [
      "inputPath": inputPath,
      "outputPath": outputPath,
      "method": method,
      "backend": "native",
      "angle": angle,
      "width": rotated.width,
      "height": rotated.height,
    ]
  }

  private static func estimateContourAngle(gray: NativeDeskewGrayImage) -> Double {
    let threshold = gray.otsuThreshold()
    let foregroundUsesDark = gray.darkCount(threshold: threshold) <= gray.values.count * 4 / 5
    let sampleStep = max(1, Int(sqrt(Double(gray.values.count) / 20_000)))
    var n = 0.0
    var sumX = 0.0
    var sumY = 0.0
    var sumXY = 0.0
    var sumX2 = 0.0

    var y = 0
    while y < gray.height {
      var x = 0
      while x < gray.width {
        let value = gray.value(x: x, y: y)
        let foreground = foregroundUsesDark ? value <= threshold : value > threshold
        if foreground {
          let dx = Double(x)
          let dy = Double(y)
          n += 1
          sumX += dx
          sumY += dy
          sumXY += dx * dy
          sumX2 += dx * dx
        }
        x += sampleStep
      }
      y += sampleStep
    }

    let denominator = n * sumX2 - sumX * sumX
    if n < 2 || abs(denominator) < 0.0001 {
      return 0
    }
    let slope = (n * sumXY - sumX * sumY) / denominator
    return normalizeAngle(atan(slope) * 180 / Double.pi)
  }

  private static func estimateHoughAngle(gray: NativeDeskewGrayImage) -> Double {
    let threshold = gray.otsuThreshold()
    let foregroundUsesDark = gray.darkCount(threshold: threshold) <= gray.values.count * 4 / 5
    let sampleStep = max(1, Int(sqrt(Double(gray.values.count) / 30_000)))
    var edges: [(x: Int, y: Int)] = []

    var y = 1
    while y < gray.height - 1 {
      var x = 1
      while x < gray.width - 1 {
        let value = gray.value(x: x, y: y)
        let foreground = foregroundUsesDark ? value <= threshold : value > threshold
        if foreground {
          let gx =
            -Int(gray.value(x: x - 1, y: y - 1)) -
            2 * Int(gray.value(x: x - 1, y: y)) -
            Int(gray.value(x: x - 1, y: y + 1)) +
            Int(gray.value(x: x + 1, y: y - 1)) +
            2 * Int(gray.value(x: x + 1, y: y)) +
            Int(gray.value(x: x + 1, y: y + 1))
          let gy =
            -Int(gray.value(x: x - 1, y: y - 1)) -
            2 * Int(gray.value(x: x, y: y - 1)) -
            Int(gray.value(x: x + 1, y: y - 1)) +
            Int(gray.value(x: x - 1, y: y + 1)) +
            2 * Int(gray.value(x: x, y: y + 1)) +
            Int(gray.value(x: x + 1, y: y + 1))
          if gx * gx + gy * gy >= 80 * 80 {
            edges.append((x: x, y: y))
          }
        }
        x += sampleStep
      }
      y += sampleStep
    }

    if edges.count < 8 {
      return estimateContourAngle(gray: gray)
    }

    let diagonal = sqrt(Double(gray.width * gray.width + gray.height * gray.height))
    let histogramSize = Int(ceil(diagonal * 2)) + 3
    let offset = diagonal
    var bestScore = -1.0
    var bestAngle = 0.0

    var angle = -30.0
    while angle <= 30.0001 {
      let radians = angle * Double.pi / 180
      let sinA = sin(radians)
      let cosA = cos(radians)
      var histogram = Array(repeating: UInt16(0), count: histogramSize)

      for edge in edges {
        let projectedRow = Double(edge.y) * cosA - Double(edge.x) * sinA
        let bin = Int(round(projectedRow + offset))
        if bin >= 0 && bin < histogram.count {
          histogram[bin] += 1
        }
      }

      var score = 0.0
      for count in histogram where count > 1 {
        let value = Double(count)
        score += value * value
      }
      if score > bestScore {
        bestScore = score
        bestAngle = angle
      }
      angle += 0.5
    }

    return normalizeAngle(bestAngle)
  }

  private static func rotate(cgImage: CGImage, angleDegrees: Double) throws -> CGImage {
    let radians = angleDegrees * Double.pi / 180
    let width = CGFloat(cgImage.width)
    let height = CGFloat(cgImage.height)
    let rotatedRect = CGRect(x: 0, y: 0, width: width, height: height)
      .applying(CGAffineTransform(rotationAngle: CGFloat(radians)))
    let outputWidth = Int(ceil(abs(rotatedRect.width)))
    let outputHeight = Int(ceil(abs(rotatedRect.height)))

    guard let context = CGContext(
      data: nil,
      width: outputWidth,
      height: outputHeight,
      bitsPerComponent: 8,
      bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
      throw ImageDeskewError.imageEncodeFailed
    }

    context.setFillColor(NSColor.white.cgColor)
    context.fill(CGRect(x: 0, y: 0, width: outputWidth, height: outputHeight))
    context.translateBy(x: CGFloat(outputWidth) / 2, y: CGFloat(outputHeight) / 2)
    context.rotate(by: CGFloat(radians))
    context.draw(
      cgImage,
      in: CGRect(x: -width / 2, y: -height / 2, width: width, height: height)
    )

    guard let rotated = context.makeImage() else {
      throw ImageDeskewError.imageEncodeFailed
    }
    return rotated
  }

  private static func write(cgImage: CGImage, outputURL: URL) throws {
    let rep = NSBitmapImageRep(cgImage: cgImage)
    let lower = outputURL.pathExtension.lowercased()
    let type: NSBitmapImageRep.FileType = lower == "jpg" || lower == "jpeg" ? .jpeg : .png
    let properties: [NSBitmapImageRep.PropertyKey: Any] = type == .jpeg
      ? [.compressionFactor: 0.95]
      : [:]
    guard let data = rep.representation(using: type, properties: properties) else {
      throw ImageDeskewError.imageEncodeFailed
    }
    try data.write(to: outputURL)
  }

  private static func normalizeAngle(_ angle: Double) -> Double {
    var normalized = angle
    while normalized <= -45 {
      normalized += 90
    }
    while normalized > 45 {
      normalized -= 90
    }
    return normalized
  }
}

private struct NativeDeskewGrayImage {
  let width: Int
  let height: Int
  let values: [UInt8]

  init(cgImage: CGImage) throws {
    let maxSide = 900.0
    let sourceWidth = cgImage.width
    let sourceHeight = cgImage.height
    let scale = min(1.0, maxSide / Double(max(sourceWidth, sourceHeight)))
    let targetWidth = max(1, Int(round(Double(sourceWidth) * scale)))
    let targetHeight = max(1, Int(round(Double(sourceHeight) * scale)))

    var rgba = Array(repeating: UInt8(255), count: targetWidth * targetHeight * 4)
    try rgba.withUnsafeMutableBytes { buffer in
      guard let baseAddress = buffer.baseAddress,
            let context = CGContext(
              data: baseAddress,
              width: targetWidth,
              height: targetHeight,
              bitsPerComponent: 8,
              bytesPerRow: targetWidth * 4,
              space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
      else {
        throw ImageDeskewError.imageLoadFailed("")
      }

      context.draw(cgImage, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
    }
    var gray = Array(repeating: UInt8(0), count: targetWidth * targetHeight)
    for index in 0..<(targetWidth * targetHeight) {
      let offset = index * 4
      let r = Double(rgba[offset])
      let g = Double(rgba[offset + 1])
      let b = Double(rgba[offset + 2])
      gray[index] = UInt8(max(0, min(255, Int(round(0.299 * r + 0.587 * g + 0.114 * b)))))
    }
    width = targetWidth
    height = targetHeight
    values = gray
  }

  func value(x: Int, y: Int) -> UInt8 {
    values[y * width + x]
  }

  func darkCount(threshold: Int) -> Int {
    values.reduce(0) { partial, value in
      partial + (Int(value) <= threshold ? 1 : 0)
    }
  }

  func otsuThreshold() -> Int {
    var histogram = Array(repeating: 0, count: 256)
    for value in values {
      histogram[Int(value)] += 1
    }

    let total = values.count
    var sum = 0.0
    for index in 0..<histogram.count {
      sum += Double(index * histogram[index])
    }

    var backgroundWeight = 0
    var backgroundSum = 0.0
    var bestVariance = -1.0
    var threshold = 127
    for index in 0..<histogram.count {
      backgroundWeight += histogram[index]
      if backgroundWeight == 0 {
        continue
      }

      let foregroundWeight = total - backgroundWeight
      if foregroundWeight == 0 {
        break
      }

      backgroundSum += Double(index * histogram[index])
      let backgroundMean = backgroundSum / Double(backgroundWeight)
      let foregroundMean = (sum - backgroundSum) / Double(foregroundWeight)
      let variance =
        Double(backgroundWeight) *
        Double(foregroundWeight) *
        pow(backgroundMean - foregroundMean, 2)
      if variance > bestVariance {
        bestVariance = variance
        threshold = index
      }
    }
    return threshold
  }
}

private enum ImageDeskewError: LocalizedError {
  case imageNotFound(String)
  case imageLoadFailed(String)
  case imageEncodeFailed

  var errorDescription: String? {
    switch self {
    case .imageNotFound(let path):
      return "图片不存在：\(path)"
    case .imageLoadFailed(let path):
      return path.isEmpty ? "无法读取图片" : "无法读取图片：\(path)"
    case .imageEncodeFailed:
      return "纠偏图片编码失败"
    }
  }
}

private enum VisionOcrChannel {
  static func register(with flutterViewController: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "xw_tool/ocr",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )

    channel.setMethodCallHandler { call, result in
      guard call.method == "recognizeText" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard
        let arguments = call.arguments as? [String: Any],
        let imagePath = arguments["imagePath"] as? String
      else {
        result(
          FlutterError(
            code: "invalid_arguments",
            message: "imagePath is required",
            details: nil
          )
        )
        return
      }

      let recognitionLevel = (arguments["recognitionLevel"] as? String) ?? "accurate"
      let languages = arguments["recognitionLanguages"] as? [String] ?? []
      let usesLanguageCorrection = (arguments["usesLanguageCorrection"] as? Bool) ?? true

      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let payload = try VisionOcrRecognizer.recognize(
            imagePath: imagePath,
            recognitionLevel: recognitionLevel,
            recognitionLanguages: languages,
            usesLanguageCorrection: usesLanguageCorrection
          )
          DispatchQueue.main.async {
            result(payload)
          }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "ocr_failed",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    }
  }
}

private enum VisionOcrRecognizer {
  static func recognize(
    imagePath: String,
    recognitionLevel: String,
    recognitionLanguages: [String],
    usesLanguageCorrection: Bool
  ) throws -> [String: Any] {
    let imageURL = URL(fileURLWithPath: imagePath)
    guard FileManager.default.fileExists(atPath: imageURL.path) else {
      throw VisionOcrError.imageNotFound(imagePath)
    }
    guard let image = NSImage(contentsOf: imageURL) else {
      throw VisionOcrError.imageLoadFailed(imagePath)
    }
    guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
      throw VisionOcrError.imageLoadFailed(imagePath)
    }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = recognitionLevel == "fast" ? .fast : .accurate
    request.usesLanguageCorrection = usesLanguageCorrection
    if !recognitionLanguages.isEmpty {
      request.recognitionLanguages = recognitionLanguages
    }

    let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
    let startTime = Date()
    try handler.perform([request])
    let processingTimeMs = Date().timeIntervalSince(startTime) * 1000

    let width = Double(cgImage.width)
    let height = Double(cgImage.height)
    let observations = request.results ?? []
    let boxes = observations.compactMap { observation -> [String: Any]? in
      guard let candidate = observation.topCandidates(1).first else {
        return nil
      }
      let rect = observation.boundingBox
      let x = rect.minX * width
      let y = (1 - rect.maxY) * height
      let w = rect.width * width
      let h = rect.height * height
      return [
        "text": candidate.string,
        "x": x,
        "y": y,
        "w": w,
        "h": h,
        "rect": [
          "topLeft_x": x,
          "topLeft_y": y,
          "topRight_x": x + w,
          "topRight_y": y,
          "bottomRight_x": x + w,
          "bottomRight_y": y + h,
          "bottomLeft_x": x,
          "bottomLeft_y": y + h,
        ],
      ]
    }

    let text = boxes.compactMap { $0["text"] as? String }.joined(separator: "\n")
    return [
      "success": true,
      "message": "OCR completed successfully",
      "ocr_result": text,
      "image_width": width,
      "image_height": height,
      "processing_time_ms": processingTimeMs,
      "ocr_boxes": boxes,
    ]
  }
}

private enum VisionOcrError: LocalizedError {
  case imageNotFound(String)
  case imageLoadFailed(String)

  var errorDescription: String? {
    switch self {
    case .imageNotFound(let path):
      return "图片不存在：\(path)"
    case .imageLoadFailed(let path):
      return "无法读取图片：\(path)"
    }
  }
}

private enum StoreKitLookupChannel {
  static func register(with flutterViewController: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "xw_tool/storekit",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )

    channel.setMethodCallHandler { call, result in
      guard call.method == "lookupProducts" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard
        let arguments = call.arguments as? [String: Any],
        let productIds = arguments["productIds"] as? [String]
      else {
        result(
          FlutterError(
            code: "invalid_arguments",
            message: "productIds must be a string array",
            details: nil
          )
        )
        return
      }

      guard #available(macOS 12.0, *) else {
        result(
          FlutterError(
            code: "storekit_unavailable",
            message: "StoreKit 2 requires macOS 12.0 or later",
            details: nil
          )
        )
        return
      }

      Task {
        do {
          let products = try await StoreKitProductLookup.lookup(productIds)
          DispatchQueue.main.async {
            result(products)
          }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "storekit_lookup_failed",
                message: error.localizedDescription,
                details: nil
              )
            )
          }
        }
      }
    }
  }
}

@available(macOS 12.0, *)
private enum StoreKitProductLookup {
  static func lookup(_ productIds: [String]) async throws -> [[String: Any]] {
    let products = try await Product.products(for: productIds)
    let productMap = Dictionary(uniqueKeysWithValues: products.map { ($0.id, serialize($0)) })
    return productIds.map { productMap[$0] ?? ["id": $0, "found": false] }
  }

  private static func serialize(_ product: Product) -> [String: Any] {
    var payload: [String: Any] = [
      "id": product.id,
      "found": true,
      "displayName": product.displayName,
      "description": product.description,
      "displayPrice": product.displayPrice,
      "price": product.price.description,
      "type": productType(product.type),
      "isFamilyShareable": product.isFamilyShareable,
    ]

    if let subscription = product.subscription {
      payload["subscriptionPeriod"] = [
        "value": subscription.subscriptionPeriod.value,
        "unit": subscriptionPeriodUnit(subscription.subscriptionPeriod.unit),
      ]
      payload["subscriptionGroupID"] = subscription.subscriptionGroupID
    }

    return payload
  }

  private static func productType(_ type: Product.ProductType) -> String {
    switch type {
    case .consumable:
      return "consumable"
    case .nonConsumable:
      return "nonConsumable"
    case .nonRenewable:
      return "nonRenewing"
    case .autoRenewable:
      return "autoRenewable"
    default:
      return String(describing: type)
    }
  }

  private static func subscriptionPeriodUnit(_ unit: Product.SubscriptionPeriod.Unit) -> String {
    switch unit {
    case .day:
      return "day"
    case .week:
      return "week"
    case .month:
      return "month"
    case .year:
      return "year"
    default:
      return String(describing: unit)
    }
  }
}
