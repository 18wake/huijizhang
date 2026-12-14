import 'package:flutter/material.dart';

abstract final class HomePalette {
  static bool _dark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) =>
      _dark(context) ? const Color(0xFF0D1119) : const Color(0xFFF6F8FC);
  static Color surface(BuildContext context) =>
      _dark(context) ? const Color(0xFF141B28) : Colors.white;
  static Color border(BuildContext context) =>
      _dark(context) ? const Color(0xFF293347) : const Color(0xFFDCE3EF);
  static Color accent(BuildContext context) =>
      _dark(context) ? const Color(0xFF99B3FF) : const Color(0xFF2150DD);
  static Color onAccent(BuildContext context) =>
      _dark(context) ? const Color(0xFF0C1837) : Colors.white;
  static Color tint(BuildContext context) =>
      _dark(context) ? const Color(0xFF1D2D50) : const Color(0xFFE8EEFF);
  static Color summary(BuildContext context) =>
      _dark(context) ? const Color(0xFF192D65) : const Color(0xFF1944D7);
  static Color chart(BuildContext context) =>
      _dark(context) ? const Color(0xFF202F4F) : const Color(0xFFDCE8FF);
  static Color budget(BuildContext context) =>
      _dark(context) ? const Color(0xFF174873) : const Color(0xFFACD9FF);
  static Color asset(BuildContext context) =>
      _dark(context) ? const Color(0xFF101F41) : const Color(0xFF16336B);
}
