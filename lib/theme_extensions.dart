import 'package:flutter/material.dart';

extension ThemeDataExtensions on ThemeData {
  Color get selectedRowColor => colorScheme.onPrimary;

  /// For links and small icons set straight on the page. In dark mode the
  /// primary colour is a button background, too dark to read as text.
  Color get linkColor => brightness == Brightness.dark
      ? colorScheme.tertiary
      : colorScheme.primary;
}
