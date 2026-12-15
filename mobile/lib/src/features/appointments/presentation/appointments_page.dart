import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/features/home/presentation/home_page.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';
import 'package:medchain_mobile/src/shared/network/api_client.dart';
import 'package:medchain_mobile/src/shared/services/ad_service.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/services/firestore_repository.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';

class Appointment {
  const Appointment({required this.id, required this.patientId, required this.doctorId, required this.patientName, required this.doctorName, required this.date, required this.notes, required this.status});

  factory Appointment.fromJson(Map<String, dynamic> json) => Appointment(
        id: json['id'] as int? ?? 0,
        patientId: json['patient'] as int? ?? 0,
        doctorId: json['doctor'] as int? ?? 0,
        patientName: (json['patient_name'] ?? json['patient'] ?? '').toString(),
        doctorName: (json['doctor_name'] ?? json['doctor'] ?? '').toString(),
        date: (json['date'] ?? '').toString(),
        notes: (json['notes'] ?? '').toString(),
        status: (json['status'] ?? '').toString(),
      );

  final int id;
  final int patientId;
  final int doctorId;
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

class _AppointmentsPageState extends ConsumerState<AppointmentsPage> {
  String _query = '';
  String _filter = 'upcoming';

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    final isDoctor = ref.watch(sessionProvider).valueOrNull?.role == 'doctor';
    final filters = {
      'upcoming': labels.upcoming,
      'past': labels.past,
      'all': labels.treatments == '' ? 'All' : 'All',
      'cancelled': 'Cancelled',
    };
    return Scaffold(
      appBar: AppBar(title: Text(labels.appointments)),
      floatingActionButton: isDoctor
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.go('/appointments/new'),
              icon: const Icon(Icons.add),
              label: Text(labels.newAppointment),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: isDoctor ? labels.patients : labels.doctors,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              children: [
                for (final entry in filters.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: _filter == entry.key,
                      onSelected: (_) => setState(() => _filter = entry.key),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: _AppointmentList(query: _query, filter: _filter)),
        ],
      ),
    );
  }
}

class _AppointmentList extends ConsumerWidget {
  const _AppointmentList({required this.query, required this.filter});

  final String query;
  final String filter;

  (String, Color) _statusStyle(String status) {
    switch (status) {
      case 'pending':
        return ('Pending', Colors.orange);
      case 'on_going':
        return ('On going', Colors.blue);
      case 'completed':
        return ('Completed', Colors.green);
      case 'cancelled':
        return ('Cancelled', Colors.red);
      default:
        return (status, Colors.grey);
    }
  }

  String _formatDate(String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return raw;
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final end = dt.add(const Duration(hours: 2));
    final eh = end.hour.toString().padLeft(2, '0');
    final em = end.minute.toString().padLeft(2, '0');
    return '$y-$m-$d  $hh:$mm-$eh:$em';
  }

  Future<void> _createTreatment(BuildContext context, WidgetRef ref, Appointment a) async {
    final labels = AppLocalizations.of(context)!;
    final reason = await showDialog<String>(
      context: context,
      builder: (context) {
        final controller = TextEditingController();
        return AlertDialog(
          title: Text(labels.treatments),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(labelText: labels.reason),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
            FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text(labels.confirm)),
          ],
        );
      },
    );
    if (reason == null || reason.isEmpty) return;
    try {
      await ref.read(apiClientProvider).post('/treatment-episodes/', data: {
        'patient': a.patientId,
        'doctor': a.doctorId,
        'reason': reason,
      });
      ref.invalidate(episodesProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(labels.updated)));
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${labels.error}: $error')));
    }
  }

  Future<void> _setStatus(BuildContext context, WidgetRef ref, int id, String status) async {
    final labels = AppLocalizations.of(context)!;
    try {
      await ref.read(apiClientProvider).patch('/appointments/$id/', data: {'status': status});
      ref.invalidate(appointmentsProvider);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(labels.updated)));
    } catch (error) {
      if (!context.mounted) return;
      String message = '$error';
      if (error is DioException) {
        final data = error.response?.data;
        if (data is Map && data['detail'] is String) message = data['detail'] as String;
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${labels.error}: $message')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final appointments = ref.watch(appointmentsProvider);
    final isDoctor = ref.watch(sessionProvider).valueOrNull?.role == 'doctor';
    return appointments.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, __) => Center(child: Text(labels.error)),
      data: (items) {
        final now = DateTime.now();
        final filtered = items.where((a) {
          final dt = DateTime.tryParse(a.date);
          final isPast = dt != null && dt.isBefore(DateTime(now.year, now.month, now.day));
          final cancelled = a.status == 'cancelled' || a.status == 'completed';
          final matchesFilter = switch (filter) {
            'upcoming' => !isPast && !cancelled,
            'past' => isPast || a.status == 'completed',
            'cancelled' => a.status == 'cancelled',
            _ => true,
          };
          if (!matchesFilter) return false;
          if (query.isEmpty) return true;
          final hay = '${a.patientName} ${a.doctorName} ${a.notes} ${a.status}'.toLowerCase();
          return hay.contains(query);
        }).toList()
          ..sort((a, b) {
            final da = DateTime.tryParse(a.date) ?? DateTime(0);
            final db = DateTime.tryParse(b.date) ?? DateTime(0);
            return db.compareTo(da);
          });
        if (filtered.isEmpty) return Center(child: Text(labels.empty));
        return RefreshIndicator(
          onRefresh: () => ref.refresh(appointmentsProvider.future),
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            itemCount: filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final a = filtered[index];
              final canCancel = a.status == 'pending' || a.status == 'on_going';
              final canAccept = isDoctor && a.status == 'pending';
              final canComplete = isDoctor && a.status == 'on_going';
              final canAddTreatment = isDoctor && a.status == 'on_going';
              final actions = <PopupMenuEntry<String>>[
                if (canAccept) const PopupMenuItem(value: 'on_going', child: Text('Accept')),
                if (canAddTreatment) const PopupMenuItem(value: 'treatment', child: Text('Add treatment')),
                if (canComplete) const PopupMenuItem(value: 'completed', child: Text('Complete')),
                if (canCancel) const PopupMenuItem(value: 'cancelled', child: Text('Cancel')),
              ];
              final (statusLabel, statusColor) = _statusStyle(a.status);
              final person = isDoctor ? a.patientName : a.doctorName;
              return Card(
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: statusColor.withValues(alpha: 0.15),
                            child: Icon(Icons.calendar_month, size: 18, color: statusColor),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(person.isEmpty ? labels.appointments : person,
                                    style: Theme.of(context).textTheme.titleMedium),
                                Text(_formatDate(a.date),
                                    style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                            ),
                            child: Text(statusLabel,
                                style: TextStyle(color: statusColor, fontWeight: FontWeight.w600, fontSize: 12)),
                          ),
                          if (actions.isNotEmpty)
                            PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'treatment') {
                                  _createTreatment(context, ref, a);
                                } else {
                                  _setStatus(context, ref, a.id, value);
                                }
                              },
                              itemBuilder: (_) => actions,
                            ),
                        ],
                      ),
                      if (a.notes.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(a.notes, maxLines: 2, overflow: TextOverflow.ellipsis),
                      ],
                      if (isDoctor && a.patientName.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text('${labels.patients}: ${a.patientName}',
                            style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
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
  late final Future<List<Doctor>> _doctorsFuture;
  Doctor? _selectedDoctor;
  String? _selectedSlot;
  List<Map<String, dynamic>> _slots = const [];
  bool _loadingSlots = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _doctorsFuture = ref.read(catalogRepositoryProvider).doctors();
  }

  @override
  void dispose() {
    _date.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    final doctor = _selectedDoctor;
    final date = _date.text.trim();
    if (doctor == null || date.isEmpty) return;
    setState(() => _loadingSlots = true);
    try {
      final response = await ref.read(apiClientProvider).get<Map<String, dynamic>>(
        '/appointments/slots/',
        queryParameters: {'doctor': doctor.id, 'date': date},
      );
      final slots = (response.data?['slots'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      if (!mounted) return;
      setState(() {
        _slots = slots;
        if (_selectedSlot != null && !slots.any((s) => s['start'] == _selectedSlot && s['available'] == true)) {
          _selectedSlot = null;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _slots = const []);
    } finally {
      if (mounted) setState(() => _loadingSlots = false);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final labels = AppLocalizations.of(context)!;
    setState(() => _saving = true);
    try {
      final client = ref.read(apiClientProvider);
      final patients = await client.get<List<dynamic>>('/patients/');
      final list = (patients.data ?? const []).whereType<Map<String, dynamic>>().toList();
      if (list.isEmpty) throw Exception('No patient record');
      final patientId = list.first['id'];
      final doctor = _selectedDoctor;
      if (doctor == null) throw Exception('No doctor');
      final slot = _selectedSlot;
      if (slot == null) throw Exception('No slot');

      await client.post('/appointments/', data: {
        'patient': patientId,
        'doctor': doctor.id,
        'date': '${_date.text.trim()}T$slot:00Z',
        'notes': _reason.text.trim(),
        'status': 'pending',
      });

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
      String message = '$error';
      if (error is DioException) {
        final data = error.response?.data;
        if (data is Map) {
          final detail = data['detail'] ?? data['date'] ?? data['doctor'];
          if (detail is String) message = detail;
          if (detail is List && detail.isNotEmpty) message = detail.first.toString();
        }
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${labels.error}: $message')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: now.weekday >= 6 ? now.add(Duration(days: 8 - now.weekday)) : now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
      // Business days only.
      selectableDayPredicate: (day) => day.weekday < 6,
    );
    if (picked != null) {
      _date.text =
          '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      _selectedSlot = null;
      await _loadSlots();
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/appointments'),
        ),
        title: Text(labels.newAppointment),
      ),
      body: FutureBuilder<List<Doctor>>(
        future: _doctorsFuture,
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
                  onChanged: (value) {
                    _selectedDoctor = value;
                    _selectedSlot = null;
                    _loadSlots();
                  },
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
                if (_loadingSlots) const LinearProgressIndicator(),
                DropdownButtonFormField<String>(
                  initialValue: _selectedSlot,
                  decoration: const InputDecoration(labelText: 'Time slot (2h)'),
                  items: [
                    for (final slot in _slots)
                      DropdownMenuItem<String>(
                        value: slot['start'] as String,
                        enabled: slot['available'] == true,
                        child: Text(
                          '${slot['start']}-${slot['end']}${slot['available'] == true ? '' : ' (booked)'}',
                        ),
                      ),
                  ],
                  validator: (value) => value == null ? labels.fieldRequired : null,
                  onChanged: (value) => setState(() => _selectedSlot = value),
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
