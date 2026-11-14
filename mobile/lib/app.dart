import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/profile/application/profile_controller.dart';

class BeWiseApp extends ConsumerWidget {
  const BeWiseApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final locale = ref.watch(appLocaleProvider);
    final brandFonts = ref.watch(brandFontsProvider);

    return MaterialApp.router(
      title: 'beWise',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(brandFonts: brandFonts),
      darkTheme: AppTheme.dark(brandFonts: brandFonts),
      themeMode: ThemeMode.system,
      locale: locale,
      supportedLocales: const [Locale('fr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
    );
  }
}
