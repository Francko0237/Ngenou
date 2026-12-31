import 'dart:async';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/providers/custom_courses_provider.dart';
import '../../../core/providers/defis_provider.dart';
import '../../../core/providers/locale_provider.dart';
import '../../../core/providers/progression_provider.dart';
import '../../../core/providers/projets_provider.dart';
import '../../../core/providers/schedule_provider.dart';
import '../../../core/services/ai_app_tools_registry.dart';
import '../../../core/services/ai_tutor_history_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/offline_message_queue_service.dart';
import '../../../core/utils/error_formatter.dart';
import '../../../core/services/ai_tutor_service.dart';
import '../../../core/models/deep_seek_model.dart';
import '../../../core/services/quota_guard.dart';
import '../../../core/widgets/ai_response_card.dart';
import '../../../core/widgets/ngenou_feedback.dart';
import '../../../core/widgets/speech_input_bar.dart';
import '../../../core/services/tts_service.dart';

/// Bottom sheet de chat avec Ngenou, contextuel à la leçon en cours.
class AiTutorChatSheet extends StatefulWidget {
  final LessonContext lessonContext;
  final String historyKey;

  const AiTutorChatSheet({
    super.key,
    required this.lessonContext,
    required this.historyKey,
  });

  @override
  State<AiTutorChatSheet> createState() => _AiTutorChatSheetState();
}

class _AiTutorChatSheetState extends State<AiTutorChatSheet> {
  final List<TutorMessage> _messages = [];
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  bool _isLoading = false;
  String? _toolStatusLabel;
  bool _isInitLoading = true;
  DeepSeekModel _selectedModel = DeepSeekModel.flash;

  /// True quand l'utilisateur scrolle manuellement — suspend l'auto-scroll
  bool _userIsScrolling = false;
  bool _showScrollDown = false;

  // Variables pour stocker la réponse complète afin d'éviter les coupures à la fermeture
  String _currentFullReply = '';
  DateTime? _currentReplyTimestamp;
  List<AiScheduleProposal> _currentProposals = const [];
  Timer? _typewriterTimer;

  /// True si le dernier message envoyé vient de la saisie vocale
  /// → la réponse de l'IA sera lue automatiquement
  bool _lastInputWasVoice = false;

  List<String> _suggestions(BuildContext context) => [
        context.t('lesson_ui.tutor_suggestion_1'),
        context.t('lesson_ui.tutor_suggestion_2'),
        context.t('lesson_ui.tutor_suggestion_3'),
        context.t('lesson_ui.tutor_suggestion_4'),
      ];

  int _lastQueueSentRev = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScrollChanged);
    _lastQueueSentRev = OfflineMessageQueueService.instance.sentRevision;
    OfflineMessageQueueService.instance.addListener(_onOfflineQueueChanged);
    OfflineMessageQueueService.instance.init();
    _loadPersistedHistory();
  }

  void _onOfflineQueueChanged() {
    if (!mounted) return;
    final currentRev = OfflineMessageQueueService.instance.sentRevision;
    if (currentRev != _lastQueueSentRev) {
      _lastQueueSentRev = currentRev;
      _loadPersistedHistory();
    } else {
      setState(() {});
    }
  }

  void _jumpToBottom() {
    if (_scroll.hasClients) {
      _scroll.jumpTo(0.0);
    }
  }

  void _onScrollChanged() {
    final nearBottom = _isNearBottom();
    // Réactive l'auto-scroll si on revient près du bas (seuil de 45 pixels, soit <= 45 en reverse)
    if (_scroll.hasClients) {
      if (_scroll.position.pixels <= 45) {
        _userIsScrolling = false;
      }
    }
    final shouldShow = !nearBottom;
    if (shouldShow != _showScrollDown) {
      setState(() => _showScrollDown = shouldShow);
    }
  }

  Future<void> _loadPersistedHistory() async {
    final loaded = await AiTutorHistoryService.loadHistory(widget.historyKey);
    if (mounted) {
      setState(() {
        _messages
            .clear(); // Vider avant de charger pour éviter les doublons au rechargement
        _messages.addAll(loaded);
        _isInitLoading = false;
      });
      // S'assurer de sauter directement tout en bas à la fin du rendu initial (qui est 0.0)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _jumpToBottom();
      });
    }
  }

  @override
  void dispose() {
    OfflineMessageQueueService.instance.removeListener(_onOfflineQueueChanged);
    _scroll.removeListener(_onScrollChanged);
    if (_typewriterTimer != null && _typewriterTimer!.isActive) {
      _typewriterTimer!.cancel();
      // Sauvegarder immédiatement le message complet avant la destruction
      if (_messages.isNotEmpty && _messages.last.role == 'assistant') {
        _messages[_messages.length - 1] = TutorMessage(
          role: 'assistant',
          content: _currentFullReply,
          timestamp: _currentReplyTimestamp ?? DateTime.now(),
          scheduleProposals: _currentProposals,
        );
        AiTutorHistoryService.saveHistory(widget.historyKey, _messages);
      }
    }
    // Stopper la lecture TTS si le sheet est fermé
    TtsService.instance.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  AiToolContext _buildToolContext() {
    T? tryRead<T>() {
      try {
        return Provider.of<T>(context, listen: false);
      } catch (_) {
        return null;
      }
    }

    return AiToolContext(
      customCourses: tryRead<CustomCoursesProvider>(),
      progression: tryRead<ProgressionProvider>(),
      projets: tryRead<ProjetsProvider>(),
      schedule: tryRead<ScheduleProvider>(),
      defis: tryRead<DefisProvider>(),
    );
  }

  Future<void> _send(String text) async {
    final question = text.trim();
    if (question.isEmpty || _isLoading) return;
    _input.clear();
    FocusScope.of(context).unfocus();

    final langOpt = LocaleProvider.currentOption;
    final effectiveContext = langOpt.code != 'fr'
        ? LessonContext(
            matiereNom: widget.lessonContext.matiereNom,
            notionNom: widget.lessonContext.notionNom,
            sectionTitre: widget.lessonContext.sectionTitre,
            sectionContenu:
                '${widget.lessonContext.sectionContenu}\n\n[App language: ${langOpt.englishName} (${langOpt.nativeName}). Respond strictly in the learner\'s language (default: ${langOpt.nativeName}). Keep French algorithm pseudocode keywords (Algorithme, Var, Début, Fin, Si, Alors, Sinon, Pour, TantQue, Répéter, Ecrire, Lire, etc.) intact.]',
          )
        : widget.lessonContext;

    bool isOnline = true;
    try {
      isOnline = Provider.of<ConnectivityService>(
        context,
        listen: false,
      ).hasConnection;
    } catch (_) {
      isOnline = true;
    }

    if (!isOnline) {
      await OfflineMessageQueueService.instance.enqueueAiMessage(
        sessionKey: widget.historyKey,
        body: question,
        modelName: _selectedModel.name,
        lessonContext: effectiveContext,
      );
      if (mounted) {
        showOfflineRequiredSnackBar(
          context,
          message: context.tRead('ai_chat.queued_offline_snack'),
        );
      }
      _scrollToBottom(force: true);
      return;
    }

    final userMsg = TutorMessage(
      role: 'user',
      content: question,
      timestamp: DateTime.now(),
    );

    setState(() {
      _messages.add(userMsg);
      _isLoading = true;
      _toolStatusLabel = null;
    });
    _scrollToBottom(force: true);

    try {
      final tutorResponse = await AiTutorService.ask(
        context: effectiveContext,
        history: _messages,
        model: _selectedModel,
        toolContext: _buildToolContext(),
        onToolStatus: (label) {
          if (mounted) {
            setState(() => _toolStatusLabel = label);
          }
        },
      );
      if (mounted) {
        setState(() {
          _isLoading = false;
          _toolStatusLabel = null;
        });
        // Fallback Pro → Flash : snackbar + l'appel a quand même eu lieu
        if (tutorResponse.fallbackMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(tutorResponse.fallbackMessage!),
              duration: const Duration(seconds: 4),
              backgroundColor: const Color(0xFF3498DB),
            ),
          );
        }
        await _animateResponse(
          tutorResponse.content,
          proposals: tutorResponse.scheduleProposals,
        );
        // Lecture auto si la saisie était vocale
        if (_lastInputWasVoice && mounted) {
          _lastInputWasVoice = false;
          final lastMsg = _messages.lastWhere(
            (m) => m.role == 'assistant',
            orElse: () =>
                TutorMessage(role: '', content: '', timestamp: DateTime.now()),
          );
          if (lastMsg.content.isNotEmpty) {
            TtsService.instance.speak(
              lastMsg.content,
              msgId: lastMsg.timestamp.millisecondsSinceEpoch.toString(),
            );
          }
        }
      }
    } on QuotaExceededException catch (e) {
      // ── Quota bloqué (limite = 0) ────────────────────────────────────
      // Message éphémère dans le chat — aucun appel API n'a été fait.
      // On retire le message utilisateur et on affiche le message quota
      // sans sauvegarder en base.
      if (mounted) {
        setState(() {
          if (_messages.isNotEmpty && _messages.last.role == 'user') {
            _messages.removeLast();
          }
          _messages.add(
            TutorMessage(
              role: 'assistant',
              content: e.message,
              timestamp: DateTime.now(),
            ),
          );
          _isLoading = false;
          _toolStatusLabel = null;
        });
        _scrollToBottom(force: true);
        // NE PAS appeler saveHistory → éphémère
      }
    } catch (e) {
      if (mounted) {
        if (isNetworkError(e)) {
          setState(() {
            _messages.remove(userMsg);
            _isLoading = false;
          });
          await OfflineMessageQueueService.instance.enqueueAiMessage(
            sessionKey: widget.historyKey,
            body: question,
            modelName: _selectedModel.name,
            lessonContext: effectiveContext,
          );
          if (mounted) {
            showOfflineRequiredSnackBar(
              context,
              message: context.tRead('ai_chat.queued_offline_snack'),
            );
          }
          _scrollToBottom(force: true);
          return;
        }
        final errorMsg = formatUserError(e);
        // Log temporaire pour debug — à retirer après diagnostic
        debugPrint('=== ERREUR IA BRUTE : $e ===');
        debugPrint('=== TYPE : ${e.runtimeType} ===');
        setState(() {
          _messages.add(
            TutorMessage(
              role: 'assistant',
              content: '⚠️ $errorMsg',
              timestamp: DateTime.now(),
            ),
          );
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _animateResponse(
    String reply, {
    List<AiScheduleProposal> proposals = const [],
  }) async {
    final timestamp = DateTime.now();
    _currentFullReply = reply;
    _currentReplyTimestamp = timestamp;
    _currentProposals = proposals;
    int charIndex = 0;
    const charsPerTick = 4;
    final messages = _messages; // référence locale pour accès post-dispose

    setState(() {
      messages.add(
        TutorMessage(
          role: 'assistant',
          content: '',
          timestamp: timestamp,
          scheduleProposals: proposals,
        ),
      );
    });

    final completer = Completer<void>();
    _typewriterTimer = Timer.periodic(const Duration(milliseconds: 20), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        if (messages.isNotEmpty && messages.last.role == 'assistant') {
          final idx = messages.length - 1;
          messages[idx] = TutorMessage(
            role: 'assistant',
            content: reply,
            timestamp: timestamp,
            scheduleProposals: proposals,
          );
          AiTutorHistoryService.saveHistory(widget.historyKey, messages);
        }
        if (!completer.isCompleted) completer.complete();
        return;
      }
      if (charIndex >= reply.length) {
        timer.cancel();
        setState(() {
          messages[messages.length - 1] = TutorMessage(
            role: 'assistant',
            content: reply,
            timestamp: timestamp,
            scheduleProposals: proposals,
          );
        });
        AiTutorHistoryService.saveHistory(widget.historyKey, messages);
        if (!completer.isCompleted) completer.complete();
        return;
      }
      charIndex = (charIndex + charsPerTick).clamp(0, reply.length);
      setState(() {
        messages[messages.length - 1] = TutorMessage(
          role: 'assistant',
          content: reply.substring(0, charIndex),
          timestamp: timestamp,
          scheduleProposals: proposals,
        );
      });
      _scrollToBottomFast();
    });

    return completer.future;
  }

  bool _isNearBottom() {
    if (!_scroll.hasClients) return true;
    return _scroll.position.pixels <= 40;
  }

  /// Scroll instantané (pendant animation typewriter) — suspendu si l'user scrolle
  void _scrollToBottomFast() {
    if (!_scroll.hasClients) return;
    // Si l'utilisateur touche l'écran pour scroller (geste actif détecté par la physique de Flutter)
    if (_scroll.position.userScrollDirection != ScrollDirection.idle) {
      _userIsScrolling = true;
      return;
    }
    if (_userIsScrolling) return; // l'utilisateur lit, on ne force pas
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_userIsScrolling) {
        return; // Sécurité si l'user commence à scroller entre-temps
      }
      if (_scroll.hasClients) {
        _scroll.jumpTo(0.0);
      }
    });
  }

  /// Scroll fluide (navigation normale)
  void _scrollToBottom({bool force = false}) {
    if (!_scroll.hasClients) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients && (force || _isNearBottom())) {
        _scroll
            .animateTo(
              0.0,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
            )
            .then((_) {
              if (force && mounted && _scroll.hasClients) {
                _scroll.jumpTo(0.0);
              }
            });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = context.colors;
    final primary = c.primary;
    final bg = c.background;
    final headerBg = c.cardSurface;
    final headerBorder = c.border;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: Container(
            height: MediaQuery.of(context).size.height * 0.82,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppRadius.sheet),
              ),
            ),
        child: Column(
          children: [
            // ── Handle + Header ──────────────────────────────────────────────
            Container(
              decoration: BoxDecoration(
                color: headerBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border(
                  bottom: BorderSide(
                    color: headerBorder,
                    width: 1,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Container(
                    width: 42,
                    height: 5,
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2A364F) : Colors.grey[300],
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    primary.withValues(alpha: 0.35),
                                    primary.withValues(alpha: 0.1),
                                  ],
                                ),
                                border: Border.all(
                                  color: primary.withValues(alpha: 0.4),
                                  width: 1.5,
                                ),
                              ),
                              padding: const EdgeInsets.all(2),
                              child: ClipOval(
                                child: Image.asset(
                                  'assets/images/launcher_icon.png',
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                width: 11,
                                height: 11,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF2DD4BF),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: headerBg,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ngenou',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                  color: isDark ? Colors.white : Colors.black87,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              Text(
                                widget.lessonContext.sectionTitre.isNotEmpty
                                    ? widget.lessonContext.sectionTitre
                                    : context.t('lesson_ui.tutor_online_subtitle'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: primary,
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        // Sélecteur de modèle compact
                        _buildSheetModelSelector(isDark, primary),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: () => Navigator.pop(context),
                          icon: Icon(
                            Icons.close_rounded,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),

            // ── Zone messages (LLM-style full width layout) ──────────────────
            Expanded(
              child: _isInitLoading
                  ? const Center(child: CircularProgressIndicator())
                  : (_messages.isEmpty &&
                        OfflineMessageQueueService.instance
                            .pendingForAi(widget.historyKey)
                            .isEmpty)
                  ? _buildWelcome(isDark, primary)
                  : Stack(
                      children: [
                        NotificationListener<ScrollNotification>(
                          onNotification: (notification) {
                            if (notification is UserScrollNotification) {
                              // L'utilisateur touche et scrolle : suspend l'auto-scroll
                              _userIsScrolling = true;
                            } else if (notification is ScrollEndNotification) {
                              if (_scroll.position.pixels <= 45) {
                                _userIsScrolling = false;
                              }
                            }
                            return false;
                          },
                          child: Builder(
                            builder: (ctx) {
                              final pendingQueue = OfflineMessageQueueService
                                  .instance
                                  .pendingForAi(widget.historyKey);
                              final typingSlot = _isLoading ? 1 : 0;
                              final totalCount =
                                  _messages.length + pendingQueue.length + typingSlot;
                              return ListView.builder(
                                controller: _scroll,
                                reverse: true,
                                padding: EdgeInsets.zero,
                                itemCount: totalCount,
                                itemBuilder: (context, i) {
                                  if (_isLoading && i == 0) {
                                    return _buildTypingIndicator(
                                      isDark,
                                      primary,
                                    );
                                  }
                                  final pos = i - typingSlot;
                                  if (pos < pendingQueue.length) {
                                    final qIdx = pendingQueue.length - 1 - pos;
                                    return _buildQueuedAiBubble(
                                      pendingQueue[qIdx],
                                      isDark,
                                      primary,
                                    );
                                  }
                                  final msgIndex =
                                      _messages.length -
                                      1 -
                                      (pos - pendingQueue.length);
                                  return _buildLLMMessageRow(
                                    _messages[msgIndex],
                                    isDark,
                                    primary,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                        // Bouton "descendre"
                        if (_showScrollDown)
                          Positioned(
                            bottom: 12,
                            right: 16,
                            child: Material(
                              key: const ValueKey('scroll_down_btn'),
                              color: Colors.transparent,
                              type: MaterialType.transparency,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(19),
                                onTap: () {
                                  setState(() {
                                    _userIsScrolling = false;
                                    _showScrollDown = false;
                                  });
                                  _scrollToBottom(force: true);
                                },
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF2A2A2A)
                                        : Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.grey[700]!
                                          : Colors.grey[300]!,
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.15),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: isDark
                                        ? Colors.grey[300]
                                        : Colors.grey[700],
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
            ),

            // ── Champ de saisie ──────────────────────────────────────────────
            Container(
              padding: EdgeInsets.only(
                left: 16,
                right: 16,
                top: 12,
                bottom:
                    12 +
                    (MediaQuery.of(context).viewInsets.bottom == 0
                        ? MediaQuery.of(context).padding.bottom
                        : 0),
              ),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF131929) : Colors.white,
                border: Border(
                  top: BorderSide(
                    color: isDark
                        ? const Color(0xFF1F293D)
                        : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                ),
              ),
              child: SpeechInputBar(
                controller: _input,
                isDark: isDark,
                primary: primary,
                isLoading: _isLoading,
                onSend: _send,
                onSendVoice: (text) {
                  _lastInputWasVoice = true;
                  _send(text);
                },
                onStop: _stop,
                hintText: context.t('lesson_ui.tutor_input_hint'),
              ),
            ),
          ],
        ),
      ),
        ),
      ),
    );
  }

  // ── Stop ────────────────────────────────────────────────────────────────

  /// Arrête la réponse en cours (typewriter + requête HTTP).
  /// Le message partiel déjà affiché est conservé dans le chat.
  void _stop() {
    if (_typewriterTimer != null && _typewriterTimer!.isActive) {
      _typewriterTimer!.cancel();
      // Sauvegarder l'état partiel
      if (_messages.isNotEmpty && _messages.last.role == 'assistant') {
        final partial = _messages.last.content;
        if (partial.isNotEmpty) {
          AiTutorHistoryService.saveHistory(widget.historyKey, _messages);
        }
      }
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
        _toolStatusLabel = null;
      });
    }
  }

  // ── Sélecteur de modèle compact dans le header ──────────────────────────

  Widget _buildSheetModelSelector(bool isDark, Color primary) {
    final isPro = _selectedModel == DeepSeekModel.pro;
    return GestureDetector(
      onTap: () => _showModelPicker(isDark, primary),
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isPro
              ? const Color(0xFF6C3FE8).withValues(alpha: 0.15)
              : (isDark
                    ? Colors.grey[800]!.withValues(alpha: 0.8)
                    : Colors.grey[200]!),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isPro
                ? const Color(0xFF6C3FE8).withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isPro ? Icons.auto_awesome : Icons.bolt_rounded,
              size: 13,
              color: isPro
                  ? const Color(0xFF6C3FE8)
                  : (isDark ? Colors.grey[300] : Colors.grey[700]),
            ),
            const SizedBox(width: 3),
            Text(
              _selectedModel.label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: isPro
                    ? const Color(0xFF6C3FE8)
                    : (isDark ? Colors.grey[300] : Colors.grey[700]),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.expand_more_rounded,
              size: 13,
              color: isPro
                  ? const Color(0xFF6C3FE8)
                  : (isDark ? Colors.grey[400] : Colors.grey[500]),
            ),
          ],
        ),
      ),
    );
  }

  void _showModelPicker(bool isDark, Color primary) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _LessonModelPickerSheet(
        currentModel: _selectedModel,
        isDark: isDark,
        onSelected: (m) => setState(() => _selectedModel = m),
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _buildWelcome(bool isDark, Color primary) {
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF161D2D) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF243048) : const Color(0xFFE2E8F0);

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        children: [
          const SizedBox(height: 16),
          // Dual-ring Avatar
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    primary.withValues(alpha: 0.25),
                    primary.withValues(alpha: 0.05),
                    Colors.transparent,
                  ],
                  stops: const [0.5, 0.85, 1.0],
                ),
              ),
              padding: const EdgeInsets.all(6),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: primary.withValues(alpha: 0.4),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: primary.withValues(alpha: 0.2),
                      blurRadius: 16,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(3),
                child: ClipOval(
                  child: Image.asset(
                    'assets/images/launcher_icon.png',
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            context.t('lesson_ui.tutor_welcome_title'),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 20,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
              letterSpacing: 0.2,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              context.t('lesson_ui.tutor_welcome_body'),
              style: TextStyle(
                fontSize: 14,
                color: subColor,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Divider(
                  color: isDark ? const Color(0xFF1F293D) : const Color(0xFFE2E8F0),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  context.t('lesson_ui.tutor_quick_suggestions'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: subColor,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  color: isDark ? const Color(0xFF1F293D) : const Color(0xFFE2E8F0),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: _suggestions(context).map((s) {
              return _buildSuggestionChip(s, primary, isDark, cardBg, cardBorder);
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestionChip(
    String text,
    Color primary,
    bool isDark,
    Color cardBg,
    Color cardBorder,
  ) {
    IconData iconData = Icons.auto_awesome_rounded;
    final lower = text.toLowerCase();
    if (lower.contains('résume') || lower.contains('synthese')) {
      iconData = Icons.menu_book_rounded;
    } else if (lower.contains('exemple') || lower.contains('cas')) {
      iconData = Icons.lightbulb_outline_rounded;
    } else if (lower.contains('quiz') || lower.contains('question')) {
      iconData = Icons.quiz_outlined;
    } else if (lower.contains('expliqu')) {
      iconData = Icons.psychology_outlined;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _send(text),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: cardBorder,
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                iconData,
                size: 14,
                color: primary,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Bloc de message moderne et professionnel
  Widget _buildQueuedAiBubble(
    OfflineQueuedMessage item,
    bool isDark,
    Color primary,
  ) {
    final flushing = OfflineMessageQueueService.instance.isFlushingItem(item.id);
    final statusLabel = flushing
        ? context.t('ai_chat.sending_now_label')
        : context.t('ai_chat.pending_offline_label');

    return GestureDetector(
      onLongPress: () async {
        final confirm = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(ctx.tRead('ai_chat.cancel_queued_message')),
            content: Text(
              item.body,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(ctx.tRead('common.cancel')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(ctx.tRead('common.delete')),
              ),
            ],
          ),
        );
        if (confirm == true) {
          await OfflineMessageQueueService.instance
              .removeQueuedMessage(item.id);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            const SizedBox(width: 48),
            Flexible(
              child: Opacity(
                opacity: 0.88,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: isDark ? 0.42 : 0.85),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.body,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          height: 1.45,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            flushing
                                ? Icons.sync_rounded
                                : Icons.schedule_rounded,
                            size: 12.5,
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: Colors.white.withValues(alpha: 0.82),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLLMMessageRow(TutorMessage msg, bool isDark, Color primary) {
    final c = context.colors;
    final isUser = msg.role == 'user';
    final msgIndex = _messages.indexOf(msg);

    if (isUser) {
      return GestureDetector(
        onLongPress: () =>
            _showUserMessageOptions(context, msg, msgIndex, isDark, primary),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const SizedBox(width: 48),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: isDark
                          ? [
                              Color.lerp(c.cardSurface, primary, 0.45)!,
                              Color.lerp(c.cardSurface, primary, 0.34)!,
                            ]
                          : [
                              primary,
                              Color.lerp(primary, Colors.black, 0.12) ?? primary,
                            ],
                    ),
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(18),
                      topRight: Radius.circular(18),
                      bottomLeft: Radius.circular(18),
                      bottomRight: Radius.circular(4),
                    ),
                    border: Border.all(
                      color: isDark
                          ? primary.withValues(alpha: 0.32)
                          : Colors.white.withValues(alpha: 0.15),
                      width: 1,
                    ),
                    boxShadow: isDark
                        ? null
                        : [
                            BoxShadow(
                              color: primary.withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        msg.content,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14.5,
                          height: 1.45,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            _formatTime(msg.timestamp),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.65),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.done_all_rounded,
                            size: 13,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Message de Ngenou : présentation éditoriale moderne
    final canRegenerate =
        !_isLoading &&
        msgIndex == _messages.length - 1 &&
        msgIndex > 0 &&
        _messages[msgIndex - 1].role == 'user';

    return AiResponseView(
      msgId: msg.timestamp.millisecondsSinceEpoch.toString(),
      content: msg.content,
      badgeLabel: context.t('lesson_ui.tutor_badge'),
      timeLabel: _formatTime(msg.timestamp),
      scheduleProposals: msg.scheduleProposals,
      onRegenerate: canRegenerate
          ? () {
              final prevText = _messages[msgIndex - 1].content.trim();
              if (prevText.isEmpty) return;
              setState(() {
                _messages.removeRange(msgIndex - 1, _messages.length);
              });
              _send(prevText);
            }
          : null,
    );
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(context.tRead('lesson_ui.tutor_message_copied')),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showUserMessageOptions(
    BuildContext ctx,
    TutorMessage msg,
    int index,
    bool isDark,
    Color primary,
  ) {
    showModalBottomSheet(
      context: ctx,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[400],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              leading: Icon(Icons.edit_rounded, color: primary),
              title: Text(context.tRead('lesson_ui.tutor_edit_resend')),
              onTap: () {
                Navigator.pop(ctx);
                _editAndResend(msg, index);
              },
            ),
            ListTile(
              leading: Icon(Icons.copy_rounded, color: primary),
              title: Text(context.tRead('common.copy')),
              onTap: () {
                Navigator.pop(ctx);
                _copyToClipboard(msg.content);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _editAndResend(TutorMessage msg, int index) {
    final controller = TextEditingController(text: msg.content);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tRead('lesson_ui.tutor_edit_message_title')),
        content: TextField(
          controller: controller,
          maxLines: null,
          autofocus: true,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(context.tRead('common.cancel')),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              final newText = controller.text.trim();
              if (newText.isEmpty) return;
              // Supprimer ce message et tout ce qui suit
              setState(() {
                _messages.removeRange(index, _messages.length);
              });
              _send(newText);
            },
            child: Text(context.tRead('common.send')),
          ),
        ],
      ),
    );
  }

  /// Ligne d'attente d'écriture du tuteur assortie à [AiResponseView]
  Widget _buildTypingIndicator(bool isDark, Color primary) {
    return AiThinkingView(
      label: _toolStatusLabel ?? context.t('lesson_ui.tutor_thinking'),
      trailing: const SinusoidalDotIndicator(),
    );
  }
}

/// Indicateur de trois points qui s'anime en onde sinusoïdale sur place en changeant de couleur
class SinusoidalDotIndicator extends StatefulWidget {
  const SinusoidalDotIndicator({super.key});

  @override
  State<SinusoidalDotIndicator> createState() => _SinusoidalDotIndicatorState();
}

class _SinusoidalDotIndicatorState extends State<SinusoidalDotIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).primaryColor;
    final secondaryColor = Colors.purpleAccent.shade200;

    return SizedBox(
      height: 20,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(3, (index) {
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              // Déphasage pour l'onde sinusoïdale (2 * pi / 3 radians de décalage entre chaque point)
              final double phase = index * (2.0 * math.pi / 3.0);
              final double t = _controller.value * 2.0 * math.pi;
              final double offset =
                  math.sin(t - phase) *
                  5.0; // hauteur de déplacement vertical de 5 pixels

              // Interpolation de couleur sinusoïdale
              final double colorFactor = (math.sin(t - phase) + 1.0) / 2.0;
              final color = Color.lerp(primary, secondaryColor, colorFactor);

              return Transform.translate(
                offset: Offset(0, offset),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: color!.withValues(alpha: 0.3),
                          blurRadius: 3,
                          spreadRadius: 0.5,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        }),
      ),
    );
  }
}

/// Bottom-sheet de sélection du modèle Ngenou pour le chat de leçon.
class _LessonModelPickerSheet extends StatelessWidget {
  final DeepSeekModel currentModel;
  final bool isDark;
  final ValueChanged<DeepSeekModel> onSelected;

  const _LessonModelPickerSheet({
    required this.currentModel,
    required this.isDark,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[700] : Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.t('lesson_ui.ai_model_title'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : Colors.black87,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            context.t('lesson_ui.ai_model_sheet_sub'),
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 16),
          _tile(
            context,
            model: DeepSeekModel.flash,
            icon: Icons.bolt_rounded,
            iconColor: const Color(0xFF3498DB),
            bgColor: const Color(0xFF3498DB).withValues(alpha: 0.1),
          ),
          const SizedBox(height: 10),
          _tile(
            context,
            model: DeepSeekModel.pro,
            icon: Icons.auto_awesome,
            iconColor: const Color(0xFF6C3FE8),
            bgColor: const Color(0xFF6C3FE8).withValues(alpha: 0.1),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required DeepSeekModel model,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
  }) {
    final selected = currentModel == model;
    return GestureDetector(
      onTap: () {
        onSelected(model);
        Navigator.pop(context);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected
              ? bgColor
              : (isDark ? const Color(0xFF2A2A2A) : const Color(0xFFF5F5F5)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected
                ? iconColor.withValues(alpha: 0.6)
                : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ngenou ${model.label}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    model == DeepSeekModel.flash
                        ? context.t('lesson_ui.model_flash_desc')
                        : context.t('lesson_ui.model_pro_desc'),
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_circle_rounded, color: iconColor, size: 22),
          ],
        ),
      ),
    );
  }
}
