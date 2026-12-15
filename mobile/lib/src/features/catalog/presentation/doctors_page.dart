import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class DoctorsPage extends ConsumerStatefulWidget {
  const DoctorsPage({super.key});

  @override
  ConsumerState<DoctorsPage> createState() => _DoctorsPageState();
}

class _DoctorsPageState extends ConsumerState<DoctorsPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(labels.doctors)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: labels.doctors,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Doctor>>(
              future: ref.watch(catalogRepositoryProvider).doctors(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) return Center(child: Text(labels.networkError));
                final items = (snapshot.data ?? const <Doctor>[])
                    .where((d) => _query.isEmpty || '${d.name} ${d.phone} ${d.specialty}'.toLowerCase().contains(_query))
                    .toList()
                  ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                if (items.isEmpty) return Center(child: Text(labels.empty));
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final doctor = items[index];
                    return Card(
                      child: ListTile(
                        leading: Hero(
                          tag: 'doctor-${doctor.id}',
                          child: CircleAvatar(
                            backgroundImage: doctor.avatarUrl.isEmpty ? null : NetworkImage(doctor.avatarUrl),
                            child: doctor.avatarUrl.isEmpty ? const Icon(Icons.medical_services) : null,
                          ),
                        ),
                        title: Text(doctor.name),
                        subtitle: Text(doctor.phone.isEmpty ? '-' : doctor.phone),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.goNamed(
                          'doctorDetail',
                          pathParameters: {'id': '${doctor.id}'},
                          extra: doctor,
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

class DoctorDetailPage extends StatelessWidget {
  const DoctorDetailPage({required this.doctorId, required this.doctor, super.key});

  final String doctorId;
  final Doctor? doctor;

  @override
  Widget build(BuildContext context) {
    final current = doctor ??
        Doctor(id: int.tryParse(doctorId) ?? 0, name: doctorId, specialty: '');
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/doctors'),
        ),
        title: Text(current.name),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Hero(
                tag: 'doctor-${current.id}',
                child: CircleAvatar(
                  radius: 44,
                  backgroundImage: current.avatarUrl.isEmpty ? null : NetworkImage(current.avatarUrl),
                  child: current.avatarUrl.isEmpty ? const Icon(Icons.medical_services, size: 36) : null,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(current.name, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(current.phone.isEmpty ? '-' : current.phone, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}
