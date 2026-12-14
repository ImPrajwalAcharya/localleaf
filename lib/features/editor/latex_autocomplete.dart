import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:re_editor/re_editor.dart';

import 'project_index_service.dart';

enum LatexPromptKind {
  citation('BIB', Colors.orange),
  label('REF', Colors.lightBlue),
  environment('ENV', Colors.purpleAccent),
  command('CMD', Color(0xFF2EB85C));

  const LatexPromptKind(this.badge, this.color);

  final String badge;
  final Color color;
}

class LatexCompletionPrompt extends CodePrompt {
  const LatexCompletionPrompt({
    required super.word,
    required this.kind,
    this.insertText,
    this.cursorOffsetFromEnd = 0,
    this.detail,
  });

  final LatexPromptKind kind;
  final String? insertText;
  final int cursorOffsetFromEnd;
  final String? detail;

  @override
  CodeAutocompleteResult get autocomplete {
    final text = insertText ?? word;
    final offset = (text.length - cursorOffsetFromEnd).clamp(0, text.length);
    return CodeAutocompleteResult(
      input: '',
      word: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }

  @override
  bool match(String input) {
    if (input.isEmpty) return true;
    return word.toLowerCase().contains(input.toLowerCase());
  }
}

class LatexAutocompletePromptsBuilder implements CodeAutocompletePromptsBuilder {
  LatexAutocompletePromptsBuilder({
    required this.getIndex,
  });

  final ProjectIndex Function() getIndex;

  static final RegExp _citeContextRegex = RegExp(
    r'\\(?:paren|text|auto|foot|full|super|smart)?cite[a-zA-Z*]*(?:\[[^\]]*\])*\{(?:[^}]*,)?\s*([^},]*)$',
  );
  static final RegExp _refContextRegex = RegExp(
    r'\\(?:eq|page|auto|c|C)?ref\{([^}]*)$',
  );
  static final RegExp _envContextRegex = RegExp(
    r'\\(?:begin|end)\{([^}]*)$',
  );
  static final RegExp _cmdContextRegex = RegExp(r'(\\[a-zA-Z]+)$');

  static const List<String> _commonEnvironments = [
    'equation',
    'equation*',
    'align',
    'align*',
    'figure',
    'table',
    'tabular',
    'itemize',
    'enumerate',
    'abstract',
    'center',
    'quote',
    'verbatim',
    'theorem',
    'proof',
    'minipage',
    'frame',
  ];

  static const List<LatexCompletionPrompt> _commonCommands = [
    LatexCompletionPrompt(
      word: r'\section',
      insertText: r'\section{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Section heading',
    ),
    LatexCompletionPrompt(
      word: r'\subsection',
      insertText: r'\subsection{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Subsection heading',
    ),
    LatexCompletionPrompt(
      word: r'\subsubsection',
      insertText: r'\subsubsection{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Subsubsection heading',
    ),
    LatexCompletionPrompt(
      word: r'\chapter',
      insertText: r'\chapter{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Chapter heading',
    ),
    LatexCompletionPrompt(
      word: r'\begin',
      insertText: r'\begin{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Start environment',
    ),
    LatexCompletionPrompt(
      word: r'\end',
      insertText: r'\end{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'End environment',
    ),
    LatexCompletionPrompt(
      word: r'\textbf',
      insertText: r'\textbf{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Bold text',
    ),
    LatexCompletionPrompt(
      word: r'\textit',
      insertText: r'\textit{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Italic text',
    ),
    LatexCompletionPrompt(
      word: r'\emph',
      insertText: r'\emph{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Emphasized text',
    ),
    LatexCompletionPrompt(
      word: r'\texttt',
      insertText: r'\texttt{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Monospace text',
    ),
    LatexCompletionPrompt(
      word: r'\cite',
      insertText: r'\cite{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Bibliography citation',
    ),
    LatexCompletionPrompt(
      word: r'\ref',
      insertText: r'\ref{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Cross-reference',
    ),
    LatexCompletionPrompt(
      word: r'\eqref',
      insertText: r'\eqref{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Equation reference',
    ),
    LatexCompletionPrompt(
      word: r'\label',
      insertText: r'\label{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Define reference label',
    ),
    LatexCompletionPrompt(
      word: r'\frac',
      insertText: r'\frac{}{}',
      cursorOffsetFromEnd: 3,
      kind: LatexPromptKind.command,
      detail: 'Math fraction',
    ),
    LatexCompletionPrompt(
      word: r'\sqrt',
      insertText: r'\sqrt{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Square root',
    ),
    LatexCompletionPrompt(
      word: r'\sum',
      insertText: r'\sum_{i=1}^{n}',
      kind: LatexPromptKind.command,
      detail: 'Summation',
    ),
    LatexCompletionPrompt(
      word: r'\int',
      insertText: r'\int_{a}^{b}',
      kind: LatexPromptKind.command,
      detail: 'Integral',
    ),
    LatexCompletionPrompt(
      word: r'\usepackage',
      insertText: r'\usepackage{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Load package',
    ),
    LatexCompletionPrompt(
      word: r'\includegraphics',
      insertText: r'\includegraphics[width=\linewidth]{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Insert image',
    ),
    LatexCompletionPrompt(
      word: r'\input',
      insertText: r'\input{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Include .tex file',
    ),
    LatexCompletionPrompt(
      word: r'\item',
      insertText: r'\item ',
      kind: LatexPromptKind.command,
      detail: 'List item',
    ),
    LatexCompletionPrompt(
      word: r'\caption',
      insertText: r'\caption{}',
      cursorOffsetFromEnd: 1,
      kind: LatexPromptKind.command,
      detail: 'Figure / table caption',
    ),
    LatexCompletionPrompt(
      word: r'\href',
      insertText: r'\href{}{}',
      cursorOffsetFromEnd: 3,
      kind: LatexPromptKind.command,
      detail: 'Hyperlink',
    ),
  ];

  @override
  CodeAutocompleteEditingValue? build(
    BuildContext context,
    CodeLine codeLine,
    CodeLineSelection selection,
  ) {
    if (!selection.isCollapsed) return null;
    final text = codeLine.text;
    final offset = selection.extentOffset.clamp(0, text.length);
    final beforeCursor = text.substring(0, offset);
    final index = getIndex();

    // 1. \cite{...}
    final citeMatch = _citeContextRegex.firstMatch(beforeCursor);
    if (citeMatch != null) {
      final query = citeMatch.group(1) ?? '';
      final prompts = index.citations
          .where((c) => query.isEmpty || c.key.toLowerCase().contains(query.toLowerCase()) || (c.title?.toLowerCase().contains(query.toLowerCase()) ?? false))
          .map(
            (c) => LatexCompletionPrompt(
              word: c.key,
              kind: LatexPromptKind.citation,
              detail: c.subtitle,
            ),
          )
          .toList();
      if (prompts.isEmpty) return null;
      return CodeAutocompleteEditingValue(
        input: query,
        prompts: prompts,
        index: 0,
      );
    }

    // 2. \ref{...} / \eqref{...}
    final refMatch = _refContextRegex.firstMatch(beforeCursor);
    if (refMatch != null) {
      final query = refMatch.group(1) ?? '';
      final prompts = index.labels
          .where((l) => query.isEmpty || l.name.toLowerCase().contains(query.toLowerCase()))
          .map(
            (l) => LatexCompletionPrompt(
              word: l.name,
              kind: LatexPromptKind.label,
              detail: '${l.filePath}:${l.line}',
            ),
          )
          .toList();
      if (prompts.isEmpty) return null;
      return CodeAutocompleteEditingValue(
        input: query,
        prompts: prompts,
        index: 0,
      );
    }

    // 3. \begin{...} / \end{...}
    final envMatch = _envContextRegex.firstMatch(beforeCursor);
    if (envMatch != null) {
      final query = envMatch.group(1) ?? '';
      final prompts = _commonEnvironments
          .where((e) => query.isEmpty || e.startsWith(query.toLowerCase()))
          .map(
            (e) => LatexCompletionPrompt(
              word: e,
              kind: LatexPromptKind.environment,
              detail: 'LaTeX environment',
            ),
          )
          .toList();
      if (prompts.isEmpty) return null;
      return CodeAutocompleteEditingValue(
        input: query,
        prompts: prompts,
        index: 0,
      );
    }

    // 4. \command
    final cmdMatch = _cmdContextRegex.firstMatch(beforeCursor);
    if (cmdMatch != null) {
      final query = cmdMatch.group(1)!;
      if (query.length < 2) return null;
      final lower = query.toLowerCase();
      final prompts = _commonCommands
          .where((c) => c.word.toLowerCase().startsWith(lower) && c.word != query)
          .toList();
      if (prompts.isEmpty) return null;
      return CodeAutocompleteEditingValue(
        input: query,
        prompts: prompts,
        index: 0,
      );
    }

    return null;
  }
}

class LatexAutocompleteView extends StatelessWidget
    implements PreferredSizeWidget {
  const LatexAutocompleteView({
    super.key,
    required this.notifier,
    required this.onSelected,
  });

  final ValueNotifier<CodeAutocompleteEditingValue> notifier;
  final ValueChanged<CodeAutocompleteResult> onSelected;

  static const double _itemHeight = 32;
  static const double _width = 340;
  static const int _maxVisibleItems = 7;

  @override
  Size get preferredSize {
    final count = math.min(notifier.value.prompts.length, _maxVisibleItems);
    return Size(_width, math.max(_itemHeight, count * _itemHeight + 8));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(8),
      color: theme.colorScheme.surfaceContainerHigh,
      child: Container(
        width: _width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: theme.dividerColor),
        ),
        child: ValueListenableBuilder<CodeAutocompleteEditingValue>(
          valueListenable: notifier,
          builder: (context, value, _) {
            return ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 4),
              shrinkWrap: true,
              itemCount: value.prompts.length,
              itemBuilder: (context, index) {
                final prompt = value.prompts[index];
                final isSelected = index == value.index;
                final latexPrompt =
                    prompt is LatexCompletionPrompt ? prompt : null;

                return InkWell(
                  onTap: () {
                    notifier.value = value.copyWith(index: index);
                    onSelected(notifier.value.autocomplete);
                  },
                  child: Container(
                    height: _itemHeight,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    color: isSelected
                        ? theme.colorScheme.primary.withValues(alpha: 0.2)
                        : null,
                    child: Row(
                      children: [
                        if (latexPrompt != null) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: latexPrompt.kind.color
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              latexPrompt.kind.badge,
                              style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: latexPrompt.kind.color,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          prompt.word,
                          style: TextStyle(
                            fontFamily: 'Consolas',
                            fontSize: 12.5,
                            fontWeight: isSelected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        if (latexPrompt?.detail != null) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              latexPrompt!.detail!,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.right,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
