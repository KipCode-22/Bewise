import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app.dart';

void main() {
  // La police Sora est livrée avec l'application (assets/google_fonts) : jamais de téléchargement.
  GoogleFonts.config.allowRuntimeFetching = false;
  // Licence de la police, affichée avec les autres dans la page « Licences » de Flutter.
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/google_fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['google_fonts', 'Sora'], license);
  });
  runApp(const ProviderScope(child: BeWiseApp()));
}
