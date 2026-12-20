import 'package:material_ui/material_ui.dart';
import '../../../algo_interpreter/debugger.dart';
import '../../../algo_interpreter/interpreter.dart';
import '../../../algo_interpreter/syntax_highlighter.dart';
import '../../../core/design/design_system.dart';
import '../../../core/localization/app_l10n.dart';
import '../../../core/models/exercice.dart';
import '../../../core/widgets/algo_code_editor.dart';
import '../../../core/widgets/app_button.dart';

class EditeurWidget extends StatefulWidget {
  final Exercice exercice;
  final Function(bool) onValidate;

  const EditeurWidget({
    super.key,
    required this.exercice,
    required this.onValidate,
  });

  @override
  State<EditeurWidget> createState() => _EditeurWidgetState();
}

class _EditeurWidgetState extends State<EditeurWidget> {
  late AlgoSyntaxController _controller;
  String _output = '';
  List<AlgoError> _errors = [];
  bool _hasValidated = false;

  @override
  void initState() {
    super.initState();
    _controller = AlgoSyntaxController(text: widget.exercice.codeInitial ?? '');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _runCode() async {
    setState(() {
      _output = '';
      _errors = [];
    });

    await Interpreter.runCode(
      _controller.text,
      (out) {
        if (mounted) setState(() => _output += '$out\n');
      },
      (promptMsg) async {
        return '5'; // Mock inputs for exercises
      },
      (errs) {
        if (mounted) setState(() => _errors = errs);
      },
    );

    if (mounted) setState(() => _hasValidated = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.exercice.question,
          style: context.text.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: c.textPrimary,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 16),
        Expanded(
          flex: 3,
          child: AlgoCodeEditor(
            controller: _controller,
            hintText: context.t('exercise_ui.algo_hint'),
            onRun: _runCode,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              label: context.t('exercise_ui.clear'),
              icon: Icons.clear_rounded,
              variant: AppButtonVariant.text,
              onPressed: () => _controller.clear(),
            ),
            const SizedBox(width: 8),
            AppButton(
              label: context.t('exercise_ui.run'),
              icon: Icons.play_arrow_rounded,
              onPressed: _runCode,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Expanded(
          flex: 2,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF141820),
              borderRadius: BorderRadius.circular(AppRadius.chip),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.t('exercise_ui.terminal_output'),
                  style: context.text.labelMedium?.copyWith(
                    color: c.success,
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: SingleChildScrollView(
                    child: Text(
                      _output.isEmpty && _errors.isEmpty
                          ? '...'
                          : "$_output${_errors.isNotEmpty ? '\n${context.t('exercise_ui.errors_header')}\n${_errors.map((e) => e.toString()).join('\n')}' : ''}",
                      style: TextStyle(
                        color: _errors.isNotEmpty
                            ? c.error.withValues(alpha: 0.9)
                            : Colors.white,
                        fontFamily: 'monospace',
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (_hasValidated &&
            widget.exercice.explication != null &&
            widget.exercice.explication!.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: isDark ? 0.1 : 0.06),
              borderRadius: BorderRadius.circular(AppRadius.chip + 2),
              border: Border.all(
                color: c.primary.withValues(alpha: 0.22),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  color: c.primary,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.t('exercise_ui.explanation'),
                        style: context.text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: c.primary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        widget.exercice.explication!,
                        style: context.text.bodyMedium?.copyWith(
                          color: c.textPrimary,
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        AppButton(
          label: context.t('exercise_ui.continue_btn'),
          icon: Icons.arrow_forward_rounded,
          fullWidth: true,
          onPressed: !_hasValidated
              ? null
              : () {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (!mounted) return;
                    widget.onValidate(_errors.isEmpty);
                  });
                },
        ),
      ],
    );
  }
}
