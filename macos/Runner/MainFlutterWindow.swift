import Cocoa
import CoreGraphics
import FlutterMacOS
import ImageIO
import StoreKit
import Vision
import libwebp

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
    WebPEncodeChannel.register(with: flutterViewController)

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

      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let payload = try NativeDocumentScanner.scan(
            inputPath: inputPath,
            outputPath: outputPath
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

private enum WebPEncodeChannel {
  static func register(with flutterViewController: FlutterViewController) {
    let channel = FlutterMethodChannel(
      name: "xw_tool/webp",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )

    channel.setMethodCallHandler { call, result in
      guard call.method == "convertImage" else {
        result(FlutterMethodNotImplemented)
        return
      }

      guard
        let arguments = call.arguments as? [String: Any],
        let typedData = arguments["bytes"] as? FlutterStandardTypedData
      else {
        result(
          FlutterError(
            code: "invalid_arguments",
            message: "bytes are required",
            details: nil
          )
        )
        return
      }

      let quality = max(
        0,
        min(100, (arguments["quality"] as? NSNumber)?.floatValue ?? 85)
      )

      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let webp = try WebPImageEncoder.encode(
            data: typedData.data,
            quality: quality
          )
          DispatchQueue.main.async {
            result(FlutterStandardTypedData(bytes: webp))
          }
        } catch {
          DispatchQueue.main.async {
            result(
              FlutterError(
                code: "webp_encode_failed",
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

private enum WebPImageEncoderError: LocalizedError {
  case invalidImage
  case allocationFailed
  case encodeFailed

  var errorDescription: String? {
    switch self {
    case .invalidImage:
      return "无法解码图片"
    case .allocationFailed:
      return "图片位图分配失败"
    case .encodeFailed:
      return "libwebp 编码失败"
    }
  }
}

private enum WebPImageEncoder {
  static func encode(data: Data, quality: Float) throws -> Data {
    guard
      let imageSource = CGImageSourceCreateWithData(data as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil)
        as? [CFString: Any],
      let pixelWidth = properties[kCGImagePropertyPixelWidth] as? Int,
      let pixelHeight = properties[kCGImagePropertyPixelHeight] as? Int,
      pixelWidth > 0,
      pixelHeight > 0
    else {
      throw WebPImageEncoderError.invalidImage
    }

    let hasAlpha = properties[kCGImagePropertyHasAlpha] as? Bool ?? false
    let thumbnailOptions: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: max(pixelWidth, pixelHeight),
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard
      let cgImage = CGImageSourceCreateThumbnailAtIndex(
        imageSource,
        0,
        thumbnailOptions as CFDictionary
      )
    else {
      throw WebPImageEncoderError.invalidImage
    }

    let width = cgImage.width
    let height = cgImage.height
    // Render and tag the encoded RGB values in the same color space. Attaching
    // the source ICC after rendering into DeviceRGB would mislabel the pixels.
    let sourceSpace = cgImage.colorSpace?.model == .indexed
      ? cgImage.colorSpace?.baseColorSpace : cgImage.colorSpace
    let colorSpace: CGColorSpace
    if let sourceSpace, sourceSpace.model == .rgb, sourceSpace.supportsOutput,
      !CGColorSpaceUsesExtendedRange(sourceSpace), sourceSpace.copyICCData() != nil
    {
      colorSpace = sourceSpace
    } else {
      // WebP is 8-bit RGB. Normalize non-RGB or extended-range sources to a
      // defined RGB space instead of carrying an incompatible source profile.
      colorSpace = CGColorSpace(
        name: sourceSpace?.isWideGamutRGB == true
          ? CGColorSpace.displayP3 : CGColorSpace.sRGB
      )!
    }
    guard let profile = colorSpace.copyICCData() else {
      throw WebPImageEncoderError.encodeFailed
    }
    let bytesPerRow = width * 4
    var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
    let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | (
      hasAlpha
        ? CGImageAlphaInfo.premultipliedLast
        : CGImageAlphaInfo.noneSkipLast
    ).rawValue

    let drew = pixels.withUnsafeMutableBytes { raw -> Bool in
      guard
        let base = raw.baseAddress,
        let context = CGContext(
          data: base,
          width: width,
          height: height,
          bitsPerComponent: 8,
          bytesPerRow: bytesPerRow,
          space: colorSpace,
          bitmapInfo: bitmapInfo
        )
      else {
        return false
      }
      context.interpolationQuality = .high
      context.draw(
        cgImage,
        in: CGRect(x: 0, y: 0, width: width, height: height)
      )
      return true
    }
    guard drew else {
      throw WebPImageEncoderError.allocationFailed
    }

    if hasAlpha {
      unpremultiply(&pixels)
    }

    var config = WebPConfig()
    guard
      WebPConfigInitInternal(
        &config,
        WEBP_PRESET_DEFAULT,
        quality,
        Int32(WEBP_ENCODER_ABI_VERSION)
      ) != 0
    else {
      throw WebPImageEncoderError.encodeFailed
    }
    config.lossless = 0
    config.method = 5
    config.thread_level = 1
    config.alpha_quality = 100

    var picture = WebPPicture()
    guard
      WebPPictureInitInternal(&picture, Int32(WEBP_ENCODER_ABI_VERSION)) != 0
    else {
      throw WebPImageEncoderError.encodeFailed
    }
    picture.use_argb = 0
    picture.width = Int32(width)
    picture.height = Int32(height)

    let imported = pixels.withUnsafeMutableBytes { raw -> Int32 in
      guard let base = raw.bindMemory(to: UInt8.self).baseAddress else {
        return 0
      }
      if hasAlpha {
        return WebPPictureImportRGBA(&picture, base, Int32(bytesPerRow))
      }
      return WebPPictureImportRGBX(&picture, base, Int32(bytesPerRow))
    }
    guard imported != 0 else {
      WebPPictureFree(&picture)
      throw WebPImageEncoderError.encodeFailed
    }

    var writer = WebPMemoryWriter()
    WebPMemoryWriterInit(&writer)
    picture.writer = WebPMemoryWrite
    let encoded = withUnsafeMutablePointer(to: &writer) { pointer in
      picture.custom_ptr = UnsafeMutableRawPointer(pointer)
      return WebPEncode(&config, &picture)
    }
    let size = writer.size
    var data: Data?
    if encoded != 0, let memory = writer.mem, size > 0 {
      data = Data(bytes: memory, count: size)
    }
    WebPPictureFree(&picture)
    WebPMemoryWriterClear(&writer)
    guard let data else {
      throw WebPImageEncoderError.encodeFailed
    }
    return try embedColorProfile(profile as Data, in: data)
  }

  private static func embedColorProfile(_ profile: Data, in image: Data) throws -> Data {
    let mux = image.withUnsafeBytes { raw in
      var bytes = WebPData(
        bytes: raw.bindMemory(to: UInt8.self).baseAddress, size: image.count
      )
      return WebPMuxCreate(&bytes, 1)
    }
    guard let mux else { throw WebPImageEncoderError.encodeFailed }
    defer { WebPMuxDelete(mux) }
    let status = profile.withUnsafeBytes { raw in
      var bytes = WebPData(
        bytes: raw.bindMemory(to: UInt8.self).baseAddress, size: profile.count
      )
      return WebPMuxSetChunk(mux, "ICCP", &bytes, 1)
    }
    guard status == WEBP_MUX_OK else { throw WebPImageEncoderError.encodeFailed }
    var output = WebPData()
    defer { WebPDataClear(&output) }
    guard WebPMuxAssemble(mux, &output) == WEBP_MUX_OK, let bytes = output.bytes else {
      throw WebPImageEncoderError.encodeFailed
    }
    return Data(bytes: bytes, count: output.size)
  }

  private static func unpremultiply(_ pixels: inout [UInt8]) {
    var index = 0
    while index + 3 < pixels.count {
      let alpha = Int(pixels[index + 3])
      if alpha == 0 {
        pixels[index] = 0
        pixels[index + 1] = 0
        pixels[index + 2] = 0
      } else if alpha < 255 {
        let scale = 255.0 / Double(alpha)
        for offset in 0..<3 {
          let value = Double(pixels[index + offset]) * scale
          pixels[index + offset] = UInt8(min(255, Int(value.rounded())))
        }
      }
      index += 4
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
