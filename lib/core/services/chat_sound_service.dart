import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service centralisé des sons d'interface et de messagerie de Ngenou.
///
/// Utilise `AndroidAudioFocus.none` et `AVAudioSessionCategory.ambient`
/// avec `mixWithOthers` pour ne **jamais** couper ni mettre en pause
/// la musique ou tout audio externe en cours de lecture.
class ChatSoundService {
  ChatSoundService._();
  static final ChatSoundService instance = ChatSoundService._();

  static const String _appSoundsPrefKey = 'app_sounds_enabled_v1';
  static const Duration _sameSoundMinGap = Duration(milliseconds: 160);

  AudioPlayer? _player;
  String? activeConversationKey;
  final Map<String, DateTime> _lastPlayedByAsset = {};
  bool _appSoundsEnabled = true;
  bool _prefsLoaded = false;

  bool get appSoundsEnabled => _appSoundsEnabled;

  /// Charge la préférence globale « Sons de l'application ».
  Future<bool> loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _appSoundsEnabled = prefs.getBool(_appSoundsPrefKey) ?? true;
      _prefsLoaded = true;
    } catch (_) {
      _prefsLoaded = true;
    }
    return _appSoundsEnabled;
  }

  /// Active ou désactive globalement les sons d'interface et de messagerie.
  Future<void> setAppSoundsEnabled(bool enabled) async {
    _appSoundsEnabled = enabled;
    _prefsLoaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_appSoundsPrefKey, enabled);
    } catch (_) {}
    if (enabled) {
      await _playAsset('audio/ui_tap.wav', volume: 0.7);
    }
  }

  void enterConversation(String key) {
    activeConversationKey = key;
  }

  void leaveConversation(String key) {
    if (activeConversationKey == key) {
      activeConversationKey = null;
    }
  }

  // ── Messagerie & interactions sociales ─────────────────────────────────────

  Future<void> playSent() => _playAsset('audio/chat_send.wav', volume: 0.72);

  Future<void> playReceivedInChat() =>
      _playAsset('audio/chat_receive_in.wav', volume: 0.68);

  Future<void> playReceivedOutside() =>
      _playAsset('audio/chat_receive_out.wav', volume: 0.78);

  Future<void> playUseful() => _playAsset('audio/ui_useful.wav', volume: 0.70);

  Future<void> playMessageHold() =>
      _playAsset('audio/chat_hold.wav', volume: 0.55);

  Future<void> playReactionPick() =>
      _playAsset('audio/chat_react.wav', volume: 0.72);

  // ── Feedback pédagogique & interface ───────────────────────────────────────

  Future<void> playCorrect() =>
      _playAsset('audio/ui_correct.wav', volume: 0.76);

  Future<void> playWrong() => _playAsset('audio/ui_wrong.wav', volume: 0.68);

  Future<void> playSuccess() =>
      _playAsset('audio/ui_success.wav', volume: 0.80);

  Future<void> playFlip() => _playAsset('audio/ui_flip.wav', volume: 0.58);

  Future<void> playTap() => _playAsset('audio/ui_tap.wav', volume: 0.45);

  Future<void> playRecordStart() =>
      _playAsset('audio/ui_record_start.wav', volume: 0.70);

  Future<void> playRecordStop() =>
      _playAsset('audio/ui_record_stop.wav', volume: 0.70);

  Future<void> playAdded() => _playAsset('audio/ui_added.wav', volume: 0.74);

  Future<void> playUpdateDone() =>
      _playAsset('audio/ui_update_done.wav', volume: 0.78);

  Future<AudioPlayer> _ensurePlayer() async {
    if (_player != null) return _player!;
    final player = AudioPlayer();
    await player.setReleaseMode(ReleaseMode.stop);
    if (!kIsWeb) {
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            isSpeakerphoneOn: false,
            stayAwake: false,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.assistanceSonification,
            audioFocus: AndroidAudioFocus.none,
          ),
          iOS: AudioContextIOS(
            category: AVAudioSessionCategory.ambient,
            options: const {AVAudioSessionOptions.mixWithOthers},
          ),
        ),
      );
    }
    _player = player;
    return player;
  }

  Future<void> _playAsset(String assetPath, {double volume = 0.75}) async {
    if (!_prefsLoaded) {
      await loadPreferences();
    }
    if (!_appSoundsEnabled) return;

    final now = DateTime.now();
    final last = _lastPlayedByAsset[assetPath];
    if (last != null && now.difference(last) < _sameSoundMinGap) return;
    _lastPlayedByAsset[assetPath] = now;

    try {
      final player = await _ensurePlayer();
      await player.stop();
      await player.play(AssetSource(assetPath), volume: volume);
    } catch (_) {
      // Ne jamais bloquer l'UI si l'audio échoue (ex. plateforme muette / desktop).
    }
  }
}
