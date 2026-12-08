import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/shootout_game.dart';

/// Playback boundary for Shootout music and cues. Tests can inject a silent or
/// recording implementation without requiring an audio device.
abstract interface class ShootoutAudioService {
  Future<void> startMusic();
  Future<void> stopMusic();
  Future<void> countdownBeep();
  Future<void> finalCountdownWarning();
  Future<void> playTransition();
  Future<void> playTimeout();
  Future<void> playMatchStart();
  Future<void> playMatchEnd();
  Future<void> playPot();
  Future<void> playFoul();
  Future<void> setMasterVolume(double value);
  Future<void> stopEffects();
  Future<void> dispose();
}

class SilentShootoutAudioService implements ShootoutAudioService {
  const SilentShootoutAudioService();
  @override
  Future<void> startMusic() async {}
  @override
  Future<void> stopMusic() async {}
  @override
  Future<void> countdownBeep() async {}
  @override
  Future<void> finalCountdownWarning() async {}
  @override
  Future<void> playTransition() async {}
  @override
  Future<void> playTimeout() async {}
  @override
  Future<void> playMatchStart() async {}
  @override
  Future<void> playMatchEnd() async {}
  @override
  Future<void> playPot() async {}
  @override
  Future<void> playFoul() async {}
  @override
  Future<void> setMasterVolume(double value) async {}
  @override
  Future<void> stopEffects() async {}
  @override
  Future<void> dispose() async {}
}

/// Native playback implementation for original, bundled Shootout sounds.
/// Music and effects use separate players; effects are serialized on one player
/// so countdown sounds cannot stack over one another.
class DeviceShootoutAudioService implements ShootoutAudioService {
  DeviceShootoutAudioService()
    : _music = AudioPlayer(),
      _effects = AudioPlayer();

  final AudioPlayer _music;
  final AudioPlayer _effects;
  bool _musicPlaying = false;
  bool _disposed = false;
  double _volume = .35;

  Future<void> _playEffect(String asset) async {
    if (_disposed) return;
    try {
      await _effects.stop();
      await _effects.setVolume(_volume);
      await _effects.play(AssetSource('audio/$asset.wav'));
    } catch (_) {
      // Audio is an enhancement. A platform audio failure must not interrupt
      // scoring, timer reconciliation, or match persistence.
    }
  }

  @override
  Future<void> startMusic() async {
    if (_disposed || _musicPlaying) return;
    _musicPlaying = true;
    try {
      await _music.setReleaseMode(ReleaseMode.loop);
      await _music.setVolume(_volume * .55);
      await _music.play(AssetSource('audio/shootout_ambient_loop.wav'));
    } catch (_) {
      _musicPlaying = false;
    }
  }

  @override
  Future<void> stopMusic() async {
    if (_disposed) return;
    _musicPlaying = false;
    try {
      await _music.stop();
    } catch (_) {}
  }

  @override
  Future<void> countdownBeep() => _playEffect('shootout_countdown');
  @override
  Future<void> finalCountdownWarning() =>
      _playEffect('shootout_final_warning');
  @override
  Future<void> playTransition() => _playEffect('shootout_transition');
  @override
  Future<void> playTimeout() => _playEffect('shootout_timeout');
  @override
  Future<void> playMatchStart() => _playEffect('shootout_start');
  @override
  Future<void> playMatchEnd() => _playEffect('shootout_finish');
  @override
  Future<void> playPot() => _playEffect('shootout_pot');
  @override
  Future<void> playFoul() => _playEffect('shootout_foul');

  @override
  Future<void> setMasterVolume(double value) async {
    _volume = value.clamp(0.0, 1.0).toDouble();
    if (_disposed) return;
    try {
      await _music.setVolume(_volume * .55);
      await _effects.setVolume(_volume);
    } catch (_) {}
  }

  @override
  Future<void> stopEffects() async {
    if (_disposed) return;
    try {
      await _effects.stop();
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _musicPlaying = false;
    try {
      await _music.stop();
    } catch (_) {}
    try {
      await _effects.stop();
    } catch (_) {}
    await Future.wait([
      _music.dispose().catchError((Object _) {}),
      _effects.dispose().catchError((Object _) {}),
    ]);
  }
}

class ShootoutAudioPreferences {
  static const _musicKey = 'shootout_audio_music';
  static const _effectsKey = 'shootout_audio_effects';
  static const _mutedKey = 'shootout_audio_muted';
  static const _volumeKey = 'shootout_audio_volume';

  Future<ShootoutAudioPreferenceState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final volume = prefs.getDouble(_volumeKey) ?? .35;
    return ShootoutAudioPreferenceState(
      music: prefs.getBool(_musicKey) ?? true,
      effects: prefs.getBool(_effectsKey) ?? true,
      muted: prefs.getBool(_mutedKey) ?? false,
      volume: volume.isFinite ? volume.clamp(0, 1).toDouble() : .35,
    );
  }

  Future<void> save(ShootoutAudioPreferenceState state) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(_musicKey, state.music),
      prefs.setBool(_effectsKey, state.effects),
      prefs.setBool(_mutedKey, state.muted),
      prefs.setDouble(_volumeKey, state.volume),
    ]);
  }
}

class ShootoutAudioPreferenceState {
  const ShootoutAudioPreferenceState({
    required this.music,
    required this.effects,
    required this.muted,
    required this.volume,
  });

  final bool music;
  final bool effects;
  final bool muted;
  final double volume;

  Set<ShootoutAudioSetting> get settings => {
    if (music) ShootoutAudioSetting.music,
    if (effects) ShootoutAudioSetting.effects,
    if (muted) ShootoutAudioSetting.muted,
  };
}

