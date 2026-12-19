import 'package:flutter/material.dart';

/// Field pairs stack when there is insufficient room for readable labels.
class ResponsiveFormRow extends StatelessWidget {
  const ResponsiveFormRow({required this.children, super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final fields = children.whereType<Expanded>().map((e) => e.child).toList();
    return LayoutBuilder(builder: (context, box) {
      if (box.maxWidth < 440 ||
          MediaQuery.textScalerOf(context).scale(1) > 1.2) {
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < fields.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                fields[i],
              ]
            ]);
      }
      return Row(children: children);
    });
  }
}
