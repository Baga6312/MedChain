import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class PatientsPage extends ConsumerWidget {
  const PatientsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(labels.patients)),
      body: FutureBuilder<List<Patient>>(
        future: ref.watch(catalogRepositoryProvider).patients(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(labels.networkError));
          }
          final patients = snapshot.data ?? const <Patient>[];
          if (patients.isEmpty) return Center(child: Text(labels.empty));
          return ListView.builder(
            itemCount: patients.length,
            itemBuilder: (context, index) {
              final patient = patients[index];
              return ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: Text(patient.name),
                subtitle: Text(patient.phone.isEmpty ? '-' : patient.phone),
              );
            },
          );
        },
      ),
    );
  }
}
