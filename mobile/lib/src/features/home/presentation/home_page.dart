import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/features/appointments/presentation/appointments_page.dart';
import 'package:medchain_mobile/src/features/dashboard/data/dashboard_repository.dart';
import 'package:medchain_mobile/src/shared/network/api_client.dart';
import 'package:medchain_mobile/src/shared/theme/theme_provider.dart';
import 'package:medchain_mobile/src/shared/config/api_config.dart';
import 'package:medchain_mobile/src/shared/widgets/ad_banner.dart';

final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => DashboardRepository(ref.watch(apiClientProvider)),
);

final episodesProvider = FutureProvider.autoDispose<List<TreatmentEpisode>>(
  (ref) => ref.watch(dashboardRepositoryProvider).episodes(),
);

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  final _timelines = <int, AsyncValue<TreatmentTimeline>>{};
  final _selectedPhases = <int, int>{};

  Future<void> _toggleTimeline(int episodeId) async {
    if (_timelines[episodeId] != null) {
      setState(() {
        _timelines.remove(episodeId);
        _selectedPhases.remove(episodeId);
      });
      return;
    }
    setState(() => _timelines[episodeId] = const AsyncLoading());
    try {
      final timeline =
          await ref.read(dashboardRepositoryProvider).timeline(episodeId);
      if (mounted) {
        setState(() => _timelines[episodeId] = AsyncData(timeline));
      }
    } catch (error, stackTrace) {
      if (mounted) {
        setState(
          () => _timelines[episodeId] = AsyncError(error, stackTrace),
        );
      }
    }
  }

  Future<void> _changeStatus(int episodeId, String status) async {
    try {
      await ref.read(dashboardRepositoryProvider).changeStatus(episodeId, status);
      ref.invalidate(episodesProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.updated)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.error)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    final user = ref.watch(sessionProvider).valueOrNull;
    final episodes = ref.watch(episodesProvider);
    final isDoctor = user?.role == 'doctor';

    return Scaffold(
      appBar: AppBar(
        title: Text(isDoctor ? labels.doctorSpace : labels.patientSpace),
        actions: [
          IconButton(
            tooltip: Theme.of(context).brightness == Brightness.dark
                ? labels.lightTheme
                : labels.darkTheme,
            onPressed: () => ref.read(themeModeProvider.notifier).toggle(),
            icon: Icon(
              Theme.of(context).brightness == Brightness.dark
                  ? Icons.light_mode
                  : Icons.dark_mode,
            ),
          ),
          IconButton(
            tooltip: labels.signOut,
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            // DrawerHeader colors come from the active color scheme so text
            // stays readable in both light and dark themes.
            DrawerHeader(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _UserAvatar(
                    user?.avatarUrl ?? '',
                    user?.displayName ?? '',
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.displayName ?? 'MedChain user',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          user?.email ?? '',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onPrimaryContainer,
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            for (final entry in [
              (Icons.favorite_outline, labels.treatments, '/home/treatments'),
              (Icons.description_outlined, labels.records, '/home/records'),
              (Icons.calendar_month_outlined, labels.appointments, '/appointments'),
              (Icons.notifications_outlined, labels.notifications, '/notifications'),
              (Icons.smart_toy_outlined, labels.assistant, '/assistant'),
              (Icons.settings_outlined, labels.settings, '/settings'),
              if (user?.role == 'admin')
                (Icons.admin_panel_settings_outlined, labels.admin, '/admin'),
            ])
              ListTile(
                leading: Icon(entry.$1),
                title: Text(entry.$2),
                onTap: () {
                  Navigator.pop(context);
                  context.go(entry.$3);
                },
              ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: Text(labels.profile),
              onTap: () {
                Navigator.pop(context);
                context.go('/profile');
              },
            ),
            ListTile(
              leading: const Icon(Icons.logout),
              title: Text(labels.signOut),
              onTap: () => ref.read(sessionProvider.notifier).logout(),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: labels.assistant,
        onPressed: () => context.go('/assistant'),
        child: const Icon(Icons.smart_toy_outlined),
      ),
      bottomNavigationBar: const AdBanner(),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(episodesProvider),
        child: episodes.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ListView(
            children: [
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '${labels.networkError} ${labels.retry}',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ],
          ),
          data: (items) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Hello, ${user?.displayName ?? 'there'}',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                isDoctor
                    ? 'Follow your patients and their treatment progress.'
                    : 'Follow your treatment progress and care team.',
              ),
              const SizedBox(height: 20),
              _AppointmentsPreview(isDoctor: isDoctor),
              const SizedBox(height: 16),
              Text(labels.treatments, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(labels.empty),
                  ),
                )
              else
                ...items.map((episode) => _EpisodeCard(
                      episode: episode,
                      isDoctor: isDoctor,
                      timeline: _timelines[episode.id],
                      selectedPhase: _selectedPhases[episode.id],
                      onToggleTimeline: () => _toggleTimeline(episode.id),
                      onSelectPhase: (phaseId) => setState(
                        () => _selectedPhases[episode.id] = phaseId,
                      ),
                      onChangeStatus: (status) =>
                          _changeStatus(episode.id, status),
                    )),
            ],
          ),
        ),
      ),
    );
  }

}

class _AppointmentsPreview extends ConsumerWidget {
  const _AppointmentsPreview({required this.isDoctor});
  final bool isDoctor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final appointments = ref.watch(appointmentsProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: appointments.when(
          loading: () => const LinearProgressIndicator(),
          error: (_, __) => Text(labels.networkError),
          data: (items) {
            final now = DateTime.now();
            final upcoming = items.where((a) {
              final dt = DateTime.tryParse(a.date);
              final cancelled = a.status == 'cancelled' || a.status == 'completed';
              return !cancelled && (dt == null || !dt.isBefore(DateTime(now.year, now.month, now.day)));
            }).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.calendar_month_outlined),
                    const SizedBox(width: 8),
                    Text(labels.appointments, style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    TextButton(
                      onPressed: () => context.go('/appointments'),
                      child: Text(labels.viewDetails),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (upcoming.isEmpty)
                  Text(labels.empty)
                else
                  ...upcoming.take(3).map((a) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_available_outlined),
                        title: Text(isDoctor ? a.patientName : a.doctorName),
                        subtitle: Text(a.date),
                        dense: true,
                      )),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar(this.path, this.name);

  final String path;
  final String name;

  @override
  Widget build(BuildContext context) {
    final isNetwork = path.startsWith('http');
    final isLocalFile = !isNetwork && path.isNotEmpty && (path.startsWith('/data/') || path.startsWith('/storage/') || path.contains('/app_flutter/'));
    final imageUrl = path.isEmpty || isLocalFile
        ? null
        : isNetwork
            ? path
            : '${ApiConfig.baseUrl.replaceFirst('/api', '')}$path';
    final ImageProvider? provider = path.isEmpty
        ? null
        : isLocalFile
            ? FileImage(File(path))
            : NetworkImage(imageUrl!);
    return CircleAvatar(
      backgroundImage: provider,
      child: provider == null ? const Icon(Icons.person) : null,
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.isDoctor,
    required this.timeline,
    required this.selectedPhase,
    required this.onToggleTimeline,
    required this.onSelectPhase,
    required this.onChangeStatus,
  });

  final TreatmentEpisode episode;
  final bool isDoctor;
  final AsyncValue<TreatmentTimeline>? timeline;
  final int? selectedPhase;
  final VoidCallback onToggleTimeline;
  final ValueChanged<int> onSelectPhase;
  final ValueChanged<String> onChangeStatus;

  @override
  Widget build(BuildContext context) {
    final statusLabel = {
      'requested': 'Requested',
      'active': 'In progress',
      'abandoned': 'Abandoned',
      'completed': 'Completed',
    }[episode.status] ?? episode.status;
    final person = isDoctor ? episode.patientName : episode.doctorName;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  episode.status == 'active'
                      ? Icons.check_circle_outline
                      : Icons.person_outline,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(person, style: Theme.of(context).textTheme.titleMedium),
                      Text('${episode.reason.isEmpty ? 'Treatment' : episode.reason} · $statusLabel'),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Treatment timeline',
                  onPressed: onToggleTimeline,
                  icon: Icon(
                    timeline == null ? Icons.expand_more : Icons.expand_less,
                  ),
                ),
              ],
            ),
            if (isDoctor && episode.status == 'requested')
              TextButton(
                onPressed: () => onChangeStatus('active'),
                child: const Text('Activate'),
              ),
            if (isDoctor && episode.status == 'active')
              TextButton(
                onPressed: () => onChangeStatus('completed'),
                child: const Text('Complete'),
              ),
            if (!isDoctor &&
                (episode.status == 'requested' || episode.status == 'active'))
              TextButton(
                onPressed: () => onChangeStatus('abandoned'),
                child: const Text('Abandon treatment'),
              ),
            if (timeline != null) _TimelineDetails(
                timeline: timeline!,
                selectedPhase: selectedPhase,
                onSelectPhase: onSelectPhase,
              ),
          ],
        ),
      ),
    );
  }
}

class _TimelineDetails extends StatelessWidget {
  const _TimelineDetails({
    required this.timeline,
    required this.selectedPhase,
    required this.onSelectPhase,
  });

  final AsyncValue<TreatmentTimeline> timeline;
  final int? selectedPhase;
  final ValueChanged<int> onSelectPhase;

  @override
  Widget build(BuildContext context) {
    return timeline.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => const Text('Unable to load this timeline.'),
      data: (data) {
        if (data.phases.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text('No phases yet.'),
          );
        }
        final phase = data.phases.firstWhere(
          (item) => item.id == selectedPhase,
          orElse: () => data.phases.first,
        );
        final events =
            data.events.where((event) => event.phaseId == phase.id).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Divider(height: 24),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var index = 0; index < data.phases.length; index++) ...[
                    _PhaseNode(
                      phase: data.phases[index],
                      selected: data.phases[index].id == phase.id,
                      onTap: () => onSelectPhase(data.phases[index].id),
                    ),
                    if (index < data.phases.length - 1)
                      Container(
                        width: 28,
                        height: 2,
                        color: data.phases[index].status == 'completed'
                            ? Colors.green
                            : Theme.of(context).colorScheme.outlineVariant,
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Step ${phase.sequence} — ${phase.name}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Chip(label: Text(phase.status)),
            if (phase.summary.isNotEmpty) Text(phase.summary),
            if (phase.failureReason != null)
              Text(
                'Failure: ${phase.failureReason}',
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 8),
            if (events.isEmpty)
              const Text('No events for this step.')
            else
              ...events.map(
                (event) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_note_outlined),
                  title: Text('${event.type}: ${event.title}'),
                  subtitle: Text(
                    event.result.isEmpty
                        ? event.description
                        : '${event.description}\nResult: ${event.result}',
                  ),
                ),
              ),
            const SizedBox(height: 8),
            ExpansionTile(
              leading: Icon(
                _integrityIcon(data.integrity.status),
                color: _integrityColor(context, data.integrity.status),
              ),
              title: Text(
                'Integrity: ${_integrityLabel(data.integrity.status)}',
              ),
              children: [
                for (final chain in data.integrity.chains)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    title: Text(chain.label.isEmpty ? chain.name : chain.label),
                    subtitle: Text(
                      '${chain.blockCount} block(s)'
                      '${chain.anchor == null ? ' - not anchored' : ' - anchor ${_shortHash(chain.anchor!.txHash)}'}',
                    ),
                  ),
                for (final error in [...data.integrity.errors, ...data.integrity.chains.expand((chain) => chain.errors)])
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    child: Text(
                      error,
                      style: TextStyle(color: Theme.of(context).colorScheme.error),
                    ),
                  ),
                if (data.integrity.errors.isEmpty &&
                    data.integrity.chains.every((chain) => chain.errors.isEmpty))
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Text('No integrity errors reported.'),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _PhaseNode extends StatelessWidget {
  const _PhaseNode({
    required this.phase,
    required this.selected,
    required this.onTap,
  });

  final TreatmentPhase phase;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = phase.status == 'completed'
        ? Colors.green
        : phase.status == 'failed'
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 104,
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.12) : null,
          border: Border.all(color: selected ? color : Colors.transparent),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(
              phase.status == 'completed'
                  ? Icons.check_circle
                  : phase.status == 'failed'
                      ? Icons.flag
                      : Icons.circle_outlined,
              color: color,
            ),
            Text('${phase.sequence}. ${phase.name}', textAlign: TextAlign.center),
            Text(phase.status, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

IconData _integrityIcon(String status) {
  if (status == 'verified') return Icons.verified;
  if (status == 'unavailable') return Icons.help_outline;
  return Icons.hourglass_top;
}

Color _integrityColor(BuildContext context, String status) {
  if (status == 'verified') return Colors.green;
  if (status == 'unavailable') return Theme.of(context).colorScheme.outline;
  return Theme.of(context).colorScheme.tertiary;
}

String _integrityLabel(String status) {
  if (status == 'verified') return 'Verified';
  if (status == 'unavailable') return 'Verification unavailable';
  return 'Pending';
}

// Hashes are long; show only enough characters to identify an anchor.
String _shortHash(String value) =>
    value.length > 14 ? '${value.substring(0, 8)}...${value.substring(value.length - 6)}' : value;
