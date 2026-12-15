import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class RecordsPage extends ConsumerStatefulWidget {
  const RecordsPage({super.key});

  @override
  ConsumerState<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends ConsumerState<RecordsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.records),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: labels.records,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<MedicalRecord>>(
              future: ref.watch(catalogRepositoryProvider).records(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) return Center(child: Text(labels.networkError));
                final items = (snapshot.data ?? const <MedicalRecord>[])
                    .where((r) => _query.isEmpty || '${r.title} ${r.content}'.toLowerCase().contains(_query))
                    .toList();
                if (items.isEmpty) return Center(child: Text(labels.empty));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final record = items[index];
                    return Card(
                      child: ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(record.title),
                        subtitle: Text(record.createdAt),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.goNamed(
                          'recordDetail',
                          pathParameters: {'id': '${record.id}'},
                          extra: record,
                        ),
                      ),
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

class RecordDetailPage extends StatelessWidget {
  const RecordDetailPage({required this.recordId, required this.record, super.key});
  final String recordId;
  final MedicalRecord? record;

  @override
  Widget build(BuildContext context) {
    final item = record ??
        MedicalRecord(
          id: int.tryParse(recordId) ?? 0,
          title: recordId,
          content: '',
          createdAt: '',
        );
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home/records'),
        ),
        title: Text(item.title),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Text(item.content.isEmpty ? item.title : item.content),
      ),
    );
  }
}
