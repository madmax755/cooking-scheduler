import 'package:material_ui/material_ui.dart' hide Step;
import 'model.dart';

const paper = Color(0xfff8f7f0);
const cream = Color(0xfffffefa);
const ink = Color(0xff193b2e);
const green = Color(0xff28563f);
const red = Color(0xffcf4324);
const muted = Color(0xff62685f);
const line = Color(0xffdfdfd3);
const pale = Color(0xffe9f0e3);
const labelStyle = TextStyle(fontWeight: FontWeight.w700, color: ink);
const caption = TextStyle(
  fontSize: 13,
  color: muted,
  fontWeight: FontWeight.w500,
);
const gap = SizedBox(height: 14);
TextStyle heading(double size) => TextStyle(
  fontFamily: 'Fraunces',
  fontSize: size,
  letterSpacing: -size * .045,
  height: 1.1,
  color: ink,
  fontWeight: FontWeight.w600,
);
IconData methodIcon(Method m) => switch (m) {
  Method.oven => Icons.microwave_outlined,
  Method.stovetop => Icons.soup_kitchen_outlined,
  Method.airFryer => Icons.air_outlined,
  Method.grill => Icons.outdoor_grill_outlined,
  Method.microwave => Icons.microwave_outlined,
  Method.noCook => Icons.eco_outlined,
};
ThemeData simmerTheme() {
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    fontFamily: 'DM Sans',
    scaffoldBackgroundColor: paper,
    colorScheme: ColorScheme.fromSeed(
      seedColor: green,
      primary: green,
      surface: cream,
      onSurface: const Color(0xff252f29),
    ),
    dividerColor: line,
    iconTheme: const IconThemeData(color: green, size: 20),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: red,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        textStyle: const TextStyle(
          fontFamily: 'DM Sans',
          fontWeight: FontWeight.w700,
          fontSize: 15,
        ),
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: cream,
        minimumSize: const Size(0, 48),
        side: const BorderSide(color: Color(0xffc9d0c1)),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: shape,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: Color(0xffcdd2c5)),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: ink,
      actionTextColor: Colors.white,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.color = cream,
    this.padding = EdgeInsets.zero,
  });
  final Widget child;
  final Color color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: line),
      borderRadius: BorderRadius.circular(17),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class Sheet extends StatelessWidget {
  const Sheet(this.title, {super.key, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: heading(26))),
              CloseButton(),
            ],
          ),
          gap,
          ...children,
        ],
      ),
    ),
  );
}

Future<T?> showSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: cream,
      constraints: const BoxConstraints(maxWidth: 540),
      builder: (_) => child,
    );

Future<bool> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title, style: heading(24)),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
