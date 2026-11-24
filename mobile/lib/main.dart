import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app.dart';
import 'core/config/server_address.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // La police Sora est livrée avec l'application (assets/google_fonts) : jamais de téléchargement.
  GoogleFonts.config.allowRuntimeFetching = false;
  // Licence de la police, affichée avec les autres dans la page « Licences » de Flutter.
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/google_fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(['google_fonts', 'Sora'], license);
  });
  // Adresse du serveur choisie dans l'application lors d'un lancement précédent.
  String? savedServer;
  try {
    savedServer = await const SecureServerAddressStore().read();
  } catch (_) {
    savedServer = null; // stockage indisponible : adresse par défaut
  }
  runApp(ProviderScope(
    overrides: [initialServerAddressProvider.overrideWithValue(savedServer)],
    child: const BeWiseApp(),
  ));
}
