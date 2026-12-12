import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../design/design_system.dart';

/// Champ texte standardisé utilisant `subtleSurface` et les rayons du thème.
class AppTextField extends StatelessWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final String? labelText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final int maxLines;
  final int? minLines;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? textInputAction;

  const AppTextField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.labelText,
    this.prefixIcon,
    this.suffixIcon,
    this.maxLines = 1,
    this.minLines,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      maxLines: maxLines,
      minLines: minLines,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      textInputAction: textInputAction,
      style: context.text.bodyLarge?.copyWith(color: c.textPrimary),
      decoration: appInputDecoration(
        context,
        hintText: hintText,
        labelText: labelText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      ),
    );
  }
}

/// Variante validable de [AppTextField] pour les formulaires (`Form`).
class AppTextFormField extends StatelessWidget {
  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final String? labelText;
  final IconData? prefixIcon;
  final Widget? suffixIcon;
  final int? maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final TextAlign textAlign;
  final TextStyle? style;
  final bool showCounter;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;
  final bool obscureText;
  final bool enabled;
  final bool autofocus;

  const AppTextFormField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.labelText,
    this.prefixIcon,
    this.suffixIcon,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.textAlign = TextAlign.start,
    this.style,
    this.showCounter = true,
    this.onChanged,
    this.validator,
    this.obscureText = false,
    this.enabled = true,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      maxLines: obscureText ? 1 : maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      textAlign: textAlign,
      onChanged: onChanged,
      validator: validator,
      obscureText: obscureText,
      enabled: enabled,
      autofocus: autofocus,
      style: style ?? context.text.bodyLarge?.copyWith(color: c.textPrimary),
      cursorColor: c.primary,
      decoration: appInputDecoration(
        context,
        hintText: hintText,
        labelText: labelText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        counterText: showCounter ? null : '',
      ),
    );
  }
}

/// Décoration de champ unifiée : fond `subtleSurface`, rayons du thème,
/// contour neutre au repos et accent primaire au focus.
InputDecoration appInputDecoration(
  BuildContext context, {
  String? hintText,
  String? labelText,
  IconData? prefixIcon,
  Widget? suffixIcon,
  String? counterText,
}) {
  final c = context.colors;
  final radius = BorderRadius.circular(AppRadius.input);
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );

  return InputDecoration(
    filled: true,
    fillColor: c.subtleSurface,
    hintText: hintText,
    labelText: labelText,
    hintStyle: TextStyle(color: c.textSecondary),
    prefixIcon: prefixIcon != null
        ? Icon(prefixIcon, size: 20, color: c.primary)
        : null,
    suffixIcon: suffixIcon,
    counterText: counterText,
    counterStyle: context.text.bodySmall,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    border: border(c.border),
    enabledBorder: border(c.border),
    focusedBorder: border(c.primary, 1.6),
    errorBorder: border(c.error),
    focusedErrorBorder: border(c.error, 1.6),
  );
}
