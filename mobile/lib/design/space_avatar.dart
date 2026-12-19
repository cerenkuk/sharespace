import 'package:flutter/material.dart';

/// Keeps the same square image bounds in navigation, profile and editing views.
class SpaceAvatar extends StatelessWidget {
  const SpaceAvatar({super.key, required this.url, this.radius = 44});
  final String? url;
  final double radius;
  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: radius * 2,
      child: ClipOval(
          child: ColoredBox(
              color: Theme.of(context).colorScheme.primaryContainer,
              child: url == null || url!.isEmpty
                  ? Icon(Icons.person_outline, size: radius)
                  : Image.network(url!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, error, stack) =>
                          Icon(Icons.person_outline, size: radius)))));
}
