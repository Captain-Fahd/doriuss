import 'api_exceptions.dart';

/// One readable line for an error thrown by a repository, for dialogs and snackbars.
///
/// Server field errors read as "Field message." (e.g. "Invite not found."),
/// except permission/membership ones, whose message is already a sentence.
String describeError(Object error) {
  if (error is ApiException && error.fieldErrors.isNotEmpty) {
    final MapEntry(:key, :value) = error.fieldErrors.entries.first;
    final sentence = switch (key) {
      'permission' || 'membership' => value,
      // "currentPassword" -> "current password"
      _ => '${key.replaceAllMapped(RegExp('[A-Z]'), (m) => ' ${m[0]!.toLowerCase()}')} $value',
    };
    return '${sentence[0].toUpperCase()}${sentence.substring(1)}.';
  }
  if (error is AppException) return error.message;
  return 'Something went wrong.';
}
