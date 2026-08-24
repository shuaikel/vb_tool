final class ToolFailure implements Exception {
  const ToolFailure({
    required this.code,
    required this.message,
    required this.details,
  });

  final String code;
  final String message;
  final Map<String, Object?> details;

  @override
  String toString() {
    return '$code: $message';
  }
}
