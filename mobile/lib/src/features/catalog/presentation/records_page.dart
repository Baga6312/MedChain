import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class RecordsPage extends ConsumerWidget {
  const RecordsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.records),
      ),
      body: FutureBuilder<List<MedicalRecord>>(
        future: ref.watch(catalogRepositoryProvider).records(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(labels.networkError));
          }
          final records = snapshot.data ?? const <MedicalRecord>[];
          if (records.isEmpty) return Center(child: Text(labels.empty));
          return ListView.builder(
            itemCount: records.length,
            itemBuilder: (context, index) {
              final record = records[index];
              return ListTile(
                leading: const Icon(Icons.description_outlined),
                title: Text(record.title),
                subtitle: Text(record.createdAt),
                onTap: () => context.goNamed(
                  'recordDetail',
                  pathParameters: {'id': '${record.id}'},
                  extra: record,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class RecordDetailPage extends StatelessWidget {
  const RecordDetailPage({
    required this.recordId,
    required this.record,
    super.key,
  });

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
