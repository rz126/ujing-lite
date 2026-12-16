import 'package:flutter/widgets.dart';

/// A restrained, non-Material page transition: fade + a short upward drift.
class AwPageRoute<T> extends PageRoute<T> {
  final WidgetBuilder builder;
  final Duration duration;

  AwPageRoute({required this.builder, this.duration = const Duration(milliseconds: 360)});

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => duration;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation) {
    return builder(context);
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0.045, 0), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }
}

Future<T?> pushPage<T>(BuildContext context, WidgetBuilder builder) {
  return Navigator.of(context, rootNavigator: false).push<T>(AwPageRoute<T>(builder: builder));
}
