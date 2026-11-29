import 'package:flutter_test/flutter_test.dart';
import 'package:medchain_mobile/src/features/dashboard/data/dashboard_repository.dart';

void main() {
  group('TreatmentTimeline integrity parsing', () {
    test('parses verified status, chains, blocks and anchors', () {
      final timeline = TreatmentTimeline.fromJson({
        'phases': [],
        'events': [],
        'integrity': {
          'status': 'verified',
          'errors': [],
          'chains': [
            {
              'name': 'user',
              'label': 'Patient chain',
              'block_count': 3,
              'latest_block': {
                'index': 2,
                'hash': 'block-hash',
                'prev_hash': 'previous-hash',
                'merkle_root': 'merkle-root',
                'timestamp': '2026-11-29T00:00:00Z',
                'nonce': 7,
              },
              'anchor': {
                'block_index': 2,
                'block_hash': 'block-hash',
                'tx_hash': '0x1234567890abcdef',
                'eth_block': 42,
                'created_at': '2026-11-29T00:00:00Z',
              },
              'errors': [],
            },
          ],
        },
      });

      expect(timeline.integrity.status, 'verified');
      expect(timeline.integrity.chains, hasLength(1));
      final chain = timeline.integrity.chains.single;
      expect(chain.label, 'Patient chain');
      expect(chain.blockCount, 3);
      expect(chain.latestBlock?.index, 2);
      expect(chain.latestBlock?.nonce, 7);
      expect(chain.anchor?.txHash, '0x1234567890abcdef');
      expect(chain.anchor?.ethBlock, 42);
      expect(chain.errors, isEmpty);
    });

    test('missing integrity payload is reported as unavailable', () {
      final timeline = TreatmentTimeline.fromJson({
        'phases': [],
        'events': [],
      });

      expect(timeline.integrity.status, 'unavailable');
      expect(timeline.integrity.chains, isEmpty);
    });
  });
}
