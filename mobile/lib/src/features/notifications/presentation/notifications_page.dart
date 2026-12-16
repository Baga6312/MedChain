import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/shared/network/api_client.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';
import 'package:medchain_mobile/src/shared/widgets/ad_banner.dart';

final notificationsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final client = ref.watch(apiClientProvider);
  final response = await client.get<List<dynamic>>('/notifications/');
  return (response.data ?? const []).whereType<Map<String, dynamic>>().toList();
});

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final backend = ref.watch(notificationsProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.notifications),
      ),
      bottomNavigationBar: const AdBanner(),
      body: ValueListenableBuilder<List<Map<String, dynamic>>>(
        valueListenable: PushNotificationService.inbox,
        builder: (context, messages, _) {
          return backend.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => Center(child: Text(labels.error)),
            data: (items) {
              final all = [
                ...messages,
                ...items.where((item) => !messages.any((m) => m['title'] == item['title'] && m['body'] == item['body'])),
              ];
              if (all.isEmpty) return Center(child: Text(labels.empty));
              return RefreshIndicator(
                onRefresh: () => ref.refresh(notificationsProvider.future),
                child: ListView.separated(
                  itemCount: all.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = all[index];
                    return ListTile(
                      leading: const Icon(Icons.notifications_outlined),
                      title: Text(item['title'] as String? ?? ''),
                      subtitle: Text(item['body'] as String? ?? ''),
                      onTap: () => context.go(item['screen'] as String? ?? '/home'),
                    );
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
