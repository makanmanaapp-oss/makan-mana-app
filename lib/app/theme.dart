import 'package:flutter/material.dart';

import '../core/constants/app_colors.dart';

/// Tipografi rasmi MakanMana: Inter untuk skrip Latin (BM/EN/nombor/harga).
/// Cina Ringkas & Tamil jatuh ke font sistem Android (Noto Sans SC /
/// Noto Sans Tamil) melalui fallback enjin — Inter TIDAK dipaksa pada glyph
/// yang tidak disokongnya. Tiada muat turun font runtime.
const kFontFamily = 'Inter';
const kFontFamilyFallback = <String>['Roboto', 'sans-serif'];

/// SP10.2: TOKEN TEMA JELAS — satu sumber kebenaran warna ikut mod.
/// PERATURAN KAD: background = [card], tajuk = [onCard], sari kata =
/// [onCardMuted]. JANGAN campur (kad putih + teks tema = putih-atas-putih).
/// Kelas tulen (tanpa BuildContext) supaya boleh diuji unit.
class MMColors {
  const MMColors({
    required this.appBackground,
    required this.card,
    required this.elevatedCard,
    required this.onCard,
    required this.onCardMuted,
    required this.onCardFaint,
    required this.border,
    required this.chipBackground,
    required this.chipSelectedBackground,
    required this.chipText,
    required this.iconMuted,
    required this.softFill,
  });

  final Color appBackground;
  final Color card;
  final Color elevatedCard;

  /// Teks utama atas kad.
  final Color onCard;

  /// Teks sekunder atas kad — JANGAN lebih pudar dari ini untuk info penting.
  final Color onCardMuted;

  /// Teks paling pudar (disabled/hint) — masih boleh dibaca.
  final Color onCardFaint;
  final Color border;
  final Color chipBackground;
  final Color chipSelectedBackground;
  final Color chipText;
  final Color iconMuted;

  /// Isian lembut aksen (dulu softYellow).
  final Color softFill;

  // Aksen identiti — SAMA dua-dua mod (kekalkan jenama).
  static const danger = AppColors.primaryRed;
  static const accentYellow = AppColors.warmYellow;
  static const successGreen = AppColors.healthyGreen;

  static const light = MMColors(
    appBackground: AppColors.creamBackground,
    card: AppColors.cardWhite,
    elevatedCard: AppColors.cardWhite,
    onCard: AppColors.darkText,
    onCardMuted: AppColors.mutedText,
    onCardFaint: AppColors.fadedText,
    border: AppColors.softBorder,
    chipBackground: AppColors.cardWhite,
    chipSelectedBackground: AppColors.selectedYellow,
    chipText: AppColors.darkText,
    iconMuted: AppColors.iconNeutral,
    softFill: AppColors.softYellow,
  );

  /// DARK MODE RASMI (ZIP "MakanMana Dark Mode Redesign"): charcoal
  /// berlapis (BUKAN hitam tulen), merah aksi kekal, kuning dipilih
  /// #F6D778 WAJIB teks gelap (#17191D) — sama seperti Bright.
  static const dark = MMColors(
    appBackground: Color(0xFF0F1115),
    card: Color(0xFF171A20),
    elevatedCard: Color(0xFF1E2229),
    onCard: Color(0xFFF5F7FA),
    onCardMuted: Color(0xFFC8CDD5),
    onCardFaint: Color(0xFF8C939F),
    border: Color(0xFF2C313A),
    chipBackground: Color(0xFF1A1D22),
    chipSelectedBackground: AppColors.selectedYellow,
    chipText: Color(0xFFF5F7FA),
    iconMuted: Color(0xFF8C939F),
    softFill: Color(0xFF262214),
  );

  /// Teks gelap atas permukaan kuning dipilih (ZIP #17191D) — dua-dua mod.
  static const selectedDarkText = Color(0xFF17191D);

  /// Permukaan bersalut merah (banner promo gelap, blok akaun — ZIP).
  static const redTintSurfaceDark = Color(0xFF211719);

  static MMColors forBrightness({required bool isDark}) =>
      isDark ? dark : light;
}

/// Akses token dari widget: `context.mm.card`, `context.mm.onCard`, ...
/// Getter lama (tCard/tText/...) dikekalkan sebagai delegat — pemanggil
/// SP10 sedia ada tidak perlu diubah.
extension ThemeColorsX on BuildContext {
  bool get isDarkMode => Theme.of(this).brightness == Brightness.dark;

  MMColors get mm => MMColors.forBrightness(isDark: isDarkMode);

  Color get tCard => mm.card;
  Color get tText => mm.onCard;
  Color get tMuted => mm.onCardMuted;
  Color get tBorder => mm.border;
  Color get tSoftFill => mm.softFill;
}

/// Bentuk sudut yang dikongsi: kad, butang dan medan nampak sekeluarga.
class MMRadius {
  const MMRadius._();
  static const card = 18.0;
  static const button = 14.0;
  static const field = 14.0;
  static const sheet = 28.0;
}

/// Tema "Sambal Yellow Food AI" - cerah, warm, premium, phone-first.
class AppTheme {
  AppTheme._();

  static ThemeData light() => _build(
        MMColors.light,
        const ColorScheme(
          brightness: Brightness.light,
          primary: AppColors.primaryRed,
          onPrimary: Colors.white,
          secondary: AppColors.warmYellow,
          onSecondary: AppColors.darkText,
          error: AppColors.deepSambalRed,
          onError: Colors.white,
          surface: AppColors.cardWhite,
          onSurface: AppColors.darkText,
          surfaceContainerHighest: AppColors.softYellow,
          outline: AppColors.softBorder,
          outlineVariant: AppColors.softBorder,
        ),
      );

  /// SP10: mod gelap — guna palet Threads yang SAMA dengan bahagian
  /// sosial supaya seluruh app konsisten. Aksen merah/kuning kekal
  /// (identiti MakanMana tidak berubah).
  static ThemeData dark() => _build(
        MMColors.dark,
        const ColorScheme(
          brightness: Brightness.dark,
          primary: AppColors.primaryRed,
          onPrimary: Colors.white,
          secondary: AppColors.warmYellow,
          onSecondary: AppColors.darkText,
          error: AppColors.deepSambalRed,
          onError: Colors.white,
          surface: Color(0xFF171A20),
          onSurface: Color(0xFFF5F7FA),
          surfaceContainerHighest: Color(0xFF1E2229),
          outline: Color(0xFF2C313A),
          outlineVariant: Color(0xFF2C313A),
        ),
      );

  static ThemeData _build(MMColors mm, ColorScheme scheme) {
    final isDark = scheme.brightness == Brightness.dark;
    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: kFontFamily,
      fontFamilyFallback: kFontFamilyFallback,
    );

    TextStyle font(double size, FontWeight weight, Color color) => TextStyle(
          fontFamily: kFontFamily,
          fontFamilyFallback: kFontFamilyFallback,
          fontSize: size,
          fontWeight: weight,
          color: color,
          letterSpacing: 0,
        );

    RoundedRectangleBorder rounded(double radius) =>
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius));

    // Semua butang: bentuk dan huruf yang sama.
    final buttonText = font(16, FontWeight.w700, Colors.white);
    OutlineInputBorder field(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(MMRadius.field),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      textTheme: _untracked(base.textTheme),
      scaffoldBackgroundColor: mm.appBackground,
      dividerColor: mm.border,
      dividerTheme: DividerThemeData(color: mm.border, thickness: 1, space: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: mm.appBackground,
        surfaceTintColor: Colors.transparent,
        foregroundColor: mm.onCard,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: font(20, FontWeight.w700, mm.onCard),
      ),
      cardTheme: CardThemeData(
        color: mm.card,
        elevation: isDark ? 0 : 2,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: mm.border),
        ),
        margin: EdgeInsets.zero,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: mm.iconMuted,
        titleTextStyle: font(15, FontWeight.w600, mm.onCard),
        subtitleTextStyle:
            font(13, FontWeight.w400, mm.onCardMuted).copyWith(height: 1.35),
        leadingAndTrailingTextStyle:
            font(13, FontWeight.w700, AppColors.primaryRed),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryRed,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          shape: rounded(MMRadius.button),
          textStyle: buttonText,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: rounded(MMRadius.button),
          textStyle: font(15, FontWeight.w700, Colors.white),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primaryRed,
          minimumSize: const Size.fromHeight(52),
          side: const BorderSide(color: AppColors.primaryRed, width: 1.5),
          shape: rounded(MMRadius.button),
          textStyle: buttonText,
        ).copyWith(
          // Butang yang belum boleh ditekan tidak patut berbingkai merah.
          side: WidgetStateProperty.resolveWith((states) => BorderSide(
                color: states.contains(WidgetState.disabled)
                    ? mm.border
                    : AppColors.primaryRed,
                width: 1.5,
              )),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primaryRed,
          shape: rounded(MMRadius.button),
          textStyle: font(14, FontWeight.w600, AppColors.primaryRed),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: mm.chipBackground,
        selectedColor: mm.chipSelectedBackground,
        side: BorderSide(color: mm.border),
        labelStyle: TextStyle(
          fontFamily: kFontFamily,
          color: mm.chipText,
          fontWeight: FontWeight.w600,
        ),
        // ZIP: chip DIPILIH = kuning #F6D778 + teks GELAP (kedua-dua mod)
        // — jangan sesekali putih-atas-kuning.
        secondaryLabelStyle: const TextStyle(
          fontFamily: kFontFamily,
          color: MMColors.selectedDarkText,
          fontWeight: FontWeight.w600,
        ),
        shape: rounded(24),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.primaryRed,
        unselectedLabelColor: mm.onCardMuted,
        indicatorColor: AppColors.primaryRed,
        dividerColor: mm.border,
        labelStyle: font(14.5, FontWeight.w700, AppColors.primaryRed),
        unselectedLabelStyle: font(14.5, FontWeight.w600, mm.onCardMuted),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? Colors.white
                : mm.iconMuted),
        trackColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? AppColors.primaryRed
                : mm.elevatedCard),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? Colors.transparent
                : mm.border),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: mm.card,
        hintStyle: TextStyle(
            fontFamily: kFontFamily, color: isDark ? mm.onCardMuted : null),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        border: field(mm.border),
        enabledBorder: field(mm.border),
        focusedBorder: field(AppColors.primaryRed, 2),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? mm.elevatedCard : mm.card,
        surfaceTintColor: Colors.transparent,
        shape: rounded(24),
        titleTextStyle: font(18, FontWeight.w700, mm.onCard),
        contentTextStyle:
            font(14.5, FontWeight.w400, mm.onCardMuted).copyWith(height: 1.45),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? mm.elevatedCard : mm.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MMRadius.button),
          side: BorderSide(color: mm.border),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: mm.card,
        surfaceTintColor: Colors.transparent,
        dragHandleColor:
            isDark ? const Color(0xFF4A505B) : const Color(0xFFCFCBC4),
        shape: const RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(MMRadius.sheet)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        // ZIP: permukaan elevated charcoal, bukan kelabu rawak.
        backgroundColor: isDark ? mm.elevatedCard : AppColors.darkText,
        contentTextStyle: TextStyle(
            fontFamily: kFontFamily, color: isDark ? mm.onCard : Colors.white),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MMRadius.button),
          side: isDark ? BorderSide(color: mm.border) : BorderSide.none,
        ),
      ),
    );
  }

  /// Material merenggangkan huruf badan dan label untuk Roboto. Inter sudah
  /// cukup renggang, jadi teks nampak lebih padat dan sekata tanpanya.
  static TextTheme _untracked(TextTheme t) {
    TextStyle? tight(TextStyle? style) => style?.copyWith(letterSpacing: 0);
    TextStyle? title(TextStyle? style) =>
        style?.copyWith(letterSpacing: 0, fontWeight: FontWeight.w700);
    return TextTheme(
      displayLarge: tight(t.displayLarge),
      displayMedium: tight(t.displayMedium),
      displaySmall: tight(t.displaySmall),
      headlineLarge: tight(t.headlineLarge),
      headlineMedium: tight(t.headlineMedium),
      headlineSmall: tight(t.headlineSmall),
      titleLarge: title(t.titleLarge),
      titleMedium: title(t.titleMedium),
      titleSmall: title(t.titleSmall),
      bodyLarge: tight(t.bodyLarge),
      bodyMedium: tight(t.bodyMedium),
      bodySmall: tight(t.bodySmall),
      labelLarge: tight(t.labelLarge),
      labelMedium: tight(t.labelMedium),
      labelSmall: tight(t.labelSmall),
    );
  }
}
