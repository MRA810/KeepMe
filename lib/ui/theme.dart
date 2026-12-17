import 'package:material_ui/material_ui.dart';

/// The soft "squircle" corner used for every surface and button.
RoundedSuperellipseBorder squircle(
  double radius, {
  BorderSide side = BorderSide.none,
}) => RoundedSuperellipseBorder(
  borderRadius: BorderRadius.circular(radius),
  side: side,
);

ThemeData appTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF2E7D5B),
    brightness: brightness,
  );
  final button = squircle(16);
  return ThemeData(
    colorScheme: scheme,
    appBarTheme: const AppBarTheme(
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
    ),
    cardTheme: CardThemeData(shape: squircle(26)),
    dialogTheme: DialogThemeData(shape: squircle(32)),
    bottomSheetTheme: const BottomSheetThemeData(
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(shape: squircle(22)),
    snackBarTheme: SnackBarThemeData(shape: squircle(20)),
    listTileTheme: ListTileThemeData(shape: squircle(20)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: squircle(22),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: button),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: button),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: button),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: squircle(15)),
    ),
    checkboxTheme: CheckboxThemeData(shape: squircle(7)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    ),
    datePickerTheme: DatePickerThemeData(
      shape: squircle(32),
      dayShape: WidgetStatePropertyAll(squircle(14)),
    ),
    timePickerTheme: TimePickerThemeData(
      shape: squircle(32),
      hourMinuteShape: squircle(18),
      dayPeriodShape: squircle(16),
    ),
  );
}
