import 'package:flutter/material.dart';

import 'screens/chat_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CharacterChatApp());
}

class _KeyboardDismissNavigatorObserver extends NavigatorObserver {
  void _clearFocus() {
    FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _clearFocus();
    super.didPush(route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _clearFocus();
    super.didPop(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _clearFocus();
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _clearFocus();
    super.didRemove(route, previousRoute);
  }
}

class _LinjianPageTransitionsBuilder extends PageTransitionsBuilder {
  const _LinjianPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 250);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 220);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final enter = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    final exit = secondaryAnimation.drive(
      CurveTween(curve: Curves.easeOutCubic),
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: const Offset(0.18, 0),
        end: Offset.zero,
      ).animate(enter),
      child: SlideTransition(
        position: Tween<Offset>(
          begin: Offset.zero,
          end: const Offset(-0.045, 0),
        ).animate(exit),
        child: FadeTransition(opacity: enter, child: child),
      ),
    );
  }
}

class CharacterChatApp extends StatelessWidget {
  const CharacterChatApp({super.key});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF20231F);
    const mist = Color(0xFFF6F6F3);
    const teal = Color(0xFF19584A);
    final scheme = ColorScheme.fromSeed(
      seedColor: teal,
      brightness: Brightness.light,
      surface: const Color(0xFFFEFDFB),
    ).copyWith(
      primary: teal,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFEEF1EC),
      onPrimaryContainer: const Color(0xFF1F2924),
      secondary: const Color(0xFF57635B),
      secondaryContainer: const Color(0xFFE2EEE6),
      onSecondaryContainer: const Color(0xFF1D4939),
      surface: const Color(0xFFFEFDFB),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: const Color(0xFFF5F5F1),
      surfaceContainer: const Color(0xFFF1F2EE),
      surfaceContainerHigh: const Color(0xFFEDEEEA),
      surfaceContainerHighest: const Color(0xFFE6E8E3),
      onSurface: ink,
      onSurfaceVariant: const Color(0xFF666C67),
      outline: const Color(0xFFCBD0CA),
      outlineVariant: const Color(0xFFE5E6E2),
      error: const Color(0xFFBA4B4B),
    );

    final base = ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: mist,
      useMaterial3: true,
      fontFamilyFallback: const [
        'PingFang SC',
        'Noto Sans CJK SC',
        'Microsoft YaHei',
      ],
      splashFactory: InkRipple.splashFactory,
    );

    final readableTextTheme = base.textTheme
        .apply(bodyColor: ink, displayColor: ink)
        .copyWith(
          titleLarge: const TextStyle(
            color: ink,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
          ),
          titleMedium: const TextStyle(
            color: ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          bodyLarge: const TextStyle(color: ink, fontSize: 15.5, height: 1.5),
          bodyMedium: const TextStyle(color: ink, fontSize: 14, height: 1.45),
          labelLarge: const TextStyle(
            color: ink,
            fontWeight: FontWeight.w600,
          ),
        );

    return MaterialApp(
      navigatorObservers: [_KeyboardDismissNavigatorObserver()],
      debugShowCheckedModeBanner: false,
      title: '林间',
      themeMode: ThemeMode.light,
      theme: base.copyWith(
        textTheme: readableTextTheme,
        primaryTextTheme: readableTextTheme,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: _LinjianPageTransitionsBuilder(),
          },
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFEFDFB),
          foregroundColor: ink,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
          elevation: 0,
          scrolledUnderElevation: 0,
          toolbarHeight: 56,
          titleSpacing: 4,
        ),
        drawerTheme: const DrawerThemeData(
          backgroundColor: Color(0xFFFEFDFB),
          surfaceTintColor: Colors.transparent,
          width: 300,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(right: Radius.circular(14)),
          ),
        ),
        cardTheme: CardThemeData(
          color: scheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: scheme.onSurfaceVariant,
          textColor: ink,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 2,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
        ),
        dividerTheme: DividerThemeData(
          color: scheme.outlineVariant,
          thickness: 0.8,
          space: 1,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surfaceContainerLowest,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 15,
          ),
          floatingLabelStyle: const TextStyle(
            color: teal,
            fontWeight: FontWeight.w600,
          ),
          labelStyle: TextStyle(color: scheme.onSurfaceVariant),
          hintStyle: TextStyle(
            color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: const BorderSide(color: teal, width: 1.4),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(17),
            borderSide: BorderSide(color: scheme.error),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 18),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            elevation: 0,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(17),
            ),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
        iconButtonTheme: IconButtonThemeData(
          style: IconButton.styleFrom(
            foregroundColor: scheme.onSurfaceVariant,
            highlightColor: scheme.primaryContainer.withValues(alpha: 0.55),
          ),
        ),
        floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 1,
          highlightElevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: Color(0xFFFEFDFB),
          surfaceTintColor: Colors.transparent,
          modalBackgroundColor: Color(0xFFFEFDFB),
          modalBarrierColor: Color(0x520F1D1F),
          showDragHandle: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: scheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        popupMenuTheme: PopupMenuThemeData(
          color: scheme.surfaceContainerLowest,
          surfaceTintColor: Colors.transparent,
          textStyle: const TextStyle(color: ink, fontSize: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(17),
          ),
        ),
        menuTheme: MenuThemeData(
          style: MenuStyle(
            backgroundColor: WidgetStatePropertyAll(
              scheme.surfaceContainerLowest,
            ),
          ),
        ),
        dropdownMenuTheme: const DropdownMenuThemeData(
          textStyle: TextStyle(color: ink, fontSize: 14),
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: teal,
          selectionHandleColor: teal,
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF263234),
          contentTextStyle: const TextStyle(color: Colors.white),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          insetPadding: const EdgeInsets.all(14),
        ),
        tabBarTheme: TabBarThemeData(
          labelColor: scheme.onPrimaryContainer,
          unselectedLabelColor: scheme.onSurfaceVariant,
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
          dividerColor: Colors.transparent,
          indicatorSize: TabBarIndicatorSize.tab,
          indicator: BoxDecoration(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        chipTheme: base.chipTheme.copyWith(
          backgroundColor: scheme.surfaceContainer,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          labelStyle: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 12,
          ),
        ),
      ),
      home: const ChatScreen(),
    );
  }
}
