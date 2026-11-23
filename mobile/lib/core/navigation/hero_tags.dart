/// Un tag UNIQUE par bouton flottant.
///
/// Par défaut, tous les FloatingActionButton partagent le même tag d'animation (Hero). Or la barre du bas
/// garde plusieurs écrans vivants en même temps (Accueil, Transactions, Plus...) : dès qu'un écran est ouvert
/// par-dessus, Flutter trouve plusieurs boutons de même tag et lève « multiple heroes share the same tag ».
abstract final class HeroTags {
  static const home = 'fab-home';
  static const transactions = 'fab-transactions';
  static const categories = 'fab-categories';
  static const recurring = 'fab-recurring';
  static const goals = 'fab-goals';
  static const debts = 'fab-debts';
}
