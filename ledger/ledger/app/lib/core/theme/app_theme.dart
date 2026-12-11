import 'package:flutter/material.dart';
import 'dart:ui' show FontFeature;

class Palette {
  final Color bg, card, border, text, text2, text3, primary, primarySoft, accent, accentSoft, income, track, danger, warning;
  const Palette({
    required this.bg, required this.card, required this.border, required this.text, required this.text2, required this.text3,
    required this.primary, required this.primarySoft, required this.accent, required this.accentSoft,
    required this.income, required this.track, required this.danger, required this.warning,
  });

  static const light = Palette(
    bg: Color(0xFFFAF6EF), card: Color(0xFFFFFFFF), border: Color(0xFFECE7DE),
    text: Color(0xFF1A1A1A), text2: Color(0xFF6B6B6B), text3: Color(0xFF9E9E9E),
    primary: Color(0xFF1F6F5C), primarySoft: Color(0xFFE8F1EE),
    accent: Color(0xFFFF6B4A), accentSoft: Color(0xFFFFEDE8),
    income: Color(0xFF4A6FA5), track: Color(0xFFECE7DE),
    danger: Color(0xFFD4553A), warning: Color(0xFFC9A227),
  );

  static const dark = Palette(
    bg: Color(0xFF121212), card: Color(0xFF1A1A1A), border: Color(0xFF2A2A2A),
    text: Color(0xFFF2F2F2), text2: Color(0xFFA0A0A0), text3: Color(0xFF6E6E6E),
    primary: Color(0xFF2E9B80), primarySoft: Color(0xFF16302A),
    accent: Color(0xFFFF8166), accentSoft: Color(0xFF3A1F19),
    income: Color(0xFF6C8FC4), track: Color(0xFF2A2A2A),
    danger: Color(0xFFE5705A), warning: Color(0xFFD9B44A),
  );

  static Palette of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? dark : light;
}

class AppTheme {
  static const radiusCard = 20.0;
  static const radiusBtn = 14.0;
  static const radiusInput = 12.0;
  static const radiusTag = 8.0;

  static ThemeData _build(Palette p, Brightness b) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: b,
      scaffoldBackgroundColor: p.bg,
      colorScheme: ColorScheme(
        brightness: b, primary: p.primary, onPrimary: Colors.white, secondary: p.accent,
        onSecondary: Colors.white, error: p.danger, onError: Colors.white,
        surface: p.card, onSurface: p.text,
      ),
      splashFactory: InkSparkle.splashFactory,
    );
    return base.copyWith(
      textTheme: base.textTheme
          .apply(bodyColor: p.text, displayColor: p.text)
          .copyWith(
            displayLarge: TextStyle(fontSize: 34, height: 40 / 34, fontWeight: FontWeight.w600, letterSpacing: -0.6, color: p.text, fontFeatures: const [FontFeature.tabularFigures()]),
            headlineMedium: TextStyle(fontSize: 24, height: 32 / 24, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: p.text),
            titleLarge: TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: p.text),
            bodyLarge: TextStyle(fontSize: 16, height: 24 / 16, color: p.text),
            bodyMedium: TextStyle(fontSize: 13, height: 18 / 13, color: p.text2),
            bodySmall: TextStyle(fontSize: 11, height: 14 / 11, color: p.text3),
          ),
      dividerColor: p.border,
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.card, elevation: 0, shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24)))),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(backgroundColor: p.primary, foregroundColor: Colors.white, minimumSize: const Size.fromHeight(52), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radiusBtn)), textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
      textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: p.primary, minimumSize: const Size(44, 44))),
      appBarTheme: AppBarTheme(backgroundColor: p.bg, elevation: 0, foregroundColor: p.text, centerTitle: true),
    );
  }

  static ThemeData get light => _build(Palette.light, Brightness.light);
  static ThemeData get dark => _build(Palette.dark, Brightness.dark);
}

/// 统一的数字文本：等宽、可缩放、不被主题覆盖
class NumText extends StatelessWidget {
  final String text;
  final double size;
  final Color? color;
  final FontWeight weight;
  const NumText(this.text, {super.key, this.size = 16, this.color, this.weight = FontWeight.w600});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: TextStyle(
        fontSize: size, height: 1.15, fontWeight: weight, color: color ?? Palette.of(context).text,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}
