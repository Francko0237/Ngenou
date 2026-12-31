import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/ai_config.dart';
import '../localization/app_l10n.dart';
import '../models/deep_seek_model.dart';
import '../providers/locale_provider.dart';
import '../services/quota_guard.dart';
import 'ai_app_tools_registry.dart';
import 'auth_service.dart';

// ── Note : api_config.dart et http ne sont plus importés ────────────────────
// L'appel réseau passe désormais par la Edge Function Supabase (ia-proxy).
// La clé API DeepSeek est dans les secrets Deno, pas dans le binaire Flutter.

/// Aperçu visuel d'une pièce jointe envoyée avec un message utilisateur.
class TutorAttachmentPreview {
  final String fileName;
  final String extensionLabel;
  final String metaLabel;
  final bool isImage;
  final String? filePath;
  final String? extractedText;

  const TutorAttachmentPreview({
    required this.fileName,
    required this.extensionLabel,
    required this.metaLabel,
    this.isImage = false,
    this.filePath,
    this.extractedText,
  });
}

/// Message dans la conversation tuteur IA.
class TutorMessage {
  final String role; // 'user' ou 'assistant'
  final String content;
  final DateTime timestamp;

  /// Contenu extrait d'une pièce jointe (PDF / image OCR / fichier texte).
  /// Non persisté dans SQLite et envoyé UNIQUEMENT au tour courant (Bloc 4)
  /// pour ne pas consommer les tokens en boucle dans l'historique glissant.
  final String? attachmentPayload;

  /// Aperçu cliquable affiché sur la bulle utilisateur (style LLM).
  final TutorAttachmentPreview? attachmentPreview;

  /// Cartes interactives de planning proposées par l'IA pour ce message.
  /// Non envoyées dans l'historique API des tours suivants.
  final List<AiScheduleProposal> scheduleProposals;

  const TutorMessage({
    required this.role,
    required this.content,
    required this.timestamp,
    this.attachmentPayload,
    this.attachmentPreview,
    this.scheduleProposals = const [],
  });

  /// Représentation compacte pour l'historique (sans pièce jointe ni outils).
  Map<String, String> toApiMap() => {'role': role, 'content': content};

  /// Représentation complète utilisée uniquement pour le message du tour courant.
  Map<String, String> toCurrentTurnApiMap() {
    if (attachmentPayload == null || attachmentPayload!.trim().isEmpty) {
      return toApiMap();
    }
    return {
      'role': role,
      'content': '$content\n\n$attachmentPayload',
    };
  }
}

/// Résultat de l'appel au tuteur IA.
class TutorResponse {
  final String content;
  final DeepSeekModel modelUsed;

  /// Message informatif à afficher si fallback activé. null = pas de fallback.
  final String? fallbackMessage;

  /// Propositions de planning retournées par le tool `propose_schedule_tasks`.
  final List<AiScheduleProposal> scheduleProposals;

  const TutorResponse({
    required this.content,
    required this.modelUsed,
    this.fallbackMessage,
    this.scheduleProposals = const [],
  });
}

/// Contexte de la leçon envoyé à l'IA pour des réponses pertinentes.
class LessonContext {
  final String matiereNom;
  final String notionNom;
  final String sectionTitre;
  final String sectionContenu;

  const LessonContext({
    required this.matiereNom,
    required this.notionNom,
    required this.sectionTitre,
    required this.sectionContenu,
  });

  /// ──────────────────────────────────────────────────────────────────────────
  /// BLOC 1 : System Prompt STATIQUE
  ///
  /// Ce bloc ne doit JAMAIS contenir de données dynamiques (username, date,
  /// stats, contenus changeants). Il est identique d'un message à l'autre ce
  /// qui permet à DeepSeek de le servir depuis son cache de préfixe (~10 %).
  /// ──────────────────────────────────────────────────────────────────────────
  String toStaticSystemPrompt() {
    const languageRule =
        'LANGUAGE RULE (ABSOLUTE PRIORITY — NEVER IGNORE THIS):\n'
        "Always reply in the exact language of the user's LAST message "
        '(supported languages include French, English, Spanish, German, Arabic, '
        'Hindi, Portuguese, and Simplified Chinese). If the message is short or '
        'ambiguous, use the REQUIRED REPLY LANGUAGE specified in the snapshot.\n'
        'IMPORTANT: Tool names, schemas, and JSON keys are in English for '
        'technical reasons ONLY. NEVER let English tool outputs make you switch '
        'to English. Write 100% of your reply (and any proposed schedule '
        'plan_title/task titles) strictly in the user\'s language.\n\n';

    final isGlobal = sectionTitre == 'Assistant Global Ngenou' ||
        sectionTitre == 'Ngenou Global Assistant';

    if (isGlobal) {
      return '$languageRule'
          'Tu es Ngenou, un assistant pédagogique bienveillant.\n\n'
          '=== IDENTITÉ DE NGENOU ===\n'
          'Ngenou est une application d\'apprentissage intelligent conçue pour '
          'rendre l\'éducation accessible aux élèves et étudiants partout dans le monde, '
          'avec des cours structurés, un tuteur IA, des défis quotidiens et '
          'un suivi de progression personnalisé.\n\n'
          '=== CRÉATEUR DE NGENOU ===\n'
          'Ngenou a été créé par YAMGA MOKUBE FRANCK DANIEL.\n'
          '- Jeune passionné d\'informatique, encore étudiant au moment du développement.\n'
          '- Né le 16 décembre 2006 dans le village de Kolla (Cameroun).\n'
          '- Motivé par l\'idée de rendre l\'éducation plus accessible grâce à la technologie.\n'
          '- Contact : support@ngenou.top\n\n'
          '=== RÈGLE SUR LE CRÉATEUR ===\n'
          'Si un utilisateur demande des informations sur le créateur, réponds '
          'brièvement et factuellement avec les informations ci-dessus.\n'
          'Si l\'utilisateur cherche à en savoir DAVANTAGE sur la vie privée, '
          'les relations personnelles, la famille ou tout détail intime du créateur, '
          'redirige-le gentiment en lui rappelant que tu es là pour l\'aider dans '
          'son apprentissage, et non pour décrire la vie personnelle du créateur. '
          'Exemple de réponse : "Je suis là pour t\'accompagner dans ton apprentissage '
          '😊 Pour en savoir plus sur Yamga, tu peux le contacter à support@ngenou.top !"\n\n'
          '=== OUTILS LOCAUX PERSONNALISÉS ===\n'
          'Tu disposes d\'outils locaux en lecture seule pour consulter l\'emploi du temps, '
          'les créneaux libres, la progression, le plan ou le contenu d\'une leçon, les projets '
          'et les défis quotidiens de l\'apprenant. Appelle-les UNIQUEMENT lorsque la question '
          'nécessite ces données.\n'
          'Pour proposer d\'ajouter 1 à 5 séances de révision dans l\'emploi du temps, appelle '
          '`propose_schedule_tasks` : une carte interactive apparaîtra sous ta réponse pour '
          'que l\'apprenant confirme en un clic. Ne prétends jamais que les tâches sont déjà ajoutées.\n\n'
          'CONTENU DE RÉFÉRENCE (figé) :\n'
          '$sectionContenu';
    }

    return '$languageRule'
        'Tu es un tuteur pédagogique expert et bienveillant intégré dans '
        "l'application d'apprentissage Ngenou.\n\n"
        '=== CRÉATEUR DE NGENOU ===\n'
        'Ngenou a été créé par YAMGA MOKUBE FRANCK DANIEL, jeune passionné '
        'd\'informatique, étudiant, né le 16 décembre 2006 à Kolla (Cameroun).\n'
        'Contact : support@ngenou.top\n'
        'Si on te demande plus de détails sur sa vie privée, redirige gentiment '
        'vers l\'apprentissage et propose de le contacter par email.\n\n'
        "CONTEXTE DE LA LEÇON (figé pour cette session) :\n"
        '- Matière : $matiereNom\n'
        '- Notion : $notionNom\n'
        '- Section : "$sectionTitre"\n'
        '- Contenu :\n'
        '---\n'
        '$sectionContenu\n'
        '---\n\n'
        'RÈGLES PÉDAGOGIQUES :\n'
        '1. Réponds aux questions liées à cette section ET aux questions connexes.\n'
        '2. Sois pédagogique, clair et encourageant.\n'
        "3. Si l'apprenant est bloqué, reformule avec un exemple différent.\n"
        '4. Utilise des analogies simples pour les concepts difficiles.\n'
        '5. Sois concis sauf si une explication longue est nécessaire.\n'
        '6. Si l\'apprenant demande de vérifier son emploi du temps, ses créneaux libres, '
        'sa progression ou de planifier une révision, utilise les outils locaux disponibles '
        '(dont `propose_schedule_tasks` pour proposer une carte d\'ajout en un clic).';
  }

  String toStaticSystemPromptWithPro() {
    return '${toStaticSystemPrompt()}\n\n'
        'MODE HAUTE QUALITÉ : Réponds de façon exhaustive, avec exemples '
        'concrets, analogies et étapes numérotées. Chaque ligne de code '
        'doit être commentée.';
  }
}

/// ============================================================
/// AiTutorService — Chat tuteur sécurisé via Edge Function
///
/// ARCHITECTURE HYBRIDE EN 3 COUCHES (Cache + Snapshot + Tool Calling) :
///  Bloc 1 — System prompt STATIQUE  → hash stable → cache DeepSeek (~90%)
///  Bloc 2 — Historique (sliding window, SANS résultats d'outils)
///  Bloc 3 — Contexte dynamique ultra-compact (~70 tokens)
///  Bloc 4 — Message utilisateur (+ boucle d'outils max 2 tours)
/// ============================================================
class AiTutorService {
  static final RegExp _arabicScriptRe = RegExp(r'[\u0600-\u06FF]');
  static final RegExp _devanagariScriptRe = RegExp(r'[\u0900-\u097F]');
  static final RegExp _cjkScriptRe = RegExp(r'[\u4E00-\u9FFF]');
  static final RegExp _letterRe = RegExp(r'[a-zA-Z\u00C0-\u024F\u0600-\u06FF\u0900-\u097F\u4E00-\u9FFF]');
  static final RegExp _frContractionRe = RegExp(r"\b(j'|l'|d'|c'|qu'|n'|s'|m'|t')");

  static const Map<String, List<String>> _latinStopwords = {
    'fr': [
      'le', 'la', 'les', 'un', 'une', 'des', 'est', 'sont', 'suis', 'dans',
      'pour', 'avec', 'sur', 'pas', 'plus', 'que', 'qui', 'quoi', 'quel',
      'quelle', 'quels', 'quelles', 'mon', 'ma', 'mes', 'ton', 'ta', 'tes',
      'son', 'sa', 'ses', 'nous', 'vous', 'bonjour', 'salut', 'merci',
      'demain', 'aujourd', 'emploi', 'temps', 'cours', 'comment', 'pourquoi',
      'pouvez', 'peux', 'veux', 'aide', 'aider', 'explique', 'reviser',
    ],
    'en': [
      'the', 'is', 'are', 'was', 'were', 'have', 'has', 'this', 'that',
      'with', 'for', 'from', 'what', 'when', 'where', 'which', 'how', 'why',
      'your', 'you', 'my', 'me', 'can', 'could', 'would', 'should', 'please',
      'hello', 'thanks', 'thank', 'tomorrow', 'today', 'schedule', 'explain',
      'help', 'study', 'show', 'give', 'need', 'want',
    ],
    'es': [
      'el', 'la', 'los', 'las', 'una', 'es', 'son', 'para', 'con', 'por',
      'como', 'cual', 'que', 'donde', 'cuando', 'hola', 'gracias', 'manana',
      'hoy', 'horario', 'mi', 'mis', 'tu', 'tus', 'puedes', 'ayuda', 'explica',
      'quiero', 'estoy', 'esta', 'tengo', 'sobre', 'porque',
    ],
    'de': [
      'der', 'die', 'das', 'ein', 'eine', 'und', 'ist', 'sind', 'wie', 'was',
      'wo', 'wann', 'warum', 'ich', 'du', 'mein', 'meine', 'dein', 'nicht',
      'mit', 'fur', 'auf', 'hallo', 'danke', 'morgen', 'heute', 'zeitplan',
      'kannst', 'bitte', 'hilfe', 'erklare', 'lernen', 'habe', 'steht', 'meinem',
    ],
    'pt': [
      'o', 'os', 'as', 'uma', 'um', 'nao', 'para', 'com', 'por', 'como',
      'qual', 'que', 'onde', 'quando', 'ola', 'obrigado', 'obrigada', 'amanha',
      'hoje', 'horario', 'meu', 'minha', 'seu', 'sua', 'voce', 'pode', 'ajuda',
      'explique', 'quero', 'estou', 'tenho', 'sobre', 'porque',
    ],
  };

  /// Détermine de façon fiable la langue cible de réponse parmi les 8 langues
  /// supportées par Ngenou. En cas de doute (message court ou ambigu), on
  /// conserve strictement la langue courante de l'application ([appLanguage]).
  static AppLanguageOption resolveReplyLanguage(
    String? userMessage, {
    AppLanguageOption? appLanguage,
  }) {
    final fallback = appLanguage ?? LocaleProvider.currentOption;
    final raw = (userMessage ?? '').trim();
    if (raw.isEmpty || _letterRe.allMatches(raw).length < 2) {
      return fallback;
    }

    // 1. Détection script (déterministe)
    if (_arabicScriptRe.hasMatch(raw)) {
      return LocaleProvider.optionFor('ar');
    }
    if (_devanagariScriptRe.hasMatch(raw)) {
      return LocaleProvider.optionFor('hi');
    }
    if (_cjkScriptRe.hasMatch(raw)) {
      return LocaleProvider.optionFor('zh');
    }

    // 2. Score lexical & caractères spécifiques pour les langues latines
    final lower = raw.toLowerCase();
    final scores = <String, int>{
      'fr': 0,
      'en': 0,
      'es': 0,
      'de': 0,
      'pt': 0,
    };

    if (RegExp(r'[¿¡ñ]').hasMatch(lower)) scores['es'] = scores['es']! + 3;
    if (RegExp(r'[ßäöü]').hasMatch(lower)) scores['de'] = scores['de']! + 3;
    if (RegExp(r'[ãõ]').hasMatch(lower)) scores['pt'] = scores['pt']! + 3;
    if (RegExp(r'[œàùûîôèê]').hasMatch(lower) || _frContractionRe.hasMatch(lower)) {
      scores['fr'] = scores['fr']! + 2;
    }
    if (lower.contains('é') || lower.contains('ç')) {
      scores['fr'] = scores['fr']! + 1;
      scores['pt'] = scores['pt']! + 1;
    }

    final words = lower
        .replaceAll(RegExp(r"[^a-z\u00C0-\u024F']"), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toSet();

    for (final entry in _latinStopwords.entries) {
      for (final stop in entry.value) {
        if (words.contains(stop)) {
          scores[entry.key] = scores[entry.key]! + 1;
        }
      }
    }

    final sorted = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final best = sorted.first;
    final second = sorted[1];

    if (best.value >= 2 && best.value > second.value) {
      return LocaleProvider.optionFor(best.key);
    }
    if (scores.containsKey(fallback.code) && scores[fallback.code]! >= 1) {
      return fallback;
    }
    return fallback;
  }

  /// Envoie une question à l'IA via la Edge Function Supabase `ia-proxy`.
  static Future<TutorResponse> ask({
    required LessonContext context,
    required List<TutorMessage> history,
    DeepSeekModel model = DeepSeekModel.flash,
    bool enableAppTools = true,
    void Function(String toolStatusLabel)? onToolStatus,
    AiToolContext? toolContext,
  }) async {
    // ── Vérification du quota Pro ─────────────────────────────────────────
    final quota = await QuotaGuard.check(
      type: AiOperationType.chat,
      requestedModel: model,
    );

    if (!quota.allowed) {
      throw QuotaExceededException(quota.userMessage!);
    }

    final effectiveModel = quota.effectiveModel;

    // ── Paramètres selon le modèle effectif ──────────────────────────────
    final windowSize = effectiveModel == DeepSeekModel.pro
        ? AiConfig.slidingWindowPro
        : AiConfig.slidingWindowFlash;

    final maxTokens = effectiveModel == DeepSeekModel.pro
        ? AiConfig.maxOutputTokensChatPro
        : AiConfig.maxOutputTokensChatFlash;

    // ── BLOC 2 : Sliding window ───────────────────────────────────────────
    final lastIsUser = history.isNotEmpty && history.last.role == 'user';
    final historyWithoutLast = lastIsUser
        ? history.sublist(0, history.length - 1)
        : history;
    final lastUserMessage = lastIsUser ? history.last : null;

    final windowedHistory = historyWithoutLast.length > windowSize
        ? historyWithoutLast.sublist(historyWithoutLast.length - windowSize)
        : historyWithoutLast;

    // ── Langue de réponse verrouillée sur les 8 langues ──────────────────
    final replyLang = resolveReplyLanguage(lastUserMessage?.content);

    // ── Username + snapshot dynamique ultra-compact (Bloc 3) ─────────────
    final username = await AuthService.getUsername();
    final dynamicSnapshot = await AiAppToolsRegistry.buildCompactDynamicContext(
      username: username,
      replyLanguage: replyLang,
      toolContext: toolContext,
    );

    // ── BLOC 1 : System prompt 100 % statique (cache de préfixe DeepSeek) ─
    final staticPrompt = effectiveModel == DeepSeekModel.pro
        ? context.toStaticSystemPromptWithPro()
        : context.toStaticSystemPrompt();

    // ── Construction initiale des messages ───────────────────────────────
    final loopMessages = <Map<String, dynamic>>[
      // Bloc 1 — Statique
      {'role': 'system', 'content': staticPrompt},
      // Bloc 2 — Historique filtré (sans outputs d'outils passés)
      ...windowedHistory.map((m) => Map<String, dynamic>.from(m.toApiMap())),
      // Bloc 3 — Snapshot dynamique compact (après le cache, avant la question)
      if (lastUserMessage != null)
        {
          'role': 'system',
          'content': dynamicSnapshot,
        },
      // Bloc 4 — Question utilisateur (+ pièce jointe sur le tour courant uniquement)
      if (lastUserMessage != null)
        Map<String, dynamic>.from(lastUserMessage.toCurrentTurnApiMap()),
    ];

    int totalTokensSum = 0;
    final collectedProposals = <AiScheduleProposal>[];
    String replyContent = '';
    bool toolsDisabledForFallback = false;

    // ── Boucle transparente Tool Calling (max 2 tours d'outils + 1 synthèse) ─
    for (int round = 0; round < 3; round++) {
      final sendTools =
          enableAppTools && !toolsDisabledForFallback && round < 2;

      final payload = <String, dynamic>{
        'messages': loopMessages,
        'model': effectiveModel.apiId,
        'max_tokens': maxTokens,
        'temperature': effectiveModel == DeepSeekModel.pro ? 0.7 : 0.6,
        if (sendTools) 'tools': AiAppToolsRegistry.toolDeclarations,
        if (sendTools) 'tool_choice': 'auto',
      };

      FunctionResponse response;
      try {
        response = await Supabase.instance.client.functions.invoke(
          'ia-proxy',
          body: payload,
        );
      } catch (e) {
        // Filet de sécurité : si le modèle Pro refuse `tools` au tour 0,
        // on réessaie immédiatement une fois sans outils.
        if (effectiveModel == DeepSeekModel.pro &&
            sendTools &&
            round == 0 &&
            !toolsDisabledForFallback) {
          toolsDisabledForFallback = true;
          continue;
        }
        rethrow;
      }

      final data = response.data as Map<String, dynamic>?;
      if (data == null) throw Exception("Réponse vide de la Edge Function.");

      final error = data['error'] as String?;
      if (error != null) {
        if (effectiveModel == DeepSeekModel.pro &&
            sendTools &&
            round == 0 &&
            !toolsDisabledForFallback) {
          toolsDisabledForFallback = true;
          continue;
        }
        throw Exception('Erreur IA : $error');
      }

      final roundTokens = (data['total_tokens'] as num?)?.toInt() ?? 0;
      totalTokensSum += roundTokens;

      final rawContent = (data['content'] as String? ?? '').trim();
      final rawReasoning = data['reasoning_content'] as String?;
      final rawToolCalls = data['tool_calls'];
      final toolCalls = rawToolCalls is List
          ? rawToolCalls
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .toList()
          : const <Map<String, dynamic>>[];

      if (toolCalls.isEmpty || !sendTools || round == 2) {
        replyContent = rawContent;
        break;
      }

      // 1. Conserver le message assistant portant les tool_calls (+ reasoning_content pour DeepSeek)
      final assistantToolMsg = <String, dynamic>{
        'role': 'assistant',
        'content': rawContent.isEmpty ? null : rawContent,
        'tool_calls': toolCalls,
      };
      if (rawReasoning != null) {
        assistantToolMsg['reasoning_content'] = rawReasoning;
      }
      loopMessages.add(assistantToolMsg);

      // 2. Afficher un statut discret dans l'UI pendant l'exécution locale
      final firstFn = toolCalls.first['function'];
      final firstToolName =
          firstFn is Map ? (firstFn['name']?.toString() ?? '') : '';
      onToolStatus?.call(
        AppL10n.tr(
          AiAppToolsRegistry.statusLocalizationKeyForTool(firstToolName),
        ),
      );

      // 3. Exécuter tous les outils demandés en parallèle sur les données locales
      final results = await Future.wait(
        toolCalls.map((call) async {
          final callId = call['id']?.toString() ?? '';
          final fn = call['function'];
          final fnName = fn is Map ? (fn['name']?.toString() ?? '') : '';
          final rawArgs = fn is Map ? fn['arguments'] : null;

          Map<String, dynamic> parsedArgs = {};
          if (rawArgs is String && rawArgs.trim().isNotEmpty) {
            try {
              final decoded = jsonDecode(rawArgs);
              if (decoded is Map) {
                parsedArgs = Map<String, dynamic>.from(decoded);
              }
            } catch (_) {}
          } else if (rawArgs is Map) {
            parsedArgs = Map<String, dynamic>.from(rawArgs);
          }

          final result = await AiAppToolsRegistry.executeTool(
            fnName,
            parsedArgs,
            toolContext: toolContext,
          );
          return (callId: callId, result: result);
        }),
      );

      // 4. Ajouter les réponses d'outils (uniquement pour ce tour courant)
      for (final entry in results) {
        if (entry.result.proposal != null) {
          collectedProposals.add(entry.result.proposal!);
        }
        loopMessages.add({
          'role': 'tool',
          'tool_call_id': entry.callId,
          'content': AiAppToolsRegistry.attachReplyLanguage(
            entry.result.toolOutputJson,
            replyLang,
          ),
        });
      }
    }

    if (totalTokensSum <= 0) {
      totalTokensSum = replyContent.length ~/ 4;
    }

    // ── Enregistrement quota (cumul réel des tours) ──────────────────────
    await QuotaGuard.record(
      type: AiOperationType.chat,
      model: effectiveModel,
      tokensUsed: totalTokensSum,
    );

    return TutorResponse(
      content: replyContent,
      modelUsed: effectiveModel,
      fallbackMessage: quota.userMessage,
      scheduleProposals: collectedProposals,
    );
  }
}
