import 'package:material_ui/material_ui.dart';

/// Colours and type from the Penpot design system ("Design system · Học cùng"), the same tokens
/// as hoccung-frontend/src/app/globals.css.
abstract final class C {
  static const bg = Color(0xFFF7F6FB);
  static const ink = Color(0xFF14121F);
  static const sub = Color(0xFF5C5A6E);
  static const line = Color(0xFFE7E4F0);
  static const violet = Color(0xFF7C3AED);
  static const violet50 = Color(0xFFF7F3FF);
  static const violet100 = Color(0xFFF3E8FF);
  static const magenta = Color(0xFFD946EF);
  static const sun = Color(0xFFFACC15);
  static const ok = Color(0xFF15803D);
  static const okBg = Color(0xFFF0FDF4);
  static const warn = Color(0xFF92400E);
  static const warnBg = Color(0xFFFEF3C7);
  static const bad = Color(0xFFB42318);
  static const badBg = Color(0xFFFEE4E2);
  static const keySoft = Color(0xFFE9E7F2);
  static const keyPad = Color(0xFFF1F0F6);

  static const brand = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [violet, magenta],
  );
}

ThemeData buildTheme() {
  const font = 'BeVietnamPro';
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: font,
    scaffoldBackgroundColor: C.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: C.violet,
      primary: C.violet,
      surface: Colors.white,
      onSurface: C.ink,
      error: C.bad,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: C.ink, displayColor: C.ink, fontFamily: font),
    dividerColor: C.line,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: C.violet, width: 2),
      ),
    ),
  );
}
