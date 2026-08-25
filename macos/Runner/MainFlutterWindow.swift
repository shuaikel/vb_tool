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
