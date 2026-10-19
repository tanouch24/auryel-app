import 'package:flutter/services.dart';

/// Saisie d'une date de naissance : « 14031994 » devient « 14/03/1994 » au
/// fil de la frappe. N'agit QUE sur une saisie faite de chiffres (et de
/// barres) : « 17 mai 2000 », « 14-03-1994 » ou « 14.03.1994 » restent tels
/// quels (le lecteur de date les comprend déjà).
class BirthDateInputFormatter extends TextInputFormatter {
  const BirthDateInputFormatter();

  static final RegExp _digitsAndSlashes = RegExp(r'^[0-9/]*$');

  /// « 1403 » -> « 14/03 », « 14031994 » -> « 14/03/1994 ». `null` si la
  /// saisie n'est pas une simple suite de chiffres (au plus 8).
  static String? format(String text) {
    if (!_digitsAndSlashes.hasMatch(text)) return null;
    final digits = text.replaceAll('/', '');
    if (digits.length > 8) return null;
    // Barre tapée après un seul chiffre (« 4/3/1994 ») : on ne touche à rien.
    if (RegExp(r'(^|/)\d?/').hasMatch(text)) return null;
    final b = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i == 2 || i == 4) b.write('/');
      b.write(digits[i]);
    }
    return b.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // Effacement : on laisse faire (sinon la barre se réinsère aussitôt).
    if (newValue.text.length < oldValue.text.length) {
      final t = newValue.text;
      if (t.endsWith('/')) {
        final cut = t.substring(0, t.length - 1);
        return TextEditingValue(
          text: cut,
          selection: TextSelection.collapsed(offset: cut.length),
        );
      }
      return newValue;
    }
    // Plus de 8 chiffres : la frappe en trop est ignorée.
    final t = newValue.text;
    if (_digitsAndSlashes.hasMatch(t) && t.replaceAll('/', '').length > 8) {
      return oldValue;
    }
    final formatted = format(newValue.text);
    if (formatted == null || formatted == newValue.text) return newValue;
    // Barre tapée à la main au bon endroit (« 14/03/ ») : gardée.
    if (newValue.text == '$formatted/') return newValue;
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
