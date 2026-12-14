import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/features/synctex/synctex_service.dart';

void main() {
  group('SyncTexService', () {
    final service = SyncTexService();

    // 72 bp ≈ 4736287 sp (72 * 65781.76)
    const sampleSyncTex = '''
SyncTeX Version:1
Input:1:D:/proj/paper/main.tex
Input:2:D:/proj/paper/chapters/intro.tex
Output:pdf
Magnification:1000
Unit:1
X Offset:0
Y Offset:0
Content:
{1
h1,12:4736287,6578176:19734528,789381,197345
h2,25:4736287,13156352:19734528,789381,197345
}1
''';

    test('parses inputs and performs inverse search (PDF -> source)', () {
      final data = service.parse(sampleSyncTex);
      expect(data.inputs[1], 'D:/proj/paper/main.tex');
      expect(data.inputs[2], 'D:/proj/paper/chapters/intro.tex');

      final hit1 = data.inverseSearch(page: 1, xPt: 100, yPt: 98);
      expect(hit1, isNotNull);
      expect(hit1!.filePath, 'D:/proj/paper/main.tex');
      expect(hit1.line, 12);

      final hit2 = data.inverseSearch(page: 1, xPt: 120, yPt: 198);
      expect(hit2, isNotNull);
      expect(hit2!.filePath, 'D:/proj/paper/chapters/intro.tex');
      expect(hit2.line, 25);
    });

    test('performs forward search (source -> PDF)', () {
      final data = service.parse(sampleSyncTex);

      final pdfLoc = data.forwardSearch(
        filePath: r'D:\proj\paper\chapters\intro.tex',
        line: 25,
        requestId: 1,
      );
      expect(pdfLoc, isNotNull);
      expect(pdfLoc!.page, 1);
      expect(pdfLoc.xPt, closeTo(72.0, 1.0));
      expect(pdfLoc.yPt, closeTo(188.0, 2.0));
      expect(pdfLoc.widthPt, closeTo(300.0, 2.0));
    });
  });
}
