import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/home/presentation/home_page.dart';

class TreatmentsPage extends ConsumerStatefulWidget {
  const TreatmentsPage({super.key});

  @override
  ConsumerState<TreatmentsPage> createState() => _TreatmentsPageState();
}

class _TreatmentsPageState extends ConsumerState<TreatmentsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: labels.treatments,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: episodes.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, __) => Center(child: Text(labels.networkError)),
              data: (items) {
                final filtered = items
                    .where((e) => _query.isEmpty || '${e.patientName} ${e.doctorName} ${e.reason} ${e.status}'.toLowerCase().contains(_query))
                    .toList();
                if (filtered.isEmpty) return Center(child: Text(labels.empty));
                return RefreshIndicator(
                  onRefresh: () async => ref.invalidate(episodesProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final episode = filtered[index];
                      return Card(
                        child: ExpansionTile(
                          leading: const Icon(Icons.medical_information_outlined),
                          title: Text(episode.reason.isEmpty ? episode.patientName : episode.reason),
                          subtitle: Text('${episode.patientName} • ${episode.doctorName}'),
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text('Status: ${episode.status}'),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
