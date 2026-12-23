import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// White rounded card with a hairline border, used across the app. It is a
/// real [Material] surface so ink splashes of the tiles inside stay visible.
class IosCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const IosCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });

  static final _shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(16),
    side: const BorderSide(color: AppColors.line),
  );

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return SizedBox(
      width: double.infinity,
      child: Material(
        color: AppColors.card,
        shape: _shape,
        clipBehavior: Clip.antiAlias,
        child: onTap == null ? content : InkWell(onTap: onTap, child: content),
      ),
    );
  }
}
