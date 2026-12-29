import 'package:flutter/material.dart';

/// Design tokens for pmtopen (Material 3 + subtle iOS/Cupertino finish).
class AppTokens {
  AppTokens._();

  // Dark mode base palette
  static const Color darkBg = Color(0xFF0B0F17);
  static const Color darkSurface = Color(0xFF111622);
  static const Color darkSurfaceElevated = Color(0xFF161D2C);

  // Light mode base palette
  static const Color lightBg = Color(0xFFF2F4F8);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurfaceElevated = Color(0xFFF8FAFC);

  // Primary indigo/violet accent
  static const Color accentIndigo = Color(0xFF6366F1);
  static const Color accentIndigoBright = Color(0xFF818CF8);

  // Semantic colors
  static const Color semanticGreen = Color(0xFF22C55E);
  static const Color semanticAmber = Color(0xFFF59E0B);
  static const Color semanticRed = Color(0xFFEF4444);
  static const Color semanticCyan = Color(0xFF06B6D4);

  // Radii
  static const double radiusSm = 10;
  static const double radiusMd = 12;
  static const double radiusLg = 14;

  static Color bg(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkBg : lightBg;

  static Color surface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : lightSurface;

  static Color surfaceElevated(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurfaceElevated
          : lightSurfaceElevated;

  static Color hairline(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.08)
          : Colors.black.withValues(alpha: 0.08);

  static Color accent(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? accentIndigoBright
          : accentIndigo;

  static TextStyle monoStyle(
    BuildContext context, {
    double fontSize = 12.5,
    FontWeight fontWeight = FontWeight.w500,
    Color? color,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontFeatures: const [FontFeature.tabularFigures()],
      color: color ?? Theme.of(context).colorScheme.onSurface,
    );
  }
}

/// Responsive layout breakpoints.
enum ExplorerBreakpoint {
  compact, // < 600 dp
  medium, // 600 - 1023 dp
  expanded, // >= 1024 dp
}

ExplorerBreakpoint breakpointForWidth(double width) {
  if (width < 600) return ExplorerBreakpoint.compact;
  if (width < 1024) return ExplorerBreakpoint.medium;
  return ExplorerBreakpoint.expanded;
}
