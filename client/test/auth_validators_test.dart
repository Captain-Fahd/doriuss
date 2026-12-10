import 'package:client/auth/auth_validators.dart';
import 'package:flutter_test/flutter_test.dart';

// Mirrors backend RegisterRequest: username 3–32 of [A-Za-z0-9_.], password 8–72.
void main() {
  test('username', () {
    expect(validateUsername('john_doe.1'), isNull);
    expect(validateUsername('ab'), isNotNull);
    expect(validateUsername('a' * 33), isNotNull);
    expect(validateUsername('a' * 32), isNull);
    expect(validateUsername('john doe'), isNotNull);
    expect(validateUsername('john-doe'), isNotNull);
    expect(validateUsername(''), isNotNull);
  });

  test('email', () {
    expect(validateEmail('a@b.c'), isNull);
    expect(validateEmail('nope'), isNotNull);
    expect(validateEmail('@b.c'), isNotNull);
    expect(validateEmail(''), isNotNull);
  });

  test('new password', () {
    expect(validateNewPassword('12345678'), isNull);
    expect(validateNewPassword('1234567'), isNotNull);
    expect(validateNewPassword('x' * 72), isNull);
    expect(validateNewPassword('x' * 73), isNotNull);
  });
}
