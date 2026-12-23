import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Keeps image workspaces usable when large text or landscape leaves little
/// height. The child still receives finite height for its Expanded image area.
class ScrollableViewport extends StatelessWidget {
  const ScrollableViewport(
      {required this.child, this.minHeight = 520, super.key});
  final Widget child;
  final double minHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
          child: SizedBox(
              width: box.maxWidth,
              height: math.max(box.maxHeight,
                  minHeight * MediaQuery.textScalerOf(context).scale(1)),
              child: child)));
}
