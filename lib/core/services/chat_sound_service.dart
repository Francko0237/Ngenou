import 'package:audioplayers/audioplayers.dart';

/// Service dédié aux sons de messagerie (envoi, réception dans la conversation,
/// réception hors conversation).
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

  Future<void> _playAsset(String assetPath, {double volume = 0.75}) async {
    final now = DateTime.now();
    final last = _lastPlayedByAsset[assetPath];
    if (last != null && now.difference(last) < _sameSoundMinGap) return;
    _lastPlayedByAsset[assetPath] = now;

    try {
      final player = _player ??= AudioPlayer()
        ..setReleaseMode(ReleaseMode.stop);
      await player.stop();
      await player.play(AssetSource(assetPath), volume: volume);
    } catch (_) {
      // Ne jamais bloquer l'UI si l'audio échoue (ex. plateforme muette / desktop).
    }
  }
}
