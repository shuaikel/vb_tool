part of '../main.dart';

class AppleSkuLookupService {
  static const _channel = MethodChannel('xw_tool/storekit');

  Future<AppleSkuLookupResult> lookup(List<String> productIds) async {
    if (productIds.isEmpty) {
      throw const FormatException('SKU 列表不能为空');
    }

    final response = await _channel.invokeMethod<Object?>('lookupProducts', {
      'productIds': productIds,
    });
    if (response is! List) {
      throw const FormatException('StoreKit 返回数据格式不正确');
    }

    return AppleSkuLookupResult(
      items: [
        for (final item in response)
          if (item is Map) AppleSkuInfo.fromJson(item),
      ],
    );
  }
}
