import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/daily_challenge.dart';
import '../../core/widgets/algo_code_editor.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_chip.dart';
import '../../algo_interpreter/syntax_highlighter.dart';
import '../../algo_interpreter/interpreter.dart';
import '../../algo_interpreter/debugger.dart';

class DailyDefiAlgoSolvePage extends StatefulWidget {
  final DailyChallenge challenge;
  final int challengeIndex;
  final VoidCallback onSolved;
  final VoidCallback onFailed;

  const DailyDefiAlgoSolvePage({
    super.key,
    required this.challenge,
    required this.challengeIndex,
    required this.onSolved,
    required this.onFailed,
  });

  @override
  State<DailyDefiAlgoSolvePage> createState() => _DailyDefiAlgoSolvePageState();
}

class _DailyDefiAlgoSolvePageState extends State<DailyDefiAlgoSolvePage> {
  final AlgoSyntaxController _controller = AlgoSyntaxController();
  final TextEditingController _outputController = TextEditingController();
  List<AlgoError> _errors = [];
  bool _isRunning = false;
  bool _isSolved = false;
  bool _hasSubmitted = false; // Une seule soumission autorisée

  @override
  void initState() {
    super.initState();
    _controller.text = widget.challenge.codeInitial ?? '';
    _isSolved = widget.challenge.isSolved;
    _hasSubmitted = widget.challenge.isSolved || widget.challenge.isFailed; // Déjà soumis si résolu ou échoué
  }

  @override
  void dispose() {
    _controller.dispose();
    _outputController.dispose();
    super.dispose();
  }

  bool _compareOutputs(String actual, String expected) {
    String normExpected = expected
        .replaceAll('\\n', '\n')
        .replaceAll('\r\n', '\n')
        .trim();
    String normActual = actual.replaceAll('\r\n', '\n').trim();
    List<String> expLines = normExpected
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    List<String> actLines = normActual
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (expLines.length != actLines.length) return false;
    for (int i = 0; i < expLines.length; i++) {
      if (expLines[i].replaceAll(' ', '').toLowerCase() !=
          actLines[i].replaceAll(' ', '').toLowerCase()) {
        return false;
      }
    }
    return true;
  }

  void _showSolution(String solution) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(context.tRead('defis.correct_solution')),
        content: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1A1A1A) : const Color(0xFFEEEEEE),
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              solution,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(context.tRead('common.close')),
          ),
        ],
      ),
    );
  }

  Future<void> _tester() async {
    setState(() {
      _isRunning = true;
      _outputController.text = '';
      _errors = [];
    });

    await Interpreter.runCode(
      _controller.text,
      (out) => setState(() => _outputController.text += '$out\n'),
      (promptMsg) async {
        String prompt = promptMsg ?? context.tRead('defis.input_expected');
        String type = 'texte';
        if (promptMsg != null && promptMsg.contains('|')) {
          final parts = promptMsg.split('|');
          prompt = parts[0];
          type = parts[1].toLowerCase();
        }

        String result = '';
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            final tCtrl = TextEditingController();
            String? errorText;
            return StatefulBuilder(
              builder: (context, setDialogState) {
                bool validerSaisie() {
                  final val = tCtrl.text.trim();
                  if (val.isEmpty) {
                    setDialogState(() => errorText = context.tRead('defis.input_empty'));
                    return false;
                  }
                  if (type == 'entier') {
                    if (int.tryParse(val) == null) {
                      setDialogState(() => errorText = context.tRead('defis.input_invalid_int'));
                      return false;
                    }
                  } else if (type == 'réel' || type == 'reel') {
                    if (double.tryParse(val) == null) {
                      setDialogState(() => errorText = context.tRead('defis.input_invalid_real'));
                      return false;
                    }
                  } else if (type == 'booléen' || type == 'booleen') {
                    final lower = val.toLowerCase();
                    if (lower != 'vrai' && lower != 'faux' && lower != 'true' && lower != 'false') {
                      setDialogState(() => errorText = context.tRead('defis.input_invalid_bool'));
                      return false;
                    }
                  }
                  result = val;
                  return true;
                }

                return AlertDialog(
                  title: Text(prompt),
                  content: TextField(
                    controller: tCtrl,
                    autofocus: true,
                    keyboardType: (type == 'entier' || type == 'réel' || type == 'reel')
                        ? const TextInputType.numberWithOptions(decimal: true, signed: true)
                        : TextInputType.text,
                    decoration: InputDecoration(
                      errorText: errorText,
                      hintText: context.tRead('defis.input_hint'),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) {
                      if (validerSaisie()) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        if (validerSaisie()) {
                          Navigator.pop(context);
                        }
                      },
                      child: Text(context.tRead('defis.validate')),
                    ),
                  ],
                );
              },
            );
          },
        );
        return result.isEmpty ? '0' : result;
      },
      (errs) => setState(() => _errors = errs),
    );

    setState(() => _isRunning = false);
  }

  Future<void> _soumettre() async {
    if (_hasSubmitted) return; // Une seule tentative autorisée
    setState(() {
      _isRunning = true;
      _hasSubmitted = true;
      _outputController.text = '${context.tRead('defis.evaluating')}\n';
      _errors = [];
    });

    final tests = widget.challenge.algoTests ?? [];
    if (tests.isEmpty) {
      // Pas de tests automatiques : on exécute le code pour vérifier qu'il tourne.
      final code = _controller.text.trim();

      // Détecter si l'utilisateur n'a rien ajouté (squelette vide)
      final codeNormalized = code
          .replaceAll('\r\n', '\n')
          .replaceAll(RegExp(r'\n\s*\n'), '\n')
          .trim();
      final initialNormalized = (widget.challenge.codeInitial ?? '')
          .replaceAll('\r\n', '\n')
          .replaceAll(RegExp(r'\n\s*\n'), '\n')
          .trim();

      if (code.isEmpty || codeNormalized == initialNormalized) {
        setState(() {
          _isRunning = false;
          _hasSubmitted = false; // Permettre une nouvelle tentative
          _outputController.text = context.tRead('defis.no_solution_written');
        });
        return;
      }

      String executionOutput = '';
      List<AlgoError> executionErrors = [];
      await Interpreter.runCode(code, (out) => executionOutput += '$out\n', (
        promptMsg,
      ) async {
        // Vraie saisie interactive — même comportement que le bouton "Tester"
        String prompt = promptMsg ?? context.tRead('defis.input_expected');
        String type = 'texte';
        if (promptMsg != null && promptMsg.contains('|')) {
          final parts = promptMsg.split('|');
          prompt = parts[0];
          type = parts[1].toLowerCase();
        }

        String result = '';
        await showDialog(
          context: context,
          barrierDismissible: false,
          builder: (context) {
            final tCtrl = TextEditingController();
            String? errorText;
            return StatefulBuilder(
              builder: (context, setDialogState) {
                bool validerSaisie() {
                  final val = tCtrl.text.trim();
                  if (val.isEmpty) {
                    setDialogState(() => errorText = context.tRead('defis.input_empty'));
                    return false;
                  }
                  if (type == 'entier') {
                    if (int.tryParse(val) == null) {
                      setDialogState(() => errorText = context.tRead('defis.input_invalid_int'));
                      return false;
                    }
                  } else if (type == 'réel' || type == 'reel') {
                    if (double.tryParse(val) == null) {
                      setDialogState(() => errorText = context.tRead('defis.input_invalid_real'));
                      return false;
                    }
                  } else if (type == 'booléen' || type == 'booleen') {
                    final lower = val.toLowerCase();
                    if (lower != 'vrai' && lower != 'faux' && lower != 'true' && lower != 'false') {
                      setDialogState(() => errorText = context.tRead('defis.input_invalid_bool'));
                      return false;
                    }
                  }
                  result = val;
                  return true;
                }

                return AlertDialog(
                  title: Text(prompt),
                  content: TextField(
                    controller: tCtrl,
                    autofocus: true,
                    keyboardType: (type == 'entier' || type == 'réel' || type == 'reel')
                        ? const TextInputType.numberWithOptions(decimal: true, signed: true)
                        : TextInputType.text,
                    decoration: InputDecoration(
                      errorText: errorText,
                      hintText: context.tRead('defis.input_hint'),
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) {
                      if (validerSaisie()) {
                        Navigator.pop(context);
                      }
                    },
                  ),
                  actions: [
                    TextButton(
                      onPressed: () {
                        if (validerSaisie()) {
                          Navigator.pop(context);
                        }
                      },
                      child: Text(context.tRead('defis.validate')),
                    ),
                  ],
                );
              },
            );
          },
        );
        return result.isEmpty ? '0' : result;
      }, (errs) => executionErrors = errs);

      if (executionErrors.isNotEmpty) {
        setState(() {
          _isRunning = false;
          _isSolved = false;
          _errors = executionErrors;
          _outputController.text =
              '${context.tRead('defis.code_errors_prefix')}\n'
              '${executionErrors.map((e) => e.toString()).join('\n')}';
        });
        widget.onFailed();
        return;
      }

      setState(() {
        _isRunning = false;
        _isSolved = true;
        _outputController.text =
            '${context.tRead('defis.code_success')}\n\n$executionOutput';
      });
      widget.onSolved();
      if (mounted) {
        showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(context.tRead('defis.challenge_validated_title')),
            content: Text(context.tRead('defis.challenge_validated_simple')),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  Navigator.pop(context);
                },
                child: Text(context.tRead('defis.continue_btn')),
              ),
            ],
          ),
        );
      }
      return;
    }

    int passed = 0;
    for (int i = 0; i < tests.length; i++) {
      final test = tests[i];
      String executionOutput = '';
      int inputIndex = 0;
      List<AlgoError> executionErrors = [];

      await Interpreter.runCode(
        _controller.text,
        (out) => executionOutput += '$out\n',
        (prompt) async {
          if (inputIndex < test.inputs.length) return test.inputs[inputIndex++];
          return '0';
        },
        (errs) => executionErrors = errs,
      );

      if (executionErrors.isNotEmpty) {
        setState(() {
          _outputController.text += '${context.tRead('defis.test_error', {'index': '${i + 1}'})}\n';
          _errors.addAll(executionErrors);
        });
        continue;
      }

      if (_compareOutputs(executionOutput, test.expectedOutput)) {
        setState(() => _outputController.text += '${context.tRead('defis.test_passed', {'index': '${i + 1}'})}\n');
        passed++;
      } else {
        final cleanExpected = test.expectedOutput
            .replaceAll('\\n', '\n')
            .trim();
        setState(
          () => _outputController.text +=
              '${context.tRead('defis.test_failed', {'index': '${i + 1}', 'expected': cleanExpected, 'actual': executionOutput.trim()})}\n',
        );
      }
    }

    final allPassed = passed == tests.length;
    setState(() {
      _isRunning = false;
      _isSolved = allPassed;
      _outputController.text +=
          '\n${context.tRead('defis.final_result', {'passed': '$passed', 'total': '${tests.length}'})}\n';
      if (!allPassed) {
        // Afficher ce qui était attendu pour chaque test raté
        final failedTests = tests.asMap().entries.where((e) {
          final i = e.key;
          return !_outputController.text.contains('✅ Test ${i + 1}');
        }).toList();

        if (failedTests.isNotEmpty) {
          _outputController.text +=
              '\n${context.tRead('defis.expected_section')}\n';
          for (final entry in failedTests) {
            final i = entry.key;
            final t = entry.value;
            final cleanExpected = t.expectedOutput
                .replaceAll('\\n', '\n')
                .trim();
            final inputs = t.inputs.isNotEmpty
                ? '${context.tRead('defis.inputs_label', {'inputs': t.inputs.join(', ')})}\n   '
                : '';
            _outputController.text +=
                '${context.tRead('defis.test_expected_line', {'index': '${i + 1}', 'inputs': inputs, 'expected': cleanExpected})}\n';
          }
        }
        _outputController.text += '\n${context.tRead('defis.reread_hint')}';
      }
    });

    // Après un échec, proposer de voir la solution
    if (!allPassed && mounted) {
      final solution = widget.challenge.codeSolution;
      if (solution != null && solution.isNotEmpty) {
        showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(context.tRead('defis.failed_dialog_title')),
            content: Text(context.tRead('defis.failed_dialog_body')),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(context.tRead('defis.keep_trying')),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.pop(c);
                  _showSolution(solution);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange,
                  foregroundColor: Colors.white,
                ),
                child: Text(context.tRead('defis.show_solution')),
              ),
            ],
          ),
        );
      }
    }

    if (allPassed) {
      widget.onSolved();
      if (mounted) {
        showDialog(
          context: context,
          builder: (c) => AlertDialog(
            title: Text(context.tRead('defis.challenge_validated_title')),
            content: Text(context.tRead('defis.challenge_validated_congrats')),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(c);
                  Navigator.pop(context);
                },
                child: Text(context.tRead('defis.continue_btn')),
              ),
            ],
          ),
        );
      }
    } else {
      widget.onFailed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    // ── Layout en 4 zones fixes — aucun espace vide ──────────────────────────
    //  Zone 1 : En-tête compact scrollable  (maxHeight = 22 % écran)
    //  Zone 2 : Éditeur de code             (Expanded flex 3)
    //  Zone 3 : Boutons Tester / Soumettre  (hauteur fixe)
    //  Zone 4 : Terminal                    (Expanded flex 2 → grandit quand
    //                                        le clavier est replié)

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(
          context.t('defis.challenge_algo_title', {'index': '${widget.challengeIndex + 1}'}),
          style: context.text.titleLarge,
        ),
      ),
      body: SafeArea(
        child: context.isDesktop
            ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1240),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Colonne gauche : Énoncé + Terminal
                        Expanded(
                          flex: 4,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: c.cardSurface,
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: c.border),
                                ),
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: AppSpacing.sm,
                                        runSpacing: 6,
                                        children: [
                                          AppBadge(
                                            label: widget.challenge.matiereNom,
                                            tone: AppSemanticTone.warning,
                                          ),
                                          if (_isSolved)
                                            AppBadge(
                                              label: context.t(
                                                'defis.solved_badge',
                                              ),
                                              icon: Icons.check_circle_rounded,
                                              tone: AppSemanticTone.success,
                                            ),
                                          if (_hasSubmitted && !_isSolved)
                                            AppBadge(
                                              label: context.t(
                                                'defis.status_incorrect',
                                              ),
                                              icon: Icons.cancel_rounded,
                                              tone: AppSemanticTone.error,
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        widget.challenge.question,
                                        style: context.text.titleMedium
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              color: c.textPrimary,
                                            ),
                                      ),
                                      const SizedBox(height: 10),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: c.warning.withValues(
                                            alpha: 0.08,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.chip,
                                          ),
                                          border: Border.all(
                                            color: c.warning.withValues(
                                              alpha: 0.35,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          widget.challenge.explication,
                                          style: context.text.bodySmall
                                              ?.copyWith(
                                                fontSize: 13,
                                                height: 1.45,
                                                color: c.textSecondary,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Expanded(
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: c.cardSurface,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(color: c.border),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.terminal_rounded,
                                            size: 14,
                                            color: c.success,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Terminal',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: c.success,
                                              fontFamily: 'monospace',
                                            ),
                                          ),
                                          const Spacer(),
                                          if (_isRunning)
                                            const SizedBox(
                                              width: 12,
                                              height: 12,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 1.5,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Expanded(
                                        child: SingleChildScrollView(
                                          child: ValueListenableBuilder<
                                            TextEditingValue
                                          >(
                                            valueListenable: _outputController,
                                            builder: (context, value, _) {
                                              final text =
                                                  value.text.isEmpty &&
                                                      _errors.isEmpty
                                                  ? '…'
                                                  : '${value.text}${_errors.isNotEmpty ? '\n${context.tRead('defis.errors_header')}\n${_errors.map((e) => e.toString()).join('\n')}' : ''}';
                                              return SelectableText(
                                                text,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontFamily: 'monospace',
                                                  color: _errors.isNotEmpty
                                                      ? c.error
                                                      : c.textPrimary,
                                                ),
                                              );
                                            },
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 18),
                        // Colonne droite : Éditeur + Boutons
                        Expanded(
                          flex: 6,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(18),
                                  child: AlgoCodeEditor(
                                    controller: _controller,
                                    hintText: context.t('defis.code_hint'),
                                    onRun: _isRunning ? null : _tester,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: AppButton(
                                      label: context.t('defis.test_btn'),
                                      icon: Icons.play_arrow_rounded,
                                      variant: AppButtonVariant.outlined,
                                      loading: _isRunning,
                                      fullWidth: true,
                                      onPressed: _isRunning ? null : _tester,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: AppButton(
                                      label: _hasSubmitted
                                          ? context.t('defis.submitted_btn')
                                          : context.t('defis.submit_btn'),
                                      icon: _hasSubmitted
                                          ? Icons.lock_rounded
                                          : Icons.check_circle_rounded,
                                      loading: _isRunning,
                                      fullWidth: true,
                                      onPressed: (_isRunning || _hasSubmitted)
                                          ? null
                                          : _soumettre,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppBreakpoints.feedMaxWidth,
            ),
            child: Column(
              children: [
                // ── Zone 1 : En-tête ─────────────────────────────────────────
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.22,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      10,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Tags matière + résolu
                        Wrap(
                          spacing: AppSpacing.sm,
                          runSpacing: 6,
                          children: [
                            AppBadge(
                              label: widget.challenge.matiereNom,
                              tone: AppSemanticTone.warning,
                            ),
                            if (_isSolved)
                              AppBadge(
                                label: context.t('defis.solved_badge'),
                                icon: Icons.check_circle_rounded,
                                tone: AppSemanticTone.success,
                              ),
                            if (_hasSubmitted && !_isSolved)
                              AppBadge(
                                label: context.t('defis.status_incorrect'),
                                icon: Icons.cancel_rounded,
                                tone: AppSemanticTone.error,
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        // Titre de la question
                        Text(
                          widget.challenge.question,
                          style: context.text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        // Énoncé
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.warning.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(AppRadius.chip),
                            border: Border.all(
                              color: c.warning.withValues(alpha: 0.35),
                            ),
                          ),
                          child: Text(
                            widget.challenge.explication,
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 12.5,
                              height: 1.45,
                              color: c.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Zone 2 : Éditeur de code ──────────────────────────────────
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      4,
                      AppSpacing.md,
                      0,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      child: AlgoCodeEditor(
                        controller: _controller,
                        hintText: context.t('defis.code_hint'),
                        onRun: _isRunning ? null : _tester,
                      ),
                    ),
                  ),
                ),

                // ── Zone 3 : Boutons Tester / Soumettre ──────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    10,
                    AppSpacing.md,
                    10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: context.t('defis.test_btn'),
                          icon: Icons.play_arrow_rounded,
                          variant: AppButtonVariant.outlined,
                          loading: _isRunning,
                          fullWidth: true,
                          onPressed: _isRunning ? null : _tester,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppButton(
                          label: _hasSubmitted ? context.t('defis.submitted_btn') : context.t('defis.submit_btn'),
                          icon: _hasSubmitted
                              ? Icons.lock_rounded
                              : Icons.check_circle_rounded,
                          loading: _isRunning,
                          fullWidth: true,
                          onPressed: (_isRunning || _hasSubmitted)
                              ? null
                              : _soumettre,
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Zone 4 : Terminal — remplit tout l'espace restant ─────────
                Expanded(
                  flex: 2,
                  child: Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      0,
                      AppSpacing.md,
                      12,
                    ),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.cardSurface,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(color: c.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Barre titre du terminal
                        Row(
                          children: [
                            Icon(
                              Icons.terminal_rounded,
                              size: 12,
                              color: c.success,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Terminal',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: c.success,
                                fontFamily: 'monospace',
                              ),
                            ),
                            const Spacer(),
                            if (_isRunning)
                              const SizedBox(
                                width: 10,
                                height: 10,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.5,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        // Sortie — occupe tout l'espace restant, scrollable
                        Expanded(
                          child: SingleChildScrollView(
                            child: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _outputController,
                              builder: (context, value, _) {
                                final text = value.text.isEmpty && _errors.isEmpty
                                    ? '…'
                                    : '${value.text}${_errors.isNotEmpty ? '\n${context.tRead('defis.errors_header')}\n${_errors.map((e) => e.toString()).join('\n')}' : ''}';
                                return Text(
                                  text,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'monospace',
                                    color: _errors.isNotEmpty
                                        ? c.error
                                        : c.textPrimary,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
