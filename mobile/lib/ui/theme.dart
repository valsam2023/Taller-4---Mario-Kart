import 'package:material_ui/material_ui.dart';

// Paleta navideña clara: rojo, verde abeto, azul noche y mucha nieve (blanco).
const kRed = Color(0xFFC62828);
const kGreen = Color(0xFF1F6B3A);
const kNight = Color(0xFF12305A);
const kSnow = Color(0xFFF4F9FF);
const kGold = Color(0xFFE8B923);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kRed, brightness: Brightness.light).copyWith(
    primary: kRed,
    onPrimary: Colors.white,
    secondary: kGreen,
    onSecondary: Colors.white,
    surface: kSnow,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kSnow,
    appBarTheme: const AppBarTheme(
      backgroundColor: kNight,
      foregroundColor: Colors.white,
      centerTitle: true,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        textStyle: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(56),
        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      height: 74,
      labelTextStyle: WidgetStatePropertyAll(TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
    ),
  );
}
