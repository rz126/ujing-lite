import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'palette.dart';
import 'squircle.dart';
import 'toast.dart';

class ToastHost extends StatelessWidget {
  const ToastHost({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ToastData?>(
      valueListenable: appToast,
      builder: (context, data, _) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: EdgeInsets.fromLTRB(24, 0, 24, 104 + MediaQuery.viewPaddingOf(context).bottom * 0.2),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(anim),
                  child: child,
                ),
              ),
              child: data == null
                  ? const SizedBox(key: ValueKey('toast-empty'), width: 0, height: 0)
                  : ConstrainedBox(
                      key: ValueKey('toast-${data.serial}'),
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: SSurface(
                        radius: Rd.md,
                        color: context.pal.overlay,
                        borderColor: const Color(0x00000000),
                        elevation: 18,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              data.error ? LucideIcons.circleAlert : LucideIcons.circleCheck,
                              size: 17,
                              color: context.pal.onOverlay,
                            ),
                            const SizedBox(width: 9),
                            Flexible(
                              child: Text(
                                data.message,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                  color: context.pal.onOverlay,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}
