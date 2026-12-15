import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/home/presentation/home_page.dart';

class TreatmentsPage extends ConsumerWidget {
  const TreatmentsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final episodes = ref.watch(episodesProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.treatments),
      ),
      body: episodes.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => Center(child: Text(labels.networkError)),
        data: (items) {
          if (items.isEmpty) return Center(child: Text(labels.empty));
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(episodesProvider),
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final episode = items[index];
                return ExpansionTile(
                  leading: const Icon(Icons.medical_information_outlined),
                  title: Text(episode.patientName),
                  subtitle: Text(episode.reason),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${labels.doctors}: ${episode.doctorName}'),
                          Text(episode.status),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}
