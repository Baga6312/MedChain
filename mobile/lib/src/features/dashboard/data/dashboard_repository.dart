import 'package:dio/dio.dart';

class TreatmentEpisode {
  const TreatmentEpisode({
    required this.id,
    required this.patientName,
    required this.doctorName,
    required this.status,
    required this.reason,
  });

  factory TreatmentEpisode.fromJson(Map<String, dynamic> json) {
    return TreatmentEpisode(
      id: json['id'] as int? ?? 0,
      patientName: json['patient_name'] as String? ?? 'Patient',
      doctorName: json['doctor_name'] as String? ?? 'Doctor',
      status: json['status'] as String? ?? 'requested',
      reason: json['reason'] as String? ?? '',
    );
  }

  final int id;
  final String patientName;
  final String doctorName;
  final String status;
  final String reason;
}

class TreatmentPhase {
  const TreatmentPhase({
    required this.id,
    required this.sequence,
    required this.name,
    required this.status,
    required this.summary,
    required this.failureReason,
  });

  factory TreatmentPhase.fromJson(Map<String, dynamic> json) {
    return TreatmentPhase(
      id: json['id'] as int? ?? 0,
      sequence: json['sequence_number'] as int? ?? 0,
      name: json['name'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      summary: json['summary'] as String? ?? '',
      failureReason: json['failure_reason'] as String?,
    );
  }

  final int id;
  final int sequence;
  final String name;
  final String status;
  final String summary;
  final String? failureReason;
}

class TreatmentEvent {
  const TreatmentEvent({
    required this.phaseId,
    required this.type,
    required this.title,
    required this.description,
    required this.result,
  });

  factory TreatmentEvent.fromJson(Map<String, dynamic> json) {
    return TreatmentEvent(
      phaseId: json['treatment_phase'] as int?,
      type: json['event_type'] as String? ?? 'note',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      result: json['result'] as String? ?? '',
    );
  }

  final int? phaseId;
  final String type;
  final String title;
  final String description;
  final String result;
}

// Value objects mirroring the integrity payload returned by the backend.
// The timeline endpoint already embeds this data, so no extra request is needed.
class TreatmentIntegrityBlock {
  const TreatmentIntegrityBlock({
    required this.index,
    required this.hash,
    required this.prevHash,
    required this.merkleRoot,
    required this.timestamp,
    required this.nonce,
  });

  factory TreatmentIntegrityBlock.fromJson(Map<String, dynamic> json) {
    return TreatmentIntegrityBlock(
      index: json['index'] as int? ?? 0,
      hash: json['hash'] as String? ?? '',
      prevHash: json['prev_hash'] as String? ?? '',
      merkleRoot: json['merkle_root'] as String? ?? '',
      timestamp: json['timestamp'] as String? ?? '',
      nonce: json['nonce'] as int? ?? 0,
    );
  }

  final int index;
  final String hash;
  final String prevHash;
  final String merkleRoot;
  final String timestamp;
  final int nonce;
}

class TreatmentAnchor {
  const TreatmentAnchor({
    required this.blockIndex,
    required this.blockHash,
    required this.txHash,
    required this.ethBlock,
    required this.createdAt,
  });

  factory TreatmentAnchor.fromJson(Map<String, dynamic> json) {
    return TreatmentAnchor(
      blockIndex: json['block_index'] as int? ?? 0,
      blockHash: json['block_hash'] as String? ?? '',
      txHash: json['tx_hash'] as String? ?? '',
      ethBlock: json['eth_block'] as int?,
      createdAt: json['created_at'] as String? ?? '',
    );
  }

  final int blockIndex;
  final String blockHash;
  final String txHash;
  final int? ethBlock;
  final String createdAt;
}

class ChainIntegrity {
  const ChainIntegrity({
    required this.name,
    required this.label,
    required this.blockCount,
    required this.latestBlock,
    required this.anchor,
    required this.errors,
  });

  factory ChainIntegrity.fromJson(Map<String, dynamic> json) {
    final latest = json['latest_block'];
    final anchor = json['anchor'];
    return ChainIntegrity(
      name: json['name'] as String? ?? '',
      label: json['label'] as String? ?? '',
      blockCount: json['block_count'] as int? ?? 0,
      // Keep null when absent so the UI can distinguish an empty chain from a block.
      latestBlock: latest is Map<String, dynamic>
          ? TreatmentIntegrityBlock.fromJson(latest)
          : null,
      anchor: anchor is Map<String, dynamic>
          ? TreatmentAnchor.fromJson(anchor)
          : null,
      errors: (json['errors'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }

  final String name;
  final String label;
  final int blockCount;
  final TreatmentIntegrityBlock? latestBlock;
  final TreatmentAnchor? anchor;
  final List<String> errors;
}

class TreatmentIntegrity {
  const TreatmentIntegrity({
    required this.status,
    required this.errors,
    required this.chains,
  });

  factory TreatmentIntegrity.fromJson(Map<String, dynamic> json) {
    return TreatmentIntegrity(
      // Unknown payloads must not be presented as verified.
      status: json['status'] as String? ?? 'unavailable',
      errors: (json['errors'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
      chains: (json['chains'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChainIntegrity.fromJson)
          .toList(),
    );
  }

  final String status;
  final List<String> errors;
  final List<ChainIntegrity> chains;
}

class TreatmentTimeline {
  const TreatmentTimeline({
    required this.phases,
    required this.events,
    required this.integrity,
  });

  factory TreatmentTimeline.fromJson(Map<String, dynamic> json) {
    final phases = (json['phases'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TreatmentPhase.fromJson)
        .toList();
    final events = (json['events'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TreatmentEvent.fromJson)
        .toList();
    final integrity = json['integrity'];
    return TreatmentTimeline(
      phases: phases,
      events: events,
      integrity: integrity is Map<String, dynamic>
          ? TreatmentIntegrity.fromJson(integrity)
          : const TreatmentIntegrity(
              status: 'unavailable', errors: [], chains: []),
    );
  }

  final List<TreatmentPhase> phases;
  final List<TreatmentEvent> events;
  final TreatmentIntegrity integrity;
}

class DashboardRepository {
  const DashboardRepository(this._client);

  final Dio _client;

  Future<List<TreatmentEpisode>> episodes() async {
    final response =
        await _client.get<List<dynamic>>('/treatment-episodes/');
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(TreatmentEpisode.fromJson)
        .toList();
  }

  Future<TreatmentTimeline> timeline(int episodeId) async {
    final response = await _client
        .get<Map<String, dynamic>>('/treatment-episodes/$episodeId/timeline/');
    return TreatmentTimeline.fromJson(response.data ?? const {});
  }

  Future<void> changeStatus(int episodeId, String status) async {
    await _client.patch<void>(
      '/treatment-episodes/$episodeId/',
      data: {'status': status},
    );
  }
}

