import 'dart:io';

import 'package:bewise/core/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _weights = ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('chaque graisse de Sora est livrée dans le dossier assets', () {
    for (final weight in _weights) {
      final file = File('assets/google_fonts/Sora-$weight.ttf');
      expect(file.existsSync(), isTrue, reason: weight);
      expect(file.lengthSync(), greaterThan(10000), reason: weight);
    }
    expect(File('assets/google_fonts/OFL.txt').readAsStringSync(), contains('SIL Open Font License'));
  });

  test('les fichiers sont déclarés dans pubspec.yaml : ils sont dans le paquet de l\'application', () async {
    // google_fonts cherche « Famille-Graisse.ttf » parmi les assets avant tout téléchargement (désactivé dans main.dart).
    for (final weight in _weights) {
      final data = await rootBundle.load('assets/google_fonts/Sora-$weight.ttf');
      expect(data.lengthInBytes, greaterThan(10000), reason: weight);
    }
  });

  test('les titres utilisent Sora', () {
    expect(AppTheme.light().textTheme.headlineLarge?.fontFamily, contains('Sora'));
    expect(AppTheme.light(brandFonts: false).textTheme.headlineLarge?.fontFamily, isNot(contains('Sora')));
  });
}
