import 'package:cueiq_mobile/features/shootout/data/shootout_audio_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('audio preferences default to restrained enabled audio', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = ShootoutAudioPreferences();

    final loaded = await preferences.load();

    expect(loaded.music, isTrue);
    expect(loaded.effects, isTrue);
    expect(loaded.muted, isFalse);
    expect(loaded.volume, .35);
  });

  test('audio preferences survive reload', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = ShootoutAudioPreferences();
    const chosen = ShootoutAudioPreferenceState(
      music: false,
      effects: true,
      muted: true,
      volume: .62,
    );

    await preferences.save(chosen);

    final loaded = await preferences.load();
    expect(loaded.music, isFalse);
    expect(loaded.effects, isTrue);
    expect(loaded.muted, isTrue);
    expect(loaded.volume, .62);
  });

  testWidgets('all original Shootout cues are bundled as playable WAV assets', (
    tester,
  ) async {
    const assets = [
      'shootout_ambient_loop.wav',
      'shootout_countdown.wav',
      'shootout_final_warning.wav',
      'shootout_timeout.wav',
      'shootout_transition.wav',
      'shootout_start.wav',
      'shootout_finish.wav',
      'shootout_pot.wav',
      'shootout_foul.wav',
    ];

    for (final asset in assets) {
      final data = await rootBundle.load('assets/audio/$asset');
      expect(data.lengthInBytes, greaterThan(44), reason: asset);
      expect(data.getUint32(0), 0x52494646, reason: '$asset RIFF header');
      expect(data.getUint32(8), 0x57415645, reason: '$asset WAVE header');
    }
  });
}
