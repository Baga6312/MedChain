import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/services/firestore_repository.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';
import 'package:medchain_mobile/src/shared/widgets/ad_banner.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final uid = FirebaseAuthService().currentUser?.uid;
    final stored = uid == null
        ? const Stream<QuerySnapshot<Map<String, dynamic>>>.empty()
        : ref.watch(firestoreRepositoryProvider).notifications(uid);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.notifications),
      ),
      bottomNavigationBar: const AdBanner(),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(labels.notificationsHint),
          ),
          Expanded(
            child: ValueListenableBuilder<List<Map<String, dynamic>>>(
              valueListenable: PushNotificationService.inbox,
              builder: (context, messages, child) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: stored,
                  builder: (context, snapshot) {
                    final persisted = (snapshot.data?.docs ?? const [])
                        .map((doc) => doc.data())
                        .toList();
                    final all = [
                      ...messages,
                      ...persisted.where(
                        (item) => !messages.any(
                          (message) => message['title'] == item['title'] &&
                              message['body'] == item['body'],
                        ),
                      ),
                    ];
                    if (all.isEmpty) {
                      return Center(child: Text(labels.empty));
                    }
                    return ListView.builder(
                      itemCount: all.length,
                      itemBuilder: (context, index) {
                        final item = all[index];
                        return ListTile(
                          leading: const Icon(Icons.notifications_outlined),
                          title: Text(item['title'] as String? ?? ''),
                          subtitle: Text(item['body'] as String? ?? ''),
                          onTap: () =>
                              context.go(item['screen'] as String? ?? '/home'),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
