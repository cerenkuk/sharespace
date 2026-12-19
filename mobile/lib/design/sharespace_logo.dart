import 'package:flutter/material.dart';

class ShareSpaceLogo extends StatelessWidget {
  const ShareSpaceLogo({this.width = 54, this.height = 36, super.key});
  final double width, height;
  @override
  Widget build(BuildContext context) => Semantics(
      label: 'ShareSpace logosu',
      image: true,
      child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image.asset('assets/branding/sharespace-logo.jpg',
              width: width,
              height: height,
              fit: BoxFit.contain,
              excludeFromSemantics: true)));
}
