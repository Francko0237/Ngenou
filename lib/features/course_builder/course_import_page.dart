import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:go_router/go_router.dart';
import '../../core/design/design_system.dart';
import '../../core/localization/app_l10n.dart';
import '../../core/services/course_import_validator.dart';
import '../../core/providers/custom_courses_provider.dart';
import '../../core/providers/progression_provider.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';

class CourseImportPage extends StatefulWidget {
  final String? expectedMatiereId;

  const CourseImportPage({super.key, this.expectedMatiereId});

  @override
  State<CourseImportPage> createState() => _CourseImportPageState();
}

class _CourseImportPageState extends State<CourseImportPage> {
  final _jsonCtrl = TextEditingController();
  CourseValidationResult? _lastResult;

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result != null && result.files.isNotEmpty) {
      final file = result.files.single;
      String? text;
      if (file.bytes != null) {
        text = utf8.decode(file.bytes!);
      } else if (file.path != null) {
        text = await File(file.path!).readAsString();
      }
      if (text != null) {
        setState(() => _jsonCtrl.text = text!);
        _validate(text);
      }
    }
  }

  void _validate(String raw) {
    setState(() {
      _lastResult = CourseImportValidator.validate(raw);
    });
  }

  Future<void> _import() async {
    final raw = _jsonCtrl.text.trim();
    if (raw.isEmpty) return;

    _validate(raw);
    if (_lastResult == null || !_lastResult!.isValid) return;

    final pkg = _lastResult!.package!;
    if (widget.expectedMatiereId != null &&
        pkg.matiere.id != widget.expectedMatiereId) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tRead('builder_ui.import_id_mismatch', {
              'expected': widget.expectedMatiereId!,
              'actual': pkg.matiere.id,
            }),
          ),
        ),
      );
      return;
    }

    final customProvider = context.read<CustomCoursesProvider>();
    final err = await customProvider.importCourse(pkg);
    if (err != null) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(err)));
      }
      return;
    }

    await context.read<ProgressionProvider>().loadProgression(pkg.matiere.id);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tRead('builder_ui.import_success', {'name': pkg.matiere.nom}),
          ),
        ),
      );
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        title: Text(context.t('builder_ui.import_title'), style: context.text.titleLarge),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.feedMaxWidth,
          ),
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                context.t('builder_ui.import_heading'),
                style: context.text.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                context.t('builder_ui.import_subtitle'),
                style: context.text.bodySmall,
              ),
              const SizedBox(height: AppSpacing.md),
              TextField(
                controller: _jsonCtrl,
                maxLines: 14,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                decoration: InputDecoration(
                  hintText: context.t('builder_ui.import_hint'),
                  alignLabelWithHint: true,
                ),
                onChanged: (v) {
                  if (v.trim().length > 20) _validate(v);
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  AppButton(
                    label: context.t('builder_ui.import_pick_file'),
                    icon: Icons.folder_open,
                    variant: AppButtonVariant.outlined,
                    onPressed: _pickFile,
                  ),
                  const SizedBox(width: 12),
                  AppButton(
                    label: context.t('builder_ui.import_clean'),
                    variant: AppButtonVariant.text,
                    onPressed: () {
                      final cleaned = _extractJson(_jsonCtrl.text);
                      if (cleaned != null) {
                        setState(() => _jsonCtrl.text = cleaned);
                        _validate(cleaned);
                      }
                    },
                  ),
                ],
              ),
              if (_lastResult != null) ...[
                const SizedBox(height: 20),
                if (_lastResult!.isValid)
                  AppCard(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle, color: c.success),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            context.t('builder_ui.import_valid'),
                            style: context.text.titleSmall,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text(
                    context.t('builder_ui.import_errors_count', {'count': '${_lastResult!.errors.length}'}),
                    style: context.text.titleSmall?.copyWith(color: c.error),
                  ),
                  ..._lastResult!.errors.map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '⚠ $e',
                        style: context.text.bodySmall?.copyWith(
                          color: c.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: AppSpacing.lg),
              AppButton(
                label: context.t('builder_ui.import_confirm'),
                icon: Icons.check,
                fullWidth: true,
                onPressed: _lastResult?.isValid == true ? _import : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _extractJson(String raw) {
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start >= 0 && end > start) {
      return raw.substring(start, end + 1);
    }
    return null;
  }
}
