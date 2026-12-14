import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/features/editor/project_index_service.dart';

void main() {
  group('ProjectIndexService', () {
    final service = ProjectIndexService();

    test('extracts LaTeX labels and ignores commented labels', () {
      const tex = r'''
\section{Intro}
\label{sec:intro}
% \label{sec:commented}
\begin{equation}
  \label{eq:euler}
  e^{i\pi} + 1 = 0
\end{equation}
''';

      final labels = service.extractLabels(tex, 'main.tex');
      expect(labels.map((l) => l.name).toList(), ['sec:intro', 'eq:euler']);
      expect(labels[0].line, 2);
      expect(labels[1].line, 5);
    });

    test('extracts BibTeX citations with title and year', () {
      const bib = r'''
@article{knuth1984tex,
  author = {Donald E. Knuth},
  title = {The {\TeX}book},
  year = {1984}
}

@inproceedings{vaswani2017attention,
  author = "Ashish Vaswani",
  title = "Attention Is All You Need",
  year = 2017
}
''';

      final citations = service.extractCitations(bib);
      expect(citations.length, 2);
      expect(citations[0].key, 'knuth1984tex');
      expect(citations[0].title, r'The \TeXbook');
      expect(citations[0].year, '1984');
      expect(citations[1].key, 'vaswani2017attention');
      expect(citations[1].title, 'Attention Is All You Need');
      expect(citations[1].year, '2017');
    });
  });
}
