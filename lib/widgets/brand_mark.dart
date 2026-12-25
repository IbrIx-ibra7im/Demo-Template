import 'package:flutter/material.dart';

import '../config/app_config.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 58, this.showWordmark = true});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .29),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppConfig.brandGradientStart,
            AppConfig.brandGradientEnd,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: AppConfig.brandShadowColor.withValues(alpha: .25),
            blurRadius: size * .3,
            offset: Offset(0, size * .08),
          ),
        ],
      ),
      child: Center(
        child: Text(
          AppConfig.appBadgeLetter,
          style: TextStyle(
            fontSize: size * .64,
            height: 1,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      ),
    );
    if (!showWordmark) return mark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 12),
        Text(
          AppConfig.appName,
          style: TextStyle(
            fontSize: size * .36,
            letterSpacing: 2.4,
            fontWeight: FontWeight.w800,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
