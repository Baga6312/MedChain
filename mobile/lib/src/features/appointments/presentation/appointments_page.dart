import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/shared/services/ad_service.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/services/firestore_repository.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';

class AppointmentsPage extends ConsumerStatefulWidget {
  const AppointmentsPage({super.key});

  @override
  ConsumerState<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends ConsumerState<AppointmentsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(labels.appointments),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: labels.upcoming),
            Tab(text: labels.past),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => context.go('/appointments/new'),
        tooltip: labels.newAppointment,
        child: const Icon(Icons.add),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          const _AppointmentList(upcoming: true),
          const _AppointmentList(upcoming: false),
        ],
      ),
    );
  }
}

class _AppointmentList extends ConsumerWidget {
  const _AppointmentList({required this.upcoming});

  final bool upcoming;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final uid = FirebaseAuthService().currentUser?.uid;
    if (uid == null || !FirebaseService.isAvailable) {
      return Center(child: Text(labels.empty));
    }
    final stream = ref.watch(firestoreRepositoryProvider).appointments(uid);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text(labels.error));
        }
        final docs = snapshot.data?.docs ?? const [];
        if (docs.isEmpty) return Center(child: Text(labels.empty));
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data();
            return ListTile(
              leading: const Icon(Icons.event_available_outlined),
              title: Text(data['doctorName'] as String? ?? ''),
              subtitle: Text('${data['date'] ?? ''} - ${data['reason'] ?? ''}'),
              trailing: Chip(label: Text(data['status'] as String? ?? '')),
            );
          },
        );
      },
    );
  }
}

class NewAppointmentPage extends ConsumerStatefulWidget {
  const NewAppointmentPage({super.key});

  @override
  ConsumerState<NewAppointmentPage> createState() => _NewAppointmentPageState();
}

class _NewAppointmentPageState extends ConsumerState<NewAppointmentPage> {
  final _formKey = GlobalKey<FormState>();
  final _doctor = TextEditingController();
  final _date = TextEditingController();
  final _reason = TextEditingController();
  String? _selectedDoctor;
  bool _saving = false;

  @override
  void dispose() {
    _doctor.dispose();
    _date.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final labels = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    final uid = FirebaseAuthService().currentUser?.uid;
    if (uid == null) {
      _show(labels.error);
      setState(() => _saving = false);
      return;
    }
    final repository = ref.read(firestoreRepositoryProvider);
    await repository.saveAppointment(
      uid: uid,
      doctorName: (_selectedDoctor ?? _doctor.text).trim(),
      date: _date.text.trim(),
      reason: _reason.text.trim(),
    );
    await repository.addNotification(
      uid: uid,
      title: labels.newAppointment,
      body: labels.appointmentCreated,
      screen: '/appointments',
    );
    await PushNotificationService.notifyAction(
      title: labels.newAppointment,
      body: labels.appointmentCreated,
      screen: '/appointments',
    );
    await AdService.showInterstitial();
    if (!mounted) return;
    _show(labels.appointmentCreated);
    context.go('/appointments');
  }

  void _show(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  // Native picker avoids manual format errors and respects the device locale.
  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) {
      _date.text =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(labels.newAppointment)),
      body: FutureBuilder<List<Doctor>>(
        future: ref.read(catalogRepositoryProvider).doctors(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(child: Text(labels.networkError));
          }
          final doctors = snapshot.data ?? const <Doctor>[];
          _selectedDoctor ??= doctors.isEmpty ? null : doctors.first.name;
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                DropdownButtonFormField<String>(
                  initialValue: doctors.isEmpty ? null : doctors.first.name,
                  decoration: InputDecoration(labelText: labels.doctors),
                  items: [
                    for (final doctor in doctors)
                      DropdownMenuItem<String>(
                        value: doctor.name,
                        child: Text(doctor.name),
                      ),
                  ],
                  validator: (value) =>
                      value == null || value.isEmpty ? labels.fieldRequired : null,
                  onChanged: (value) => _selectedDoctor = value,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _date,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: labels.date,
                    // Native picker fills an ISO date; no manual format to localise.
                    prefixIcon: const Icon(Icons.calendar_today_outlined),
                    suffixIcon: const Icon(Icons.expand_more),
                  ),
                  onTap: () => _pickDate(context),
                  validator: (value) => value == null || value.isEmpty
                      ? labels.fieldRequired
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _reason,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: labels.reason),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? labels.fieldRequired
                      : null,
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const CircularProgressIndicator()
                      : Text(labels.confirm),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
