import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_scope.dart';
import 'core/palette.dart';
import 'core/toast_host.dart';
import 'state/app_state.dart';
import 'ui/login_page.dart';
import 'ui/shell.dart';
import 'ui/splash_page.dart';

class UjingApp extends StatefulWidget {
  final AppState state;

  const UjingApp({super.key, required this.state});

  @override
  State<UjingApp> createState() => _UjingAppState();
}

class _UjingAppState extends State<UjingApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navKey = GlobalKey<NavigatorState>();
  late bool _wasLoggedIn;

  AppState get _state => widget.state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wasLoggedIn = _state.loggedIn;
    _state.addListener(_onStateChanged);
    _state.bootstrap();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (mounted) setState(() {});
  }

  void _onStateChanged() {
    final now = _state.loggedIn;
    if (_wasLoggedIn && !now) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navKey.currentState?.popUntil((route) => route.isFirst);
      });
    }
    _wasLoggedIn = now;
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _state,
      builder: (context, _) {
        final platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
        final dark = switch (_state.themePref) {
          ThemePref.dark => true,
          ThemePref.light => false,
          ThemePref.system => platformBrightness == Brightness.dark,
        };
        final pal = dark ? AppPalette.dark : AppPalette.light;
        final overlay = (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          statusBarColor: const Color(0x00000000),
          systemNavigationBarColor: pal.bg,
          systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
          systemNavigationBarDividerColor: const Color(0x00000000),
        );
        return AppScope(
          state: _state,
          child: PaletteScope(
            palette: pal,
            child: AnnotatedRegion<SystemUiOverlayStyle>(
              value: overlay,
              child: WidgetsApp(
                title: '净洗',
                color: pal.bg,
                debugShowCheckedModeBanner: false,
                navigatorKey: _navKey,
                locale: const Locale('zh', 'CN'),
                localizationsDelegates: const [
                  GlobalWidgetsLocalizations.delegate,
                  // TextField 等基础组件在无 MaterialApp 时依赖这两个委托提供中文文案。
                  // ignore: deprecated_member_use
                  GlobalMaterialLocalizations.delegate,
                  // ignore: deprecated_member_use
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
                pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) => PageRouteBuilder<T>(
                  settings: settings,
                  pageBuilder: (context, animation, secondaryAnimation) => builder(context),
                  transitionsBuilder: (context, animation, secondaryAnimation, child) {
                    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
                    return FadeTransition(
                      opacity: curved,
                      child: SlideTransition(
                        position: Tween<Offset>(begin: const Offset(0.03, 0), end: Offset.zero).animate(curved),
                        child: child,
                      ),
                    );
                  },
                ),
                builder: (context, child) {
                  return DefaultTextStyle(
                    style: AppText.body(pal.text),
                    child: MediaQuery.withClampedTextScaling(
                      minScaleFactor: 0.9,
                      maxScaleFactor: 1.25,
                      child: ColoredBox(
                        color: pal.bg,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ?child,
                            const IgnorePointer(child: ToastHost()),
                          ],
                        ),
                      ),
                    ),
                  );
                },
                home: const RootGate(),
              ),
            ),
          ),
        );
      },
    );
  }
}

class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    Widget child;
    if (state.booting) {
      child = const SplashPage(key: ValueKey('splash'));
    } else if (!state.loggedIn) {
      child = const LoginPage(key: ValueKey('login'));
    } else {
      child = const MainShell(key: ValueKey('shell'));
    }
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 380),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        fit: StackFit.expand,
        children: [
          ...previousChildren,
          ?currentChild,
        ],
      ),
      child: child,
    );
  }
}
