import 'package:flutter/material.dart';

class AppColors {
  AppColors._();

  // ==================================================
  // PRIMARY BRAND
  // ==================================================
  static const Color primary = Color(0xFF0B5B3D);
  static const Color accent = Color(0xFFD4AF37);

  // ==================================================
  // LIGHT BACKGROUND SYSTEM
  // ==================================================
  static const Color background = Color(0xFFF8FAFC);

  // Surface hierarchy
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFF1F5F9);

  // Cards
  static const Color card = Color(0xFFFFFFFF);

  // ==================================================
  // TEXT COLORS
  // ==================================================
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF52657C);
  static const Color textMuted = Color(0xFF5F6F84);

  // ==================================================
  // FINANCE SEMANTIC COLORS
  // ==================================================
  static const Color income = Color(0xFF15803D);
  static const Color expense = Color(0xFFDC2626);
  static const Color warning = Color(0xFFF59E0B);
  static const Color info = Color(0xFF3B82F6);

  // Alias
  static const Color success = income;
  static const Color error = expense;
}
