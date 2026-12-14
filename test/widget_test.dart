import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:localleaf/app.dart';
import 'package:localleaf/core/models/project_models.dart';
import 'package:localleaf/features/compiler/compiler_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('LocalLeaf welcome screen renders', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          availableEnginesProvider.overrideWith(
            (ref) async => const [
              EngineInfo(
                type: LatexEngineType.latexmk,
                available: true,
                resolvedPath: 'latexmk',
              ),
            ],
          ),
        ],
        child: const LocalLeafApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LocalLeaf'), findsWidgets);
    expect(find.text('New Starter Project'), findsOneWidget);
    expect(find.text('Open Project Folder'), findsOneWidget);
  });
}
