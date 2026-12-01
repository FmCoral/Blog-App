import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// 简约数据派全局主题（与 HUNAU-Booking 保持一致）。
///
/// - 浅灰底 `#F3F4F6`，白色内容面；深色用冷调深灰
/// - 绿色只强调重点；实心主按钮用 `#166534`（深色模式 `#4ADE80`）
/// - 卡片：白底 + 1px 细边框 + 14 圆角，默认无阴影
/// - 玻璃只用于悬浮层（底部导航、搜索、次要操作）
class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(AppSemanticColors.light, Brightness.light);
  static ThemeData dark() => _build(AppSemanticColors.dark, Brightness.dark);

  static ThemeData _build(AppSemanticColors c, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final onPrimary = isDark ? AppColors.bgDark : Colors.white;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: c.brand,
      onPrimary: onPrimary,
      secondary: c.brand,
      onSecondary: onPrimary,
      error: c.danger,
      onError: Colors.white,
      surface: c.surface,
      onSurface: c.text,
      surfaceContainerHighest: c.surfaceSubtle,
      outline: c.border,
      outlineVariant: c.border,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'sans-serif',
      splashFactory: InkRipple.splashFactory,
      colorScheme: colorScheme,
      primaryColor: c.brand,
      scaffoldBackgroundColor: c.bg,
      extensions: [c],

      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: c.bg,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: AppText.sectionTitle.copyWith(color: c.text),
        iconTheme: IconThemeData(color: c.text),
      ),

      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.cardAll,
          side: BorderSide(color: c.border),
        ),
      ),

      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.cardAll),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.card),
          ),
        ),
      ),

      listTileTheme: ListTileThemeData(
        iconColor: c.textMuted,
        textColor: c.text,
        minTileHeight: 48,
      ),
      dividerTheme: DividerThemeData(color: c.border, thickness: 1, space: 1),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: AppRadius.controlAll,
          borderSide: BorderSide(color: c.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.controlAll,
          borderSide: BorderSide(color: c.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.controlAll,
          borderSide: BorderSide(color: c.brand, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppRadius.controlAll,
          borderSide: BorderSide(color: c.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppRadius.controlAll,
          borderSide: BorderSide(color: c.danger, width: 1.5),
        ),
        labelStyle: AppText.bodyDense.copyWith(color: c.textMuted),
        hintStyle: AppText.bodyDense.copyWith(color: c.textMuted),
      ),

      chipTheme: ChipThemeData(
        backgroundColor: c.surface,
        selectedColor: c.brand.withValues(alpha: 0.12),
        side: BorderSide(color: c.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.pill),
        ),
        labelStyle: AppText.caption.copyWith(color: c.textMuted),
        secondaryLabelStyle: AppText.caption.copyWith(
          color: c.brandText,
          fontWeight: FontWeight.w600,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        showCheckmark: false,
      ),

      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.brand,
        linearTrackColor: c.brand.withValues(alpha: 0.15),
        circularTrackColor: c.brand.withValues(alpha: 0.15),
      ),

      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.primaryButtonBg,
        foregroundColor: onPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.primaryButtonBg,
          foregroundColor: onPrimary,
          disabledBackgroundColor: c.primaryButtonBg.withValues(alpha: 0.12),
          disabledForegroundColor: c.textMuted,
          minimumSize: const Size.fromHeight(48),
          elevation: 0,
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primaryButtonBg,
          foregroundColor: onPrimary,
          disabledBackgroundColor: c.primaryButtonBg.withValues(alpha: 0.12),
          disabledForegroundColor: c.textMuted,
          minimumSize: const Size.fromHeight(48),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          side: BorderSide(color: c.border),
          minimumSize: const Size.fromHeight(44),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.brandText,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
        ),
      ),

      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? (isDark ? AppColors.bgDark : Colors.white)
              : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? c.brand : null,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? c.brand
              : Colors.transparent,
        ),
        side: BorderSide(color: c.textMuted, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? c.brand : c.textMuted,
        ),
      ),

      tabBarTheme: TabBarThemeData(
        labelColor: c.brand,
        unselectedLabelColor: c.textMuted,
        indicatorColor: c.brand,
      ),

      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? c.surfaceSubtle : const Color(0xFF1F2937),
        contentTextStyle: TextStyle(color: isDark ? c.text : Colors.white),
        shape: RoundedRectangleBorder(borderRadius: AppRadius.controlAll),
      ),

      dividerColor: c.border,
    );
  }
}
