import 'package:flutter_test/flutter_test.dart';
import 'package:trovara/core/di/service_locator.dart';

void main() {
  test('ServiceLocator.dispose resets chatSourceService instance', () {
    final locator = ServiceLocator();
    final before = locator.chatSourceService;

    locator.dispose();

    final after = locator.chatSourceService;
    expect(identical(before, after), isFalse);

    locator.dispose();
  });
}
