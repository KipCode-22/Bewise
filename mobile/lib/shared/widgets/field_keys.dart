import 'package:flutter/widgets.dart';

/// Clés des champs que les tests doivent toucher. Le texte « Catégorie » n'est que l'étiquette dessinée
/// à l'intérieur du champ : elle n'est pas l'élément interactif, d'où l'avertissement de `tap()`.
abstract final class FieldKeys {
  static const category = Key('field-category');
}
