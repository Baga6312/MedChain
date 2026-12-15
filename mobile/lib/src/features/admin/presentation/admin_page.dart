import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';

class AdminPage extends ConsumerWidget {
  const AdminPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final role = ref.watch(sessionProvider).valueOrNull?.role;
    if (role != 'admin') {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
          ),
          title: Text(labels.admin),
        ),
        body: Center(child: Text(labels.error)),
      );
    }
    final cards = [
      (Icons.people_outline, labels.doctors),
      (Icons.fact_check_outlined, labels.treatments),
      (Icons.shield_outlined, labels.integrity),
    ];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.admin),
      ),
      body: GridView.count(
        crossAxisCount: 2,
        padding: const EdgeInsets.all(16),
        children: [
          for (final card in cards)
            Card(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(card.$1, size: 40),
                  const SizedBox(height: 8),
                  Text(card.$2),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
