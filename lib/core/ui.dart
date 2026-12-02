import 'dart:convert';
import 'dart:ui' show FontFeature;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const orange = Color(0xffff791f);
const olive = Color(0xff768c56);
const green = Color(0xff55c785);
const teal = Color(0xff58d6ce);

ThemeData vardiTheme(Brightness brightness, String language) {
  final dark = brightness == Brightness.dark;
  final ink = dark ? const Color(0xfff2f4ef) : const Color(0xff1b231c);
  final secondary = dark ? const Color(0xffa5afa4) : const Color(0xff4c5a4d);
  final surface = dark ? const Color(0xff1b221c) : const Color(0xfff0f1e8);
  final bg = dark ? const Color(0xff101410) : const Color(0xfff9f8f1);
  final elevated = dark ? const Color(0xff263326) : const Color(0xffe5ebdc);
  final seed = ColorScheme.fromSeed(seedColor: olive, brightness: brightness);
  final palette = seed.copyWith(
    primary: dark ? orange : const Color(0xffad4200),
    onPrimary: dark ? const Color(0xff221307) : Colors.white,
    secondary: dark ? green : const Color(0xff286845),
    onSecondary: dark ? const Color(0xff0a2415) : Colors.white,
    surface: surface,
    onSurface: ink,
    onSurfaceVariant: secondary,
    surfaceContainer: elevated,
    surfaceContainerLow: dark
        ? const Color(0xff151b15)
        : const Color(0xfff5f4ec),
    surfaceContainerHighest: elevated,
    outline: dark ? const Color(0xff74836e) : const Color(0xff7a8976),
    outlineVariant: dark ? const Color(0xff344132) : const Color(0xffd3dccb),
    error: dark ? const Color(0xffff8585) : const Color(0xffa7212a),
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: palette,
    brightness: brightness,
    scaffoldBackgroundColor: bg,
    fontFamily: language == 'en' ? 'Manrope' : 'NotoDevanagari',
    fontFamilyFallback: const ['NotoDevanagari', 'Manrope'],
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      displaySmall: base.textTheme.displaySmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1.7,
        height: 1.09,
      ),
      headlineLarge: base.textTheme.headlineLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1,
        height: 1.13,
      ),
      headlineMedium: base.textTheme.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.65,
        height: 1.16,
      ),
      titleLarge: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.35,
      ),
      titleMedium: base.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
      ),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.38),
      labelLarge: base.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w800,
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    dividerColor: palette.outlineVariant,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceContainerLow,
      contentPadding: const EdgeInsets.symmetric(vertical: 16, horizontal: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: palette.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: ink,
        side: BorderSide(color: palette.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dialogTheme: DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      indicatorColor: dark ? const Color(0xff364732) : const Color(0xffdce8d6),
      height: 68,
      elevation: 0,
      labelTextStyle: const WidgetStatePropertyAll(
        TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
      ),
    ),
  );
}

class VardiCopy {
  const VardiCopy(this.values);
  final Map<String, dynamic> values;
  static VardiCopy of(BuildContext context) =>
      Localizations.of<VardiCopy>(context, VardiCopy) ?? const VardiCopy({});
  String get(String english, [Map<String, Object> args = const {}]) {
    var text = values[english] as String? ?? english;
    for (final e in args.entries) {
      text = text.replaceAll('{${e.key}}', '${e.value}');
    }
    return text;
  }
}

class CopyDelegate extends LocalizationsDelegate<VardiCopy> {
  const CopyDelegate();
  @override
  bool isSupported(Locale locale) =>
      ['en', 'hi', 'mr'].contains(locale.languageCode);
  @override
  Future<VardiCopy> load(Locale locale) async {
    if (locale.languageCode == 'en') return const VardiCopy({});
    final raw = await rootBundle.loadString(
      'assets/l10n/app_${locale.languageCode}.arb',
    );
    return VardiCopy(Map<String, dynamic>.from(jsonDecode(raw) as Map));
  }

  @override
  bool shouldReload(CopyDelegate old) => false;
}

String tr(BuildContext c, String key, [Map<String, Object> args = const {}]) =>
    VardiCopy.of(c).get(key, args);

extension VardiTheme on BuildContext {
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get type => Theme.of(this).textTheme;
  bool get dark => Theme.of(this).brightness == Brightness.dark;
  bool get reduceMotion =>
      MediaQuery.disableAnimationsOf(this) ||
      MediaQuery.accessibleNavigationOf(this);
}

String shortDate(BuildContext c, DateTime value) =>
    MaterialLocalizations.of(c).formatShortDate(value);

TextStyle numerals(TextStyle? base, {double? size, Color? color}) =>
    (base ?? const TextStyle()).copyWith(
      color: color,
      fontSize: size,
      fontWeight: FontWeight.w800,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

class PageBody extends StatelessWidget {
  const PageBody({
    super.key,
    required this.children,
    this.maxWidth = 720,
    this.padding = const EdgeInsets.fromLTRB(19, 16, 19, 28),
  });
  final List<Widget> children;
  final double maxWidth;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => ListView(
    padding: padding,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    children: [
      Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ],
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.outlined = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final bool outlined;
  @override
  Widget build(BuildContext context) => Material(
    color: color ?? context.colors.surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: outlined
          ? BorderSide(color: context.colors.outlineVariant)
          : BorderSide.none,
    ),
    child: Padding(padding: padding, child: child),
  );
}

class LineTitle extends StatelessWidget {
  const LineTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(tr(c, title), style: c.type.titleLarge),
          ),
        ),
        if (action != null)
          TextButton(onPressed: onAction, child: Text(tr(c, action!))),
      ],
    ),
  );
}

class PageTitle extends StatelessWidget {
  const PageTitle(this.title, this.subtitle, {super.key});
  final String title, subtitle;
  @override
  Widget build(BuildContext c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(tr(c, title), style: c.type.headlineLarge),
      ),
      const SizedBox(height: 6),
      Text(
        tr(c, subtitle),
        style: c.type.bodyMedium?.copyWith(color: c.colors.onSurfaceVariant),
      ),
      const SizedBox(height: 20),
    ],
  );
}

class TileAction extends StatelessWidget {
  const TileAction(
    this.icon,
    this.label,
    this.subtitle,
    this.open, {
    super.key,
    this.tint,
  });
  final IconData icon;
  final String label, subtitle;
  final VoidCallback? open;
  final Color? tint;
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: c.colors.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.colors.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 21, color: tint ?? c.colors.secondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr(c, label), style: c.type.titleMedium),
                    if (subtitle.isNotEmpty)
                      Text(
                        tr(c, subtitle),
                        style: c.type.bodySmall?.copyWith(
                          color: c.colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: c.colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class Metric extends StatelessWidget {
  const Metric(this.value, this.label, {super.key, this.color});
  final String value, label;
  final Color? color;
  @override
  Widget build(BuildContext c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: numerals(c.type.titleLarge, color: color)),
      const SizedBox(height: 2),
      Text(
        tr(c, label),
        style: c.type.bodySmall?.copyWith(color: c.colors.onSurfaceVariant),
      ),
    ],
  );
}

void message(BuildContext c, String text) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(tr(c, text))));
Future<bool> confirmAction(
  BuildContext c,
  String title,
  String detail,
  String action,
) => showDialog<bool>(
  context: c,
  builder: (d) => AlertDialog(
    title: Text(tr(d, title)),
    content: Text(tr(d, detail)),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(d, false),
        child: Text(tr(d, 'Cancel')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(d, true),
        child: Text(tr(d, action)),
      ),
    ],
  ),
).then((yes) => yes ?? false);
Future<T?> openPage<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

class Brand extends StatelessWidget {
  const Brand({super.key, this.size = 32});
  final double size;
  @override
  Widget build(BuildContext c) => Semantics(
    label: 'VARDI',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: CustomPaint(painter: _Mark(c.colors.onSurface)),
        ),
        const SizedBox(width: 7),
        Text(
          'VARDI',
          style: c.type.titleLarge?.copyWith(
            fontWeight: FontWeight.w900,
            letterSpacing: 3,
            fontSize: size * .63,
          ),
        ),
      ],
    ),
  );
}

class _Mark extends CustomPainter {
  const _Mark(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 32, size.height / 32);
    canvas.drawPath(
      Path()
        ..moveTo(2, 7)
        ..lineTo(9, 7)
        ..lineTo(16, 21)
        ..lineTo(23, 7)
        ..lineTo(30, 7)
        ..lineTo(19, 27)
        ..lineTo(13, 27)
        ..close(),
      Paint()..color = ink,
    );
    canvas.drawPath(
      Path()
        ..moveTo(12, 7)
        ..lineTo(20, 7)
        ..lineTo(16, 14)
        ..close(),
      Paint()..color = orange,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Mark old) => old.ink != ink;
}

Widget space([double size = 16]) => SizedBox(height: size);
