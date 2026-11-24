import 'package:bewise/core/config/server_address.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fakes.dart';

void main() {
  test('l\'adresse saisie est nettoyée', () {
    expect(normalizeServerAddress(' 192.168.1.20:8000 '), 'http://192.168.1.20:8000');
    expect(normalizeServerAddress('http://192.168.1.20:8000/api/v1/'), 'http://192.168.1.20:8000');
    expect(normalizeServerAddress('https://api.bewise.cm'), 'https://api.bewise.cm');
    expect(normalizeServerAddress(''), isNull);
    expect(normalizeServerAddress('http://'), isNull);
  });

  Future<void> openDialog(
    WidgetTester tester, {
    required InMemoryServerAddressStore store,
    required bool reachable,
  }) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      buildTestApp(
        auth: FakeAuthApi(),
        profile: FakeProfileApi(),
        serverStore: store,
        serverCheck: (_) async => reachable,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Serveur : 10.0.2.2:8000'), findsOneWidget);
    await tester.tap(find.text('Serveur : 10.0.2.2:8000'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '192.168.1.20:8000');
    await tester.tap(find.text('Vérifier et enregistrer'));
    await tester.pumpAndSettle();
  }

  testWidgets('une adresse qui répond est enregistrée et affichée', (tester) async {
    final store = InMemoryServerAddressStore();
    await openDialog(tester, store: store, reachable: true);
    expect(store.value, 'http://192.168.1.20:8000');
    expect(find.text('Serveur : 192.168.1.20:8000'), findsOneWidget);
  });

  testWidgets('une adresse qui ne répond pas n\'est pas enregistrée, et on explique pourquoi', (tester) async {
    final store = InMemoryServerAddressStore();
    await openDialog(tester, store: store, reachable: false);
    expect(store.value, isNull);
    expect(find.textContaining('Aucun serveur beWise ne répond'), findsOneWidget);
  });
}
