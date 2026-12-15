import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';
import 'package:medchain_mobile/src/shared/network/api_client.dart';
import 'package:medchain_mobile/src/shared/services/ad_service.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/services/firestore_repository.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';

class Appointment {
  const Appointment({required this.id, required this.patientName, required this.doctorName, required this.date, required this.notes, required this.status});

  factory Appointment.fromJson(Map<String, dynamic> json) => Appointment(
        id: json['id'] as int? ?? 0,
        patientName: (json['patient_name'] ?? json['patient'] ?? '').toString(),
        doctorName: (json['doctor_name'] ?? json['doctor'] ?? '').toString(),
        date: (json['date'] ?? '').toString(),
        notes: (json['notes'] ?? '').toString(),
        status: (json['status'] ?? '').toString(),
      );

  final int id;
  final String patientName;
  final String doctorName;
  final String date;
  final String notes;
  final String status;
}

final appointmentsProvider = FutureProvider.autoDispose<List<Appointment>>((ref) async {
  final client = ref.watch(apiClientProvider);
  final response = await client.get<List<dynamic>>('/appointments/');
  return (response.data ?? const [])
      .whereType<Map<String, dynamic>>()
      .map(Appointment.fromJson)
      .toList();
});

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
    final isDoctor = ref.watch(sessionProvider).valueOrNull?.role == 'doctor';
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
      floatingActionButton: isDoctor
          ? null
          : FloatingActionButton(
              onPressed: () => context.go('/appointments/new'),
              tooltip: labels.newAppointment,
              child: const Icon(Icons.add),
            ),
      body: TabBarView(
        controller: _tabs,
        children: const [
          _AppointmentList(upcoming: true),
          _AppointmentList(upcoming: false),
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
    final appointments = ref.watch(appointmentsProvider);
    return appointments.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(child: Text(labels.error)),
      data: (items) {
        final now = DateTime.now();
        final filtered = items.where((a) {
          final dt = DateTime.tryParse(a.date);
          final isPast = dt != null && dt.isBefore(DateTime(now.year, now.month, now.day));
          return upcoming ? !isPast : isPast;
        }).toList();
        if (filtered.isEmpty) return Center(child: Text(labels.empty));
        return RefreshIndicator(
          onRefresh: () => ref.refresh(appointmentsProvider.future),
          child: ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final a = filtered[index];
              return ListTile(
                leading: const Icon(Icons.event_available_outlined),
                title: Text(a.doctorName.isEmpty ? a.patientName : a.doctorName),
                subtitle: Text('${a.date} - ${a.notes}${a.patientName.isNotEmpty && a.doctorName.isNotEmpty ? '\n${a.patientName}' : ''}'),
                isThreeLine: a.patientName.isNotEmpty && a.doctorName.isNotEmpty,
                trailing: Chip(label: Text(a.status)),
              );
            },
          ),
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
  final _date = TextEditingController();
  final _reason = TextEditingController();
  Doctor? _selectedDoctor;
  bool _saving = false;

  @override
  void dispose() {
    _date.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final labels = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    try {
      final client = ref.read(apiClientProvider);
      // Current patient id from backend (patient role returns own record).
      final patients = await client.get<List<dynamic>>('/patients/');
      final list = (patients.data ?? const []).whereType<Map<String, dynamic>>().toList();
      if (list.isEmpty) throw Exception('No patient record');
      final patientId = list.first['id'];
      final doctor = _selectedDoctor;
      if (doctor == null) throw Exception('No doctor');

      await client.post('/appointments/', data: {
        'patient': patientId,
        'doctor': doctor.id,
        'date': _date.text.trim(),
        'notes': _reason.text.trim(),
        'status': 'pending',
      });

      // Keep a Firestore notification for the in-app notifications screen.
      final uid = FirebaseAuthService().currentUser?.uid;
      if (uid != null && FirebaseService.isAvailable) {
        final repository = ref.read(firestoreRepositoryProvider);
        await repository.addNotification(
          uid: uid,
          title: labels.newAppointment,
          body: labels.appointmentCreated,
          screen: '/appointments',
        );
      }
      await PushNotificationService.notifyAction(
        title: labels.newAppointment,
        body: labels.appointmentCreated,
        screen: '/appointments',
      );
      await AdService.showInterstitial();
      if (!mounted) return;
      ref.invalidate(appointmentsProvider);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(labels.appointmentCreated)));
      context.go('/appointments');
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${labels.error}: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
          _selectedDoctor ??= doctors.isEmpty ? null : doctors.first;
          return Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                DropdownButtonFormField<Doctor>(
                  initialValue: _selectedDoctor,
                  decoration: InputDecoration(labelText: labels.doctors),
                  items: [
                    for (final doctor in doctors)
                      DropdownMenuItem<Doctor>(
                        value: doctor,
                        child: Text(doctor.name),
                      ),
                  ],
                  validator: (value) => value == null ? labels.fieldRequired : null,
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
