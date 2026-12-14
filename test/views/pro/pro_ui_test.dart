import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:trovara/core/di/service_locator.dart';
import 'package:trovara/core/provider/in_app_update_provider.dart';
import 'package:trovara/core/storage/secure_key_value_store.dart';
import 'package:trovara/views/pro/paywall_view.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;

  @override
  Future<void> delete(String key) async => _data.remove(key);
}

void main() {
  setUp(() {
    // ignore: invalid_use_of_visible_for_testing_member - intended test-only mock setup
    SharedPreferences.setMockInitialValues({});
    ServiceLocator().setSecureKeyValueStoreForTest(_InMemorySecureStore());
  });

  testWidgets('PaywallView shows close button and dismisses back to caller', (tester) async {
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        GoRoute(
          path: '/home',
          builder: (context, _) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => context.push('/pro/paywall'),
                child: const Text('Open Paywall'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/pro/paywall',
          builder: (_, _) => const PaywallView(),
        ),
      ],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<InAppUpdateProvider>(
        create: (_) => InAppUpdateProvider(),
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Paywall'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('paywall-appbar')), findsOneWidget);
    expect(find.byKey(const ValueKey('paywall-close-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('paywall-purchase-button')), findsOneWidget);
    expect(find.byKey(const ValueKey('main-unlock-pro-banner')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('paywall-close-button')));
    await tester.pumpAndSettle();

    expect(find.text('Open Paywall'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PaywallView shows active banner when Pro is already unlocked', (tester) async {
    await ServiceLocator().proAccessService.unlockPro();

    await tester.pumpWidget(
      ChangeNotifierProvider<InAppUpdateProvider>(
        create: (_) => InAppUpdateProvider(),
        child: const MaterialApp(home: PaywallView()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('paywall-active-banner')), findsOneWidget);
    expect(find.byKey(const ValueKey('paywall-purchase-button')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
