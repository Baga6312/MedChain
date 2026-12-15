import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class PatientsPage extends ConsumerStatefulWidget {
  const PatientsPage({super.key});

  @override
  ConsumerState<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends ConsumerState<PatientsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(labels.patients)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: labels.patients,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Patient>>(
              future: ref.watch(catalogRepositoryProvider).patients(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) return Center(child: Text(labels.networkError));
                final items = (snapshot.data ?? const <Patient>[])
                    .where((p) => _query.isEmpty || '${p.name} ${p.phone}'.toLowerCase().contains(_query))
                    .toList()
                  ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                if (items.isEmpty) return Center(child: Text(labels.empty));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final p = items[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundImage: p.avatarUrl.isEmpty ? null : NetworkImage(p.avatarUrl),
                          child: p.avatarUrl.isEmpty ? const Icon(Icons.person_outline) : null,
                        ),
                        title: Text(p.name),
                        subtitle: Text(p.phone.isEmpty ? '-' : p.phone),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PatientDetailPage(patient: p),
                        )),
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

class PatientDetailPage extends StatelessWidget {
  const PatientDetailPage({super.key, required this.patient});
  final Patient patient;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(patient.name)),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: CircleAvatar(
                radius: 44,
                backgroundImage: patient.avatarUrl.isEmpty ? null : NetworkImage(patient.avatarUrl),
                child: patient.avatarUrl.isEmpty ? const Icon(Icons.person_outline, size: 36) : null,
              ),
            ),
            const SizedBox(height: 24),
            Text(patient.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(patient.phone.isEmpty ? '-' : patient.phone, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
