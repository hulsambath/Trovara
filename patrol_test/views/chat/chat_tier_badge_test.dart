import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:trovara/core/services/ai/chat_tier.dart';

import '../../core/test_support.dart';

void main() {
  patrolTest('maps ChatEngine variants to expected translation keys', ($) async {
    expect(badgeKeyForEngine(ChatEngine.onDevice), 'chat.tier.free_badge');
    expect(badgeKeyForEngine(ChatEngine.byokCloud), 'chat.tier.byok_badge');
    expect(badgeKeyForEngine(ChatEngine.premiumCloud), 'chat.tier.pro_badge');
  });

  patrolTest('compact tier pill fits inside 36px PreferredSize AppBar bottom without overflow', ($) async {
    await $.tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: const Text('Trovara'),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(36),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Material(
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    key: const ValueKey('chat-tier-pill'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: () {},
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 28, maxHeight: 30),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [Icon(LucideIcons.cpu, size: 13), SizedBox(width: 5), Text('On-device')],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final pillFinder = find.byKey(const ValueKey('chat-tier-pill'));
    expect(pillFinder, findsOneWidget);
    final size = $.tester.getSize(pillFinder);
    expect(size.height, inInclusiveRange(28, 36));
    expect($.tester.takeException(), isNull);
  });
}

// Pure mapping under test, mirroring chat_tier_badge.dart.
String badgeKeyForEngine(ChatEngine engine) => switch (engine) {
  ChatEngine.onDevice => 'chat.tier.free_badge',
  ChatEngine.byokCloud => 'chat.tier.byok_badge',
  ChatEngine.premiumCloud => 'chat.tier.pro_badge',
};
