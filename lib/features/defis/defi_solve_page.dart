import 'package:material_ui/material_ui.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/models/defi.dart';
import '../../algo_interpreter/syntax_highlighter.dart';
import '../../algo_interpreter/interpreter.dart';
import '../../algo_interpreter/debugger.dart';
import '../../core/widgets/algo_code_editor.dart';

class DefiSolvePage extends StatefulWidget {
  final Defi defi;
  const DefiSolvePage({super.key, required this.defi});

  @override
  _DefiSolvePageState createState() => _DefiSolvePageState();
}

class _DefiSolvePageState extends State<DefiSolvePage> {
  final AlgoSyntaxController _controller = AlgoSyntaxController();
  final TextEditingController _outputController = TextEditingController();
  final GlobalKey _editorKey = GlobalKey();
  List<AlgoError> _errors = [];
  bool _isRunning = false;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.defi.codeInitial;
  }

  void _testerMAnuellement() async {
    setState(() {
      _isRunning = true;
      _outputController.text = "";
      _errors = [];
    });

    await Interpreter.runCode(
      _controller.text,
      (out) {
        _outputController.text += "$out\n";
      },
      (promptMsg) async {
        String prompt = promptMsg ?? context.tRead('defis.input_expected');
        String type = "texte";
        if (promptMsg != null && promptMsg.contains('|')) {
          final parts = promptMsg.split('|');
          prompt = parts[0];
          type = parts[1].toLowerCase();
        }

        String result = "";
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
        return result.isEmpty ? "0" : result;
      },
      (errs) {
        setState(() => _errors = errs);
      },
    );

    setState(() => _isRunning = false);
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
      String cleanExp = expLines[i].replaceAll(' ', '').toLowerCase();
      String cleanAct = actLines[i].replaceAll(' ', '').toLowerCase();
      if (cleanExp != cleanAct) return false;
    }
    return true;
  }

  void _soumettreAutomatiquement() async {
    setState(() {
      _isRunning = true;
      _outputController.text = "${context.tRead('defis.evaluating')}\n";
      _errors = [];
    });

    int passed = 0;

    for (int i = 0; i < widget.defi.tests.length; i++) {
      final test = widget.defi.tests[i];
      String executionOutput = "";
      int inputIndex = 0;
      List<AlgoError> executionErrors = [];

      await Interpreter.runCode(
        _controller.text,
        (out) => executionOutput += "$out\n",
        (prompt) async {
          if (inputIndex < test.inputs.length) {
            return test.inputs[inputIndex++];
          }
          return "0";
        },
        (errs) => executionErrors = errs,
      );

      if (executionErrors.isNotEmpty) {
        _outputController.text +=
            "${context.tRead('defis.test_syntax_err', {'index': '${i + 1}'})}\n";
        setState(() => _errors.addAll(executionErrors));
        continue;
      }

      if (_compareOutputs(executionOutput, test.expectedOutput)) {
        _outputController.text += "${context.tRead('defis.test_passed', {'index': '${i + 1}'})}\n";
        passed++;
      } else {
        String cleanExpected = test.expectedOutput
            .replaceAll('\\n', '\n')
            .trim();
        String cleanActual = executionOutput.trim();
        _outputController.text +=
            "${context.tRead('defis.test_failed', {'index': '${i + 1}', 'expected': cleanExpected, 'actual': cleanActual})}\n";
      }
    }

    int score = (passed / widget.defi.tests.length * 10).toInt();
    setState(() {
      _isRunning = false;
      _outputController.text +=
          "\n${context.tRead('defis.final_score_result', {'score': '$score'})}\n";
    });

    if (passed == widget.defi.tests.length) {
      showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(context.tRead('defis.defi_done_title')),
          content: Text(context.tRead('defis.defi_done_body')),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                Navigator.pop(context, true); // true = défi résolu avec succès
              },
              child: Text(context.tRead('defis.continue_btn')),
            ),
          ],
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(title: Text(context.t('defis.defi_title_prefix', {'title': widget.defi.titre}))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md - 4,
              vertical: AppSpacing.sm,
            ),
            child: Column(
              children: [
                if (!isKeyboardOpen) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.primaryContainer,
                      borderRadius: BorderRadius.circular(AppRadius.chip),
                      border: Border.all(
                        color: c.primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Text(
                      widget.defi.description,
                      style: context.text.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Expanded(
                  flex: isKeyboardOpen ? 1 : 4,
                  child: AlgoCodeEditor(
                    key: _editorKey,
                    controller: _controller,
                    hintText: context.t('defis.code_hint'),
                    onRun: _isRunning ? null : _testerMAnuellement,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      icon: _isRunning
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.bug_report, size: 16),
                      label: Text(context.t('defis.test_btn'), style: const TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 36),
                      ),
                      onPressed: _isRunning ? null : _testerMAnuellement,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    ElevatedButton.icon(
                      icon: _isRunning
                          ? SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                color: c.onPrimary,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.check_circle, size: 16),
                      label: Text(
                        context.t('defis.submit_btn'),
                        style: const TextStyle(fontSize: 12),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 36),
                      ),
                      onPressed: _isRunning ? null : _soumettreAutomatiquement,
                    ),
                  ],
                ),
                if (!isKeyboardOpen) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Expanded(
                    flex: 3,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: c.cardSurface,
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                        border: Border.all(color: c.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.t('defis.eval_result_label'),
                            style: TextStyle(
                              fontSize: 13,
                              color: c.success,
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Expanded(
                            child: ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _outputController,
                              builder: (context, value, child) {
                                final textToShow =
                                    value.text.isEmpty && _errors.isEmpty
                                    ? "..."
                                    : "${value.text}${_errors.isNotEmpty ? '\n${context.tRead('defis.errors_header')}\n${_errors.map((e) => e.toString()).join('\n')}' : ''}";

                                return TextField(
                                  controller: TextEditingController(
                                    text: textToShow,
                                  ),
                                  readOnly: true,
                                  maxLines: null,
                                  expands: true,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: _errors.isNotEmpty
                                        ? c.error
                                        : c.textPrimary,
                                    fontFamily: 'monospace',
                                  ),
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
