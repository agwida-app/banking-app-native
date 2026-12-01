import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppColors {
  final String mode;
  final Color bg;
  final Color card;
  final Color border;
  final Color borderSoft;
  final Color gold;
  final Color goldSoft;
  final Color text;
  final Color textSoft;
  final Color textMuted;
  final Color inputBg;
  final Color inputBorder;
  final Color overlay;
  final Color fieldBg;
  final Color fieldText;
  final Color fieldBorder;
  /// Brand navy from the logo: app bars, main buttons, FAB, hero surfaces.
  final Color primary;
  /// Text/icons drawn on [primary] (the logo's gold).
  final Color onPrimary;

  const AppColors({
    required this.mode,
    required this.bg,
    required this.card,
    required this.border,
    required this.borderSoft,
    required this.gold,
    required this.goldSoft,
    required this.text,
    required this.textSoft,
    required this.textMuted,
    required this.inputBg,
    required this.inputBorder,
    required this.overlay,
    required this.fieldBg,
    required this.fieldText,
    required this.fieldBorder,
    required this.primary,
    required this.onPrimary,
  });
}

// Brand palette, taken from the logo: navy (#0E2560) and gold (#E1C169).
// "darkColors" is the default theme (ivory background, navy bars, gold
// accents); the name is historical — it is not a dark background.
const kBrandNavy = Color(0xFF0E2560);
const kBrandGold = Color(0xFFE1C169);

const darkColors = AppColors(
  mode: 'dark',
  bg: Color(0xFFF7F5EF),
  card: Color(0xFFFFFFFF),
  border: Color(0x4DB8913A),
  borderSoft: Color(0x33B8913A),
  // Deeper gold for text and accents so it stays readable on ivory/white.
  gold: Color(0xFF9A7428),
  goldSoft: Color(0x24B8913A),
  text: Color(0xFF0E1E3F),
  textSoft: Color(0xFF3A4763),
  textMuted: Color(0xFF5F687C),
  inputBg: Color(0x0A0E1E3F),
  inputBorder: Color(0x240E1E3F),
  overlay: Color(0x14000000),
  fieldBg: Color(0xFFFCFBF8),
  fieldText: Color(0xFF0E1E3F),
  fieldBorder: Color(0x400E1E3F),
  primary: kBrandNavy,
  onPrimary: kBrandGold,
);

// Alternative: plain white background with the same navy and gold.
const lightColors = AppColors(
  mode: 'light',
  bg: Color(0xFFFFFFFF),
  card: Color(0xFFFAF8F3),
  border: Color(0x4DB8913A),
  borderSoft: Color(0x33B8913A),
  gold: Color(0xFF9A7428),
  goldSoft: Color(0x24B8913A),
  text: Color(0xFF0E2560),
  textSoft: Color(0xFF3A4763),
  textMuted: Color(0xFF5F687C),
  inputBg: Color(0x0A0E2560),
  inputBorder: Color(0x240E2560),
  overlay: Color(0x14000000),
  fieldBg: Color(0xFFF7F5EF),
  fieldText: Color(0xFF0E2560),
  fieldBorder: Color(0x400E2560),
  primary: kBrandNavy,
  onPrimary: kBrandGold,
);

// Status colors tuned to pass WCAG AA (4.5:1) as text on the white/cream
// surfaces; the previous bright greens/reds/ambers were ~2-3.8:1.
const kGreen = Color(0xFF1E8E4E);
const kRed = Color(0xFFC0392B);
const kAmber = Color(0xFFB26A00);
const kWhatsappText = Color(0xFF0B7A5E);

const _themeKey = 'app_theme_mode';

class ThemeController extends ChangeNotifier {
  bool _isDark = true;
  bool get isDark => _isDark;
  AppColors get colors => _isDark ? darkColors : lightColors;

  ThemeController() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_themeKey);
    if (saved == 'light') _isDark = false;
    if (saved == 'dark') _isDark = true;
    notifyListeners();
  }

  Future<void> toggle() async {
    _isDark = !_isDark;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, _isDark ? 'dark' : 'light');
  }
}
