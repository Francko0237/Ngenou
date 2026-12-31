import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Service centralisé des sons d'interface et de messagerie de Ngenou.
///
/// - Utilise `AndroidAudioFocus.none` et `AVAudioSessionCategory.ambient`
///   avec `mixWithOthers` sur Android/iOS pour ne **jamais** couper ni mettre
///   en pause la musique ou tout audio externe en cours de lecture.
/// - Utilise un petit pool rotatif de lecteurs avec `ReleaseMode.release`
///   afin d'éviter tout blocage GStreamer sur Linux/Windows desktop et de
///   permettre la lecture fluide de sons courts successifs.
class ChatSoundService {
  ChatSoundService._();
  static final ChatSoundService instance = ChatSoundService._();

  static const String _appSoundsPrefKey = 'app_sounds_enabled_v1';
  static const Duration _sameSoundMinGap = Duration(milliseconds: 140);
  static const int _poolSize = 3;

  final List<AudioPlayer> _players = [];
  int _nextPlayerIndex = 0;
  String? activeConversationKey;
  final Map<String, DateTime> _lastPlayedByAsset = {};
  bool _appSoundsEnabled = true;
  bool _prefsLoaded = false;

  bool get appSoundsEnabled => _appSoundsEnabled;

  bool get _supportsAudioContext =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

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
      await _playAsset('audio/ui_tap.wav', volume: 0.78);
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

  Future<void> playSent() => _playAsset('audio/chat_send.wav', volume: 0.80);

  Future<void> playReceivedInChat() =>
      _playAsset('audio/chat_receive_in.wav', volume: 0.78);

  Future<void> playReceivedOutside() =>
      _playAsset('audio/chat_receive_out.wav', volume: 0.86);

  Future<void> playUseful() => _playAsset('audio/ui_useful.wav', volume: 0.78);

  Future<void> playMessageHold() =>
      _playAsset('audio/chat_hold.wav', volume: 0.65);

  Future<void> playReactionPick() =>
      _playAsset('audio/chat_react.wav', volume: 0.78);

  // ── Feedback pédagogique & interface ───────────────────────────────────────

  Future<void> playCorrect() =>
      _playAsset('audio/ui_correct.wav', volume: 0.82);

  Future<void> playWrong() => _playAsset('audio/ui_wrong.wav', volume: 0.76);

  Future<void> playSuccess() =>
      _playAsset('audio/ui_success.wav', volume: 0.86);

  Future<void> playFlip() => _playAsset('audio/ui_flip.wav', volume: 0.68);

  Future<void> playTap() => _playAsset('audio/ui_tap.wav', volume: 0.56);

  Future<void> playRecordStart() =>
      _playAsset('audio/ui_record_start.wav', volume: 0.78);

  Future<void> playRecordStop() =>
      _playAsset('audio/ui_record_stop.wav', volume: 0.78);

  Future<void> playAdded() => _playAsset('audio/ui_added.wav', volume: 0.80);

  Future<void> playUpdateDone() =>
      _playAsset('audio/ui_update_done.wav', volume: 0.85);

  Future<AudioPlayer> _acquirePlayer() async {
    if (_players.length < _poolSize) {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.release);
      if (_supportsAudioContext) {
        try {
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
        } catch (e) {
          debugPrint('[ChatSoundService] setAudioContext ignoré: $e');
        }
      }
      _players.add(player);
      return player;
    }

    final player = _players[_nextPlayerIndex % _players.length];
    _nextPlayerIndex = (_nextPlayerIndex + 1) % _players.length;
    return player;
  }

  Future<void> _playAsset(String assetPath, {double volume = 0.82}) async {
    if (!_prefsLoaded) {
      await loadPreferences();
    }
    if (!_appSoundsEnabled) return;

    final now = DateTime.now();
    final last = _lastPlayedByAsset[assetPath];
    if (last != null && now.difference(last) < _sameSoundMinGap) return;
    _lastPlayedByAsset[assetPath] = now;

    try {
      final player = await _acquirePlayer();
      if (player.state == PlayerState.playing) {
        await player.stop();
      }
      await player.play(AssetSource(assetPath), volume: volume);
    } catch (e) {
      debugPrint('[ChatSoundService] Impossible de jouer $assetPath: $e');
    }
  }
}
