import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class DoctorsPage extends ConsumerWidget {
  const DoctorsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(labels.doctors)),
      body: FutureBuilder<List<Doctor>>(
        future: ref.watch(catalogRepositoryProvider).doctors(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(labels.networkError));
          }
          final doctors = snapshot.data ?? const <Doctor>[];
          if (doctors.isEmpty) return Center(child: Text(labels.empty));
          return ListView.builder(
            itemCount: doctors.length,
            itemBuilder: (context, index) {
              final doctor = doctors[index];
              return ListTile(
                leading: Hero(
                  tag: 'doctor-${doctor.id}',
                  child: CircleAvatar(
                    backgroundImage: doctor.avatarUrl.isEmpty ? null : NetworkImage(doctor.avatarUrl),
                    child: doctor.avatarUrl.isEmpty ? const Icon(Icons.medical_services) : null,
                  ),
                ),
                title: Text(doctor.name),
                subtitle: Text(doctor.specialty),
                trailing: Text(labels.viewDetails),
                onTap: () => context.goNamed(
                  'doctorDetail',
                  pathParameters: {'id': '${doctor.id}'},
                  extra: doctor,
                ),
              );
            },
          );
        },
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
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: Hero(
              tag: 'doctor-${current.id}',
              child: CircleAvatar(
                radius: 60,
                backgroundImage: current.avatarUrl.isEmpty ? null : NetworkImage(current.avatarUrl),
                child: current.avatarUrl.isEmpty ? const Icon(Icons.medical_services, size: 48) : null,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(current.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(current.specialty),
        ],
      ),
    );
  }
}
