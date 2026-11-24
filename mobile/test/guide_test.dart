import 'package:bewise/core/storage/token_storage.dart';
import 'package:bewise/features/guide/data/guide_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void main() {
  test('chaque rubrique du guide est complète dans les deux langues', () {
    expect(guideSections.length, greaterThanOrEqualTo(12));
    for (final section in guideSections) {
      for (final text in [section.title, section.summary, ...section.points]) {
        expect(text.$1.trim(), isNotEmpty);
        expect(text.$2.trim(), isNotEmpty);
        expect(text.$1, isNot(text.$2), reason: 'traduction manquante : ${text.$1}');
      }
      expect(section.points, isNotEmpty);
    }
  });

  testWidgets('Plus > Guide d\'utilisation : on déplie une rubrique', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(buildTestApp(
      auth: FakeAuthApi(),
      profile: completedProfileApi(),
      storage: InMemoryTokenStorage(access: 'access', refresh: 'refresh'),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Plus')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guide d\'utilisation'));
    await tester.pumpAndSettle();

    expect(find.text('Bien démarrer'), findsOneWidget);
    expect(find.text('Le budget'), findsOneWidget);
    expect(find.textContaining('divisé par le nombre de jours'), findsNothing); // replié
    await tester.tap(find.text('Le budget'));
    await tester.pumpAndSettle();
    expect(find.textContaining('divisé par le nombre de jours'), findsOneWidget);
  });
}
