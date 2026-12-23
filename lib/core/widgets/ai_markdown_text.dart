import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';
import '../localization/app_l10n.dart';

/// Rendu Markdown moderne et structuré pour les réponses de Ngenou IA.
/// Gère : blocs de code (```lang), citations (>), listes numérotées (1.),
/// listes à puces (-, *, •), tableaux Markdown, titres (#, ##, ###),
/// séparateurs (---), gras (**), italique (*), code inline (`).
class AiMarkdownText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final bool selectable;

  const AiMarkdownText({
    super.key,
    required this.text,
    this.style,
    this.selectable = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = c.primary;

    final defaultStyle =
        style ??
        (context.text.bodyMedium?.copyWith(
              color: c.textPrimary,
              fontSize: 15,
              height: 1.58,
            ) ??
            TextStyle(
              color: c.textPrimary,
              fontSize: 15,
              height: 1.58,
            ));

    final lines = text.split('\n');
    final widgets = <Widget>[];

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final trimmed = line.trim();

      // 1. Bloc de code clôturé ```lang ... ``` (tolérant si non fermé pendant le typewriter)
      if (trimmed.startsWith('```')) {
        final lang = trimmed.substring(3).trim();
        final codeLines = <String>[];
        i++;
        while (i < lines.length && !lines[i].trim().startsWith('```')) {
          codeLines.add(lines[i]);
          i++;
        }
        widgets.add(
          _AiCodeBlock(
            language: lang,
            code: codeLines.join('\n'),
          ),
        );
        continue;
      }

      // 2. Citation / Callout (lignes consécutives commençant par >)
      if (trimmed.startsWith('>')) {
        final quoteLines = <String>[];
        while (i < lines.length && lines[i].trim().startsWith('>')) {
          final raw = lines[i].trim();
          final stripped = raw.length > 1 && raw[1] == ' '
              ? raw.substring(2)
              : raw.substring(1);
          quoteLines.add(stripped);
          i++;
        }
        i--;
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.primaryContainer.withValues(
                    alpha: isDark ? 0.35 : 0.50,
                  ),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(width: 3.5, color: c.primary),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (int q = 0; q < quoteLines.length; q++) ...[
                                if (quoteLines[q].trim().isEmpty)
                                  const SizedBox(height: 4)
                                else
                                  _buildInlineText(
                                    quoteLines[q],
                                    defaultStyle.copyWith(
                                      color: c.textPrimary,
                                      height: 1.5,
                                    ),
                                    c,
                                    isDark,
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        continue;
      }

      // 3. Tableau Markdown (| col 1 | col 2 |)
      if (trimmed.startsWith('|') && trimmed.endsWith('|')) {
        final tableLines = <String>[];
        while (i < lines.length &&
            lines[i].trim().startsWith('|') &&
            lines[i].trim().endsWith('|')) {
          tableLines.add(lines[i]);
          i++;
        }
        i--;
        widgets.add(_buildTable(tableLines, defaultStyle, c, isDark));
        continue;
      }

      // 4. Séparateur ---
      if (RegExp(r'^---+$').hasMatch(trimmed)) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(color: c.divider, thickness: 1, height: 1),
          ),
        );
        continue;
      }

      // 5. Titres # ## ### (robuste pendant le typewriter)
      final headingMatch = RegExp(r'^(#{1,3})\s*(.*)$').firstMatch(line);
      if (headingMatch != null && line.trimLeft().startsWith('#')) {
        final level = headingMatch.group(1)!.length;
        final content = headingMatch.group(2)!.trim();
        if (content.isEmpty) {
          widgets.add(const SizedBox(height: 4));
          continue;
        }
        if (level == 1) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildInlineText(
                    content,
                    defaultStyle.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: c.textPrimary,
                      height: 1.35,
                    ),
                    c,
                    isDark,
                  ),
                  const SizedBox(height: 6),
                  Divider(color: c.divider, height: 1, thickness: 1),
                ],
              ),
            ),
          );
        } else if (level == 2) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 3,
                    height: 16,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: primary,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                  ),
                  Expanded(
                    child: _buildInlineText(
                      content,
                      defaultStyle.copyWith(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: c.textPrimary,
                        height: 1.35,
                      ),
                      c,
                      isDark,
                    ),
                  ),
                ],
              ),
            ),
          );
        } else {
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 3),
              child: _buildInlineText(
                content,
                defaultStyle.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                  height: 1.35,
                ),
                c,
                isDark,
              ),
            ),
          );
        }
        continue;
      }

      // 6. Liste numérotée (1. item / 1) item)
      final orderedMatch = RegExp(r'^(\s*)(\d+)[.)]\s+(.+)$').firstMatch(line);
      if (orderedMatch != null) {
        final indent = orderedMatch.group(1)!.length;
        final number = orderedMatch.group(2)!;
        final content = orderedMatch.group(3)!;
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: indent * 4.0, top: 4, bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(top: 1, right: 9),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.primaryContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    number,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? c.textPrimary : c.primary,
                      height: 1.0,
                    ),
                  ),
                ),
                Expanded(
                  child: _buildInlineText(content, defaultStyle, c, isDark),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // 7. Liste à puces (-, *, •)
      final listMatch = RegExp(r'^(\s*)([-*•])\s+(.+)$').firstMatch(line);
      if (listMatch != null) {
        final indent = listMatch.group(1)!.length;
        final content = listMatch.group(3)!;
        widgets.add(
          Padding(
            padding: EdgeInsets.only(left: 6.0 + indent * 4, top: 3, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 9),
                  child: Container(
                    width: 5.5,
                    height: 5.5,
                    decoration: BoxDecoration(
                      color: primary.withValues(alpha: 0.85),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: _buildInlineText(content, defaultStyle, c, isDark),
                ),
              ],
            ),
          ),
        );
        continue;
      }

      // 8. Ligne vide
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }

      // 9. Ligne normale avec markdown inline
      widgets.add(_buildInlineText(line, defaultStyle, c, isDark));
    }

    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: widgets,
    );

    if (selectable) {
      return SelectionArea(child: column);
    }
    return column;
  }

  /// Rendu inline : **gras**, *italique*, `code`
  static Widget _buildInlineText(
    String text,
    TextStyle defaultStyle,
    AppColorTokens c,
    bool isDark,
  ) {
    final normalized = text.replaceAll('***', '**');
    final pattern = RegExp(r'\*\*(.*?)\*\*|\*(.*?)\*|`(.*?)`', dotAll: true);
    final spans = <TextSpan>[];
    var lastEnd = 0;

    for (final match in pattern.allMatches(normalized)) {
      if (match.start > lastEnd) {
        spans.add(
          TextSpan(
            text: normalized.substring(lastEnd, match.start),
            style: defaultStyle,
          ),
        );
      }
      if (match.group(1) != null) {
        spans.add(
          TextSpan(
            text: match.group(1),
            style: defaultStyle.copyWith(
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
        );
      } else if (match.group(2) != null) {
        spans.add(
          TextSpan(
            text: match.group(2),
            style: defaultStyle.copyWith(fontStyle: FontStyle.italic),
          ),
        );
      } else if (match.group(3) != null) {
        spans.add(
          TextSpan(
            text: ' ${match.group(3)} ',
            style: TextStyle(
              color: isDark ? c.textPrimary : c.primary,
              backgroundColor: c.primaryContainer.withValues(
                alpha: isDark ? 0.55 : 0.70,
              ),
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
              fontSize: defaultStyle.fontSize != null
                  ? defaultStyle.fontSize! - 1.5
                  : 13.5,
            ),
          ),
        );
      }
      lastEnd = match.end;
    }

    if (lastEnd < normalized.length) {
      spans.add(
        TextSpan(text: normalized.substring(lastEnd), style: defaultStyle),
      );
    }

    return Text.rich(TextSpan(children: spans));
  }

  /// Extrait les cellules d'une ligne de tableau Markdown.
  static List<String> _parseTableRow(String row) {
    final cells = row.split('|');
    if (cells.length > 2) {
      return cells.sublist(1, cells.length - 1).map((c) => c.trim()).toList();
    }
    return [];
  }

  /// Détermine si une ligne de tableau est un séparateur d'en-tête (ex: |---|---|).
  static bool _isSeparatorRow(String row) {
    final cells = _parseTableRow(row);
    if (cells.isEmpty) return false;
    return cells.every((cell) => RegExp(r'^:?-+:?$').hasMatch(cell));
  }

  /// Détermine l'alignement des colonnes depuis le séparateur d'en-tête.
  static List<TextAlign> _parseAlignments(String separatorRow) {
    final cells = _parseTableRow(separatorRow);
    return cells.map((cell) {
      if (cell.startsWith(':') && cell.endsWith(':')) {
        return TextAlign.center;
      } else if (cell.endsWith(':')) {
        return TextAlign.right;
      } else {
        return TextAlign.left;
      }
    }).toList();
  }

  /// Rendu moderne du tableau avec défilement horizontal et thème harmonisé.
  static Widget _buildTable(
    List<String> tableLines,
    TextStyle defaultStyle,
    AppColorTokens c,
    bool isDark,
  ) {
    if (tableLines.isEmpty) return const SizedBox.shrink();

    final headerCells = _parseTableRow(tableLines[0]);
    if (headerCells.isEmpty) return const SizedBox.shrink();

    List<TextAlign> alignments = List.filled(
      headerCells.length,
      TextAlign.left,
    );
    int dataStartIndex = 1;

    if (tableLines.length > 1 && _isSeparatorRow(tableLines[1])) {
      alignments = _parseAlignments(tableLines[1]);
      dataStartIndex = 2;
    }

    while (alignments.length < headerCells.length) {
      alignments.add(TextAlign.left);
    }

    final tableRows = <TableRow>[];

    tableRows.add(
      TableRow(
        decoration: BoxDecoration(
          color: c.primaryContainer.withValues(alpha: isDark ? 0.30 : 0.42),
        ),
        children: headerCells.asMap().entries.map((entry) {
          final index = entry.key;
          final cellText = entry.value;
          final align = alignments[index];
          return TableCell(
            verticalAlignment: TableCellVerticalAlignment.middle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Align(
                alignment: align == TextAlign.center
                    ? Alignment.center
                    : align == TextAlign.right
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: _buildInlineText(
                  cellText,
                  defaultStyle.copyWith(
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                  ),
                  c,
                  isDark,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );

    for (int i = dataStartIndex; i < tableLines.length; i++) {
      final rowCells = _parseTableRow(tableLines[i]);
      final paddedCells = List<String>.from(rowCells);
      while (paddedCells.length < headerCells.length) {
        paddedCells.add('');
      }
      if (paddedCells.length > headerCells.length) {
        paddedCells.removeRange(headerCells.length, paddedCells.length);
      }

      final isEven = (i - dataStartIndex) % 2 == 0;
      tableRows.add(
        TableRow(
          decoration: BoxDecoration(
            color: isEven
                ? Colors.transparent
                : c.subtleSurface.withValues(alpha: 0.45),
          ),
          children: paddedCells.asMap().entries.map((entry) {
            final index = entry.key;
            final cellText = entry.value;
            final align = alignments[index];
            return TableCell(
              verticalAlignment: TableCellVerticalAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Align(
                  alignment: align == TextAlign.center
                      ? Alignment.center
                      : align == TextAlign.right
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: _buildInlineText(cellText, defaultStyle, c, isDark),
                ),
              ),
            );
          }).toList(),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        decoration: BoxDecoration(
          color: c.cardSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border, width: 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            defaultColumnWidth: const IntrinsicColumnWidth(),
            border: TableBorder(
              horizontalInside: BorderSide(color: c.divider, width: 0.6),
              verticalInside: BorderSide(color: c.divider, width: 0.6),
            ),
            children: tableRows,
          ),
        ),
      ),
    );
  }
}

class _AiCodeBlock extends StatefulWidget {
  final String language;
  final String code;

  const _AiCodeBlock({required this.language, required this.code});

  @override
  State<_AiCodeBlock> createState() => _AiCodeBlockState();
}

class _AiCodeBlockState extends State<_AiCodeBlock> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _copyCode() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final langLabel = widget.language.isNotEmpty
        ? widget.language.toUpperCase()
        : 'CODE';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0A0F1E) : c.subtleSurface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isDark
                    ? c.cardSurface.withValues(alpha: 0.75)
                    : c.cardSurface,
                border: Border(bottom: BorderSide(color: c.divider)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.code_rounded,
                    size: 14,
                    color: c.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    langLabel,
                    style: context.text.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: c.textSecondary,
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    onTap: _copyCode,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _copied ? Icons.check_rounded : Icons.copy_rounded,
                            size: 13,
                            color: _copied ? c.success : c.textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _copied
                                ? context.t('common.copied')
                                : context.t('common.copy'),
                            style: context.text.labelSmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _copied ? c.success : c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(14),
              child: Text(
                widget.code,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  height: 1.55,
                  color: c.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
