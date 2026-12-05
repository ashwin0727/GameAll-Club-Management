/// Centralized corner-radius scale — every card/button/input/chip/sheet in
/// the app pulls from here instead of scattering literal radius values, so
/// the whole product reads as one consistent shape language.
class AppRadius {
  const AppRadius._();

  static const double xs = 10;
  static const double sm = 10;
  // Boxes, buttons, inputs, list rows and menus all use a 10 px corner. Only sheets/dialogs (xl+) and pills
  // for non-interactive badges stay rounder.
  static const double md = 10;
  static const double lg = 10;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;
  static const double pill = 999;
}