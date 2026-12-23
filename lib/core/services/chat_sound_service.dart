import 'package:audioplayers/audioplayers.dart';

/// Service dédié aux sons de messagerie (envoi, réception dans la conversation,
/// réception hors conversation).
class ChatSoundService {
  ChatSoundService._();
  static final ChatSoundService instance = ChatSoundService._();

  static const Duration _minGap = Duration(milliseconds: 300);

  AudioPlayer? _player;
  String? activeConversationKey;
  DateTime _lastPlayedAt = DateTime.fromMillisecondsSinceEpoch(0);

  void enterConversation(String key) {
    activeConversationKey = key;
  }

  void leaveConversation(String key) {
    if (activeConversationKey == key) {
      activeConversationKey = null;
    }
  }

  Future<void> playSent() => _playAsset('audio/chat_send.wav');

  Future<void> playReceivedInChat() => _playAsset('audio/chat_receive_in.wav');

  Future<void> playReceivedOutside() => _playAsset('audio/chat_receive_out.wav');

  Future<void> _playAsset(String assetPath) async {
    final now = DateTime.now();
    if (now.difference(_lastPlayedAt) < _minGap) return;
    _lastPlayedAt = now;

    try {
      final player = _player ??= AudioPlayer()
        ..setReleaseMode(ReleaseMode.stop);
      await player.stop();
      await player.play(AssetSource(assetPath), volume: 0.75);
    } catch (_) {
      // Ne jamais bloquer le chat si l'audio échoue (ex. plateforme muette / desktop).
    }
  }
}
