import 'package:flutter/material.dart';

/// 金额一律整数分。禁止在 UI 层出现 double 金额累加。
class Money {
  const Money._();

  static String format(int cents, {bool group = true, bool symbol = false}) {
    final neg = cents < 0;
    final abs = cents.abs();
    final i = abs ~/ 100;
    final d = abs % 100;
    final intStr = group ? _group(i) : '$i';
    final body = '$intStr.${d.toString().padLeft(2, '0')}';
    return '${neg ? '−' : ''}${symbol ? '¥' : ''}$body';
  }

  static String _group(int n) {
    final s = n.toString();
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  static int parse(String text) {
    final v = double.tryParse(text);
    if (v == null) return 0;
    return (v * 100).round();
  }

  /// 长数字缩字阶梯：与设计规格 3.4 一致
  static double fit(int cents, double base) {
    final n = format(cents.abs()).length;
    if (n <= 6) return base;
    if (n <= 8) return base * 0.86;
    if (n <= 10) return base * 0.72;
    if (n <= 12) return base * 0.58;
    return base * 0.46;
  }
}

/// 展示用颜色（分类色板，按序取用）
class ChartPalette {
  static const List<Color> light = [
    Color(0xFF1F6F5C), Color(0xFF3E8E7E), Color(0xFF7FB6A8), Color(0xFFFF6B4A),
    Color(0xFFFFB199), Color(0xFF4A6FA5), Color(0xFF8FA8D4), Color(0xFFC9C2B6),
  ];
  static const List<Color> dark = [
    Color(0xFF2E9B80), Color(0xFF4AA695), Color(0xFF8FC4B6), Color(0xFFFF8166),
    Color(0xFFFFC0AC), Color(0xFF6C8FC4), Color(0xFFA3B8DE), Color(0xFFB8B2A6),
  ];
}
