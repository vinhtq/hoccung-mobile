import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/models.dart';

/// Rewards for right answers: screens call [Rewards.show]; the RewardLayer in the learner shell shows the
/// confetti, the "+1 ⭐" and a new sticker, and plays a short chime. Only when the reward's `fun` is on
/// (lớp 1–5 by default; a parent can change it in the learner's profile).
class Rewards {
  Rewards._();

  /// The latest reward to celebrate (the layer clears it when done).
  static final latest = ValueNotifier<Reward?>(null);

  /// The star counter beside the learner (set from the profile, then from each reward).
  static final stars = ValueNotifier<int>(0);

  static final soundOn = ValueNotifier<bool>(true);
  static const _soundKey = 'reward_sound';
  static const _store = FlutterSecureStorage();
  static AudioPlayer? _player;

  static Future<void> loadSound() async {
    try {
      soundOn.value = await _store.read(key: _soundKey) != 'off';
    } catch (_) {
      soundOn.value = true;
    }
  }

  static Future<void> setSound(bool on) async {
    soundOn.value = on;
    try {
      await _store.write(key: _soundKey, value: on ? 'on' : 'off');
    } catch (_) {}
  }

  static void show(Reward? r) {
    if (r == null) return;
    stars.value = r.stars;
    if (!r.fun) return;
    latest.value = r;
    HapticFeedback.mediumImpact();
    _chime(r.sticker != null);
  }

  /// A short chime for a game (a hit on the boss, a matched pair), when the sound is on.
  static void ding() => _chime(false);

  static Future<void> _chime(bool big) async {
    if (!soundOn.value) return;
    try {
      final p = _player ??= AudioPlayer()..setReleaseMode(ReleaseMode.stop);
      // Mixes with other sound (e.g. reading aloud) instead of stopping it.
      await p.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers, respectSilence: true).build(),
      );
      await p.stop();
      await p.play(AssetSource(big ? 'sounds/sticker.wav' : 'sounds/star.wav'), volume: 0.7);
    } catch (e) {
      debugPrint('reward sound: $e');
    }
  }
}
