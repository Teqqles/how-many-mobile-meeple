import 'package:flutter/material.dart';

/// Outlined in the text colour: the theme's own is too dim on dark pages.
ButtonStyle plainButton(BuildContext context, {EdgeInsetsGeometry? padding}) =>
    OutlinedButton.styleFrom(
      foregroundColor: Theme.of(context).colorScheme.onSurface,
      padding: padding,
    );
