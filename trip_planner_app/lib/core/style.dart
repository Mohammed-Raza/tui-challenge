import 'package:material_ui/material_ui.dart';

const sky = Color(0xfff2f8fc),
    navy = Color(0xff092c48),
    ocean = Color(0xff00689d),
    sun = Color(0xffffad57),
    line = Color(0xffd3e4ef),
    soft = Color(0xffe3f3fc);
const gap = SizedBox(height: 8, width: 8);
const inset = EdgeInsets.all(16);
const radius = BorderRadius.all(Radius.circular(16));
const heading = TextStyle(
  fontSize: 20,
  fontWeight: FontWeight.w700,
  color: navy,
);
const fare = TextStyle(
  fontSize: 32,
  fontWeight: FontWeight.w800,
  color: ocean,
  fontFeatures: [FontFeature.tabularFigures()],
);
final plannerTheme = ThemeData(
  useMaterial3: true,
  scaffoldBackgroundColor: sky,
  colorScheme: ColorScheme.fromSeed(
    seedColor: ocean,
    primary: ocean,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: navy,
    onSurfaceVariant: const Color(0xff40617a),
    outlineVariant: line,
  ),
  textTheme: const TextTheme(
    headlineMedium: TextStyle(
      fontSize: 28,
      fontWeight: FontWeight.w800,
      color: navy,
      letterSpacing: -0.7,
    ),
    titleLarge: heading,
    bodyMedium: TextStyle(fontSize: 16, color: navy),
    bodyLarge: TextStyle(fontSize: 16, color: navy),
  ),
  iconButtonTheme: const IconButtonThemeData(
    style: ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size.square(48)),
      foregroundColor: WidgetStatePropertyAll(ocean),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: sky,
    prefixIconColor: ocean,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: line),
    ),
  ),
);
Duration fade(BuildContext context) => MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 180);

class Panel extends StatelessWidget {
  const Panel(this.child, {super.key});
  final Widget child;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: radius,
      side: BorderSide(color: line),
    ),
    child: Padding(padding: inset, child: child),
  );
}
