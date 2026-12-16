import 'package:flutter/widgets.dart';

import '../core/palette.dart';
import '../core/squircle.dart';
import 'common.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pal = context.pal;
    return ColoredBox(
      color: pal.bg,
      child: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const BrandMark(size: 64),
              const SizedBox(height: Sp.xl),
              Text('净洗', style: AppText.h1(pal.text, size: 26)),
              const SizedBox(height: 6),
              Text('扫码洗衣，简单一点', style: AppText.small(pal.textSecondary, size: 13)),
              const SizedBox(height: Sp.xxxl),
              SSpinner(color: pal.textTertiary, size: 18, stroke: 1.8),
            ],
          ),
        ),
      ),
    );
  }
}
