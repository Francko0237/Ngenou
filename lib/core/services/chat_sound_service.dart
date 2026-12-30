import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Service dédié aux sons de messagerie (envoi, réception dans la conversation,
/// réception hors conversation, likes/utile, réactions).
///
/// Utilise `AndroidAudioFocus.none` et `AVAudioSessionCategory.ambient`
/// avec `mixWithOthers` pour ne **jamais** couper ni mettre en pause
/// la musique ou tout audio externe en cours de lecture.
class ChatSoundService {
  ChatSoundService._();
  static final ChatSoundService instance = ChatSoundService._();

  static const Duration _sameSoundMinGap = Duration(milliseconds: 220);

  AudioPlayer? _player;
  String? activeConversationKey;
  final Map<String, DateTime> _lastPlayedByAsset = {};

  void enterConversation(String key) {
    activeConversationKey = key;
  }

  void leaveConversation(String key) {
    if (activeConversationKey == key) {
      activeConversationKey = null;
    }
  }

  Future<void> playSent() => _playAsset('audio/chat_send.wav', volume: 0.75);

  Future<void> playReceivedInChat() =>
      _playAsset('audio/chat_receive_in.wav', volume: 0.75);

  Future<void> playReceivedOutside() =>
      _playAsset('audio/chat_receive_out.wav', volume: 0.75);

  Future<void> playUseful() => _playAsset('audio/ui_useful.wav', volume: 0.72);

  Future<void> playMessageHold() =>
      _playAsset('audio/chat_hold.wav', volume: 0.55);

  Future<void> playReactionPick() =>
      _playAsset('audio/chat_react.wav', volume: 0.72);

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
