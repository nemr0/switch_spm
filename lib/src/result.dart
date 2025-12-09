class Result {
  final bool success;
  final String? message;
  final Object? data;
  final StackTrace? stackTrace;
  Result({
    required this.success,
    required this.message,
    this.stackTrace,
    this.data,
  });

  factory Result.success({String? message, Object? data}) =>
      Result(data: data, success: true, message: message);
  factory Result.failure({String? message, StackTrace? stackTrace}) =>
      Result(success: false, message: message, stackTrace: stackTrace);
}
