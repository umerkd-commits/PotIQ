import 'package:cueiq_mobile/features/match_archive/personal_match_archive_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const owner = 'account-a';
  const other = 'account-b';

  test('all six local mode payload layouts remain account scoped', () {
    expect(personalMatchArchiveModes, contains(personalArchiveDoublesV1Mode));
    expect(personalMatchArchiveModes, contains(personalArchiveDoublesV2Mode));
    final payloads = <Map<String, Object?>>[
      {
        'match': {'id': 's', 'createdBy': owner, 'players': []},
        'events': const [],
      },
      {
        'match': {'id': 'd', 'createdBy': owner, 'players': []},
        'events': const [],
      },
      {
        'schemaVersion': 1,
        'match': {'id': 'p', 'createdBy': owner, 'participants': []},
      },
      {
        'schemaVersion': 1,
        'match': {'id': 'c', 'createdBy': owner, 'players': []},
      },
      {
        'schemaVersion': 1,
        'match': {'id': 't', 'createdBy': owner, 'players': []},
      },
      {
        'metadata': {'auditEvents': const []},
        'snapshot': {
          'match': {'id': 'so', 'createdBy': owner, 'players': []},
          'events': const [],
        },
      },
    ];

    expect(
      payloads.every((payload) => archiveBelongsToAccount(payload, owner)),
      isTrue,
    );
    expect(
      payloads.any((payload) => archiveBelongsToAccount(payload, other)),
      isFalse,
    );
    expect(payloads.map(archiveMatchId), ['s', 'd', 'p', 'c', 't', 'so']);
  });

  test('registered participant ownership allows personal recovery', () {
    expect(
      archiveBelongsToAccount({
        'match': {
          'id': 'match',
          'createdBy': other,
          'players': [
            {'userId': owner},
          ],
        },
      }, owner),
      isTrue,
    );
  });

  test('append-only histories distinguish retry, extension and divergence', () {
    Map<String, Object?> withEvents(List<String> ids) => {
      'events': [
        for (final id in ids) {'id': id},
      ],
    };

    expect(
      compareArchiveEvents(withEvents(['e1']), withEvents(['e1'])),
      ArchiveEventRelation.sameEvents,
    );
    expect(
      compareArchiveEvents(withEvents(['e1']), withEvents(['e1', 'e2'])),
      ArchiveEventRelation.remoteIsPrefix,
    );
    expect(
      compareArchiveEvents(withEvents(['e1', 'e2']), withEvents(['e1'])),
      ArchiveEventRelation.localIsPrefix,
    );
    expect(
      compareArchiveEvents(
        withEvents(['e1', 'remote']),
        withEvents(['e1', 'local']),
      ),
      ArchiveEventRelation.diverged,
    );
    expect(
      compareArchiveEvents(withEvents([]), withEvents([])),
      ArchiveEventRelation.diverged,
      reason: 'Empty-event payload differences must not authorize overwrite.',
    );
  });

  test('same event IDs with different event contents are a conflict', () {
    Map<String, Object?> withEvent({
      required String action,
      bool uploaded = false,
      String origin = 'device-a',
    }) => {
      'events': [
        {
          'id': 'event-1',
          'type': 'scoring',
          'action': {'type': action},
          'localSequence': 1,
          'originDeviceId': origin,
          'uploaded': uploaded,
        },
      ],
    };

    expect(
      compareArchiveEvents(
        withEvent(action: 'red', uploaded: true),
        withEvent(action: 'colour', origin: 'device-b'),
      ),
      ArchiveEventRelation.diverged,
    );
    expect(
      compareArchiveEvents(
        withEvent(action: 'red', uploaded: true),
        withEvent(action: 'red', origin: 'device-b'),
      ),
      ArchiveEventRelation.sameEvents,
      reason: 'Upload markers and device-local metadata are not event content.',
    );
  });

  test('an append with changed shared event contents is not safe to retry', () {
    Map<String, Object?> withEvents(
      String sharedAction, {
      bool append = false,
    }) => {
      'events': [
        {'id': 'event-1', 'action': sharedAction},
        if (append) {'id': 'event-2', 'action': 'foul'},
      ],
    };

    expect(
      compareArchiveEvents(
        withEvents('red'),
        withEvents('colour', append: true),
      ),
      ArchiveEventRelation.diverged,
    );
  });

  test(
    'archive reconciliation restores only a genuinely newer remote prefix',
    () {
      expect(
        archiveSyncStatusForRelation(ArchiveEventRelation.remoteIsPrefix),
        isNull,
        reason: 'A remote prefix means this device has a safe local append.',
      );
      expect(
        archiveSyncStatusForRelation(ArchiveEventRelation.localIsPrefix),
        PersonalArchiveSyncStatus.remoteAhead,
        reason: 'Remote has the appended events and should restore locally.',
      );
      expect(
        archiveSyncStatusForRelation(ArchiveEventRelation.diverged),
        PersonalArchiveSyncStatus.conflict,
      );
    },
  );

  test('exhausted retries are not mislabeled as conflicts when histories are prefixes', () {
    expect(
      archiveSyncStatusAfterRetryExhaustion(
        ArchiveEventRelation.remoteIsPrefix,
      ),
      PersonalArchiveSyncStatus.retryable,
    );
    expect(
      archiveSyncStatusAfterRetryExhaustion(ArchiveEventRelation.sameEvents),
      PersonalArchiveSyncStatus.retryable,
    );
    expect(
      archiveSyncStatusAfterRetryExhaustion(ArchiveEventRelation.localIsPrefix),
      PersonalArchiveSyncStatus.remoteAhead,
    );
    expect(
      archiveSyncStatusAfterRetryExhaustion(ArchiveEventRelation.diverged),
      PersonalArchiveSyncStatus.conflict,
    );
  });

  test('Shootout archive ordering includes scoring and clock audit IDs', () {
    expect(
      archiveEventIds({
        'metadata': {
          'auditEvents': [
            {'id': 'timeout-1'},
          ],
        },
        'snapshot': {
          'events': [
            {'id': 'shot-1'},
          ],
        },
      }),
      ['shot-1', 'timeout-1'],
    );
  });

  test('Shootout event comparison merges scoring and audit chronology', () {
    expect(
      archiveEventIds({
        'metadata': {
          'auditEvents': [
            {'id': 'timeout-1', 'createdAt': '2026-12-07T12:00:02Z'},
          ],
        },
        'snapshot': {
          'events': [
            {'id': 'shot-1', 'createdAt': '2026-12-07T12:00:01Z'},
            {'id': 'shot-2', 'createdAt': '2026-12-07T12:00:03Z'},
          ],
        },
      }),
      ['shot-1', 'timeout-1', 'shot-2'],
    );
  });
}
