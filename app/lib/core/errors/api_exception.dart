/// Every failed API call becomes one of these (see BLUEPRINT.md 5.4).
enum ApiErrorType {
  network,
  unauthorized,
  forbidden,
  notFound,
  conflict,
  validation,
  tooManyAttempts,
  server,
}

class ApiException implements Exception {
  ApiException(
    this.type,
    this.message, {
    this.statusCode,
    Map<String, String>? fieldErrors,
  }) : fieldErrors = fieldErrors ?? const {};

  final ApiErrorType type;

  /// Text that is safe to show to the patient (never raw PHP/SQL output).
  final String message;
  final int? statusCode;

  /// Per-field validation messages from a 422 response (`errors` in the API).
  final Map<String, String> fieldErrors;

  static const networkMessage =
      "Can't reach the clinic server. Check your connection and try again.";
  static const serverMessage =
      'Something went wrong on our side. Please try again.';

  /// Whether a "Try again" button makes sense for this error.
  bool get isRetryable =>
      type == ApiErrorType.network || type == ApiErrorType.server;

  /// The message for one form field, if the server reported one.
  String? fieldError(String field) => fieldErrors[field];

  /// Maps an HTTP error response to an [ApiException].
  ///
  /// The API's own `error` text is written for people, so it is shown for
  /// 4xx responses; 5xx responses always get a generic message.
  factory ApiException.fromResponse(int status, Object? body) {
    String? serverText;
    final fields = <String, String>{};
    if (body is Map) {
      final e = body['error'];
      if (e is String && e.isNotEmpty) serverText = e;
      final errs = body['errors'];
      if (errs is Map) {
        errs.forEach((k, v) {
          if (v != null) fields[k.toString()] = v.toString();
        });
      }
    }

    ApiErrorType type;
    switch (status) {
      case 401:
        type = ApiErrorType.unauthorized;
      case 403:
        type = ApiErrorType.forbidden;
      case 404:
        type = ApiErrorType.notFound;
      case 409:
        type = ApiErrorType.conflict;
      case 422:
        type = ApiErrorType.validation;
      case 429:
        type = ApiErrorType.tooManyAttempts;
      default:
        type = status >= 500 || serverText == null
            ? ApiErrorType.server
            : ApiErrorType.conflict;
    }

    final message = type == ApiErrorType.server
        ? serverMessage
        : (serverText ?? serverMessage);
    return ApiException(type, message, statusCode: status, fieldErrors: fields);
  }

  @override
  String toString() => 'ApiException($type, $statusCode, $message)';
}
