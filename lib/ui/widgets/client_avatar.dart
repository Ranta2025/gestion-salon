import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

/// Circle with the initial of a client's name.
class ClientAvatar extends StatelessWidget {
  final String name;
  final double radius;

  const ClientAvatar({super.key, required this.name, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().characters.firstOrNull ?? '?';
    return CircleAvatar(
      radius: radius,
      backgroundColor: context.colors.accent,
      child: Text(
        initial.toUpperCase(),
        style: TextStyle(
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w700,
          color: context.colors.accentDeep,
        ),
      ),
    );
  }
}
