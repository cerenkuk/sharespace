import 'package:flutter/material.dart';

class PasswordInput extends StatefulWidget {
  const PasswordInput(
      {required this.controller,
      required this.label,
      this.helper,
      this.onSubmitted,
      this.enabled = true,
      super.key});
  final TextEditingController controller;
  final String label;
  final String? helper;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  @override
  State<PasswordInput> createState() => _PasswordInputState();
}

class _PasswordInputState extends State<PasswordInput> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => TextField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: _hidden,
      enableSuggestions: false,
      autocorrect: false,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helper,
          helperMaxLines: 4,
          prefixIcon: const Icon(Icons.lock_outline),
          suffixIcon: IconButton(
              tooltip: _hidden ? 'Şifreyi göster' : 'Şifreyi gizle',
              onPressed: widget.enabled
                  ? () => setState(() => _hidden = !_hidden)
                  : null,
              icon: Icon(_hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined))));
}
