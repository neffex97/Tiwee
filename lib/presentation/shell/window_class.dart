import 'package:flutter/widgets.dart';

/// Material 3 window-width size classes used to pick navigation chrome and
/// responsive layout density.
enum WindowClass { compact, medium, expanded }

/// Upper logical-width bound (exclusive) for [WindowClass.compact].
const double kCompactMaxWidth = 600;

/// Upper logical-width bound (exclusive) for [WindowClass.medium].
const double kMediumMaxWidth = 1024;

/// Maximum logical width for shell destination content on wide screens.
const double kContentMaxWidth = 1280;

/// Returns the [WindowClass] for a logical viewport [width].
WindowClass windowClassForWidth(double width) {
  if (width < kCompactMaxWidth) return WindowClass.compact;
  if (width < kMediumMaxWidth) return WindowClass.medium;
  return WindowClass.expanded;
}

/// Returns the [WindowClass] of the nearest [MediaQuery] above [context].
WindowClass windowClassOf(BuildContext context) {
  return windowClassForWidth(MediaQuery.sizeOf(context).width);
}
