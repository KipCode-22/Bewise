import 'package:flutter/material.dart';

/// Palette beWise.
///
/// Idée : un vert profond (confiance, croissance) relevé d'un jaune « soleil »,
/// sur des fonds clairs légèrement verts (et non crème) pour une lecture nette.
/// Les dépenses sont en rouge hibiscus, les revenus en vert : couleurs sémantiques
/// réservées aux montants (étapes suivantes), jamais à la décoration.
abstract final class AppColors {
  // Marque
  static const forest = Color(0xFF0B4F43);
  static const forestDeep = Color(0xFF073A31);
  static const sun = Color(0xFFF2B01E);
  static const sunSoft = Color(0xFFFCEFC4);
  static const mint = Color(0xFFD4ECE3);

  // Neutres (thème clair)
  static const mist = Color(0xFFF1F5F3);
  static const paper = Color(0xFFFFFFFF);
  static const line = Color(0xFFD6E0DB);
  static const ink = Color(0xFF0F1F1B);
  static const inkSoft = Color(0xFF55665F);

  // Sémantique
  static const income = Color(0xFF17834F);
  static const expense = Color(0xFFC8323F);
  static const danger = Color(0xFFB3261E);

  // Thème sombre
  static const nightBg = Color(0xFF0A1411);
  static const nightSurface = Color(0xFF12201B);
  static const nightLine = Color(0xFF223630);
  static const nightInk = Color(0xFFE8F1EE);
  static const nightInkSoft = Color(0xFF9AB0A8);
  static const nightPrimary = Color(0xFF5ED6B1);
  static const nightSun = Color(0xFFF5C451);
  static const nightHero = Color(0xFF0B2F27);
}
