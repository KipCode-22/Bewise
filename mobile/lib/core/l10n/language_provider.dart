import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'strings.dart';

enum AppLanguage {
  fr,
  en;

  String get code => name;

  Locale get locale => Locale(name);

  static AppLanguage fromCode(String code) => code == 'en' ? AppLanguage.en : AppLanguage.fr;
}

/// Langue de l'interface. Avant la connexion : celle du téléphone (français par défaut).
class LanguageController extends Notifier<AppLanguage> {
  @override
  AppLanguage build() {
    final code = PlatformDispatcher.instance.locale.languageCode;
    return code == 'en' ? AppLanguage.en : AppLanguage.fr;
  }

  void set(AppLanguage language) => state = language;
}

final languageProvider = NotifierProvider<LanguageController, AppLanguage>(LanguageController.new);

final stringsProvider =
    Provider<Strings>((ref) => Strings(ref.watch(languageProvider) == AppLanguage.en));
