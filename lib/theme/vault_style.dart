import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/gestures.dart' show PointerEvent, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import '../archive/archive_models.dart';

const vaultEmojiFamily = 'ChatVault Emoji';
const double vaultCornerRadius = 16;
const _roundedPanel = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(vaultCornerRadius)),
);

InputDecoration vaultSearchDecoration(
  BuildContext context, {
  required String hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
}) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final shape = OutlineInputBorder(
    borderRadius: const BorderRadius.all(Radius.circular(999)),
    borderSide: theme.brightness == Brightness.light
        ? BorderSide(color: scheme.outline)
        : BorderSide.none,
  );
  return InputDecoration(
    hintText: hint,
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    isDense: true,
    constraints: const BoxConstraints(minHeight: 48),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    border: shape,
    enabledBorder: shape,
    focusedBorder: shape.copyWith(
      borderSide: BorderSide(color: scheme.primary, width: 1.5),
    ),
  );
}

ThemeData vaultTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final canvas = dark ? const Color(0xff0d0f10) : const Color(0xfff4f0e7);
  final surface = dark ? const Color(0xff17191b) : const Color(0xfffffcf7);
  final text = dark ? const Color(0xffeee8df) : const Color(0xff242723);
  final accent = dark ? const Color(0xffb8ff3b) : const Color(0xff325c19);
  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness)
      .copyWith(
        surface: surface,
        onSurface: text,
        onSurfaceVariant: dark
            ? const Color(0xffbbb5ac)
            : const Color(0xff505449),
        primary: accent,
        onPrimary: dark ? canvas : Colors.white,
        outline: dark ? null : const Color(0xff74776b),
        primaryContainer: dark
            ? const Color(0xff263819)
            : const Color(0xffd8eaca),
        onPrimaryContainer: dark ? accent : const Color(0xff234218),
      );
  return ThemeData(
    colorScheme: scheme,
    fontFamily: kIsWeb ? 'Roboto' : null,
    fontFamilyFallback: kIsWeb ? const [vaultEmojiFamily] : null,
    scaffoldBackgroundColor: canvas,
    appBarTheme: AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: text,
      scrolledUnderElevation: 0,
    ),
    dividerTheme: DividerThemeData(color: text.withValues(alpha: .12)),
    cardTheme: const CardThemeData(shape: _roundedPanel),
    dialogTheme: const DialogThemeData(shape: _roundedPanel),
    bottomSheetTheme: const BottomSheetThemeData(shape: _roundedPanel),
    navigationRailTheme: dark ? null : NavigationRailThemeData(
      indicatorColor: scheme.primary,
      selectedIconTheme: IconThemeData(color: scheme.onPrimary),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(vaultCornerRadius)),
      ),
    ),
  );
}

class VaultPressFeedback extends StatefulWidget {
  const VaultPressFeedback({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<VaultPressFeedback> createState() => _VaultPressFeedbackState();
}

class _VaultPressFeedbackState extends State<VaultPressFeedback> {
  int? pointer;

  void release(PointerEvent event) {
    if (pointer == event.pointer) setState(() => pointer = null);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final enabled = widget.enabled && !reducedMotion;
    return Listener(
      onPointerDown: enabled ? (event) {
        if (pointer == null && (event.buttons & kPrimaryButton) != 0) {
          setState(() => pointer = event.pointer);
        }
      } : null,
      onPointerUp: release,
      onPointerCancel: release,
      child: AnimatedScale(
        scale: enabled && pointer != null ? .97 : 1,
        duration: reducedMotion ? Duration.zero : const Duration(milliseconds: 120),
        curve: const Cubic(.23, 1, .32, 1),
        child: widget.child,
      ),
    );
  }
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.radius = vaultCornerRadius,
    this.padding = const EdgeInsets.all(12),
    this.tintOpacity,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final double? tintOpacity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final solid = MediaQuery.highContrastOf(context);
    final light = theme.brightness == Brightness.light;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        enabled: !solid,
        filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                scheme.surface.withValues(alpha: solid ? 1 : (light ? .96 : tintOpacity ?? .96)),
                scheme.surface.withValues(alpha: solid ? 1 : (light ? .90 : tintOpacity ?? .78)),
              ],
            ),
            border: Border.all(color: scheme.onSurface.withValues(alpha: .16)),
            borderRadius: BorderRadius.circular(radius),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class ChatAvatar extends StatelessWidget {
  const ChatAvatar(this.chat, {super.key, this.radius = 20});

  final PreviewChat chat;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final background = switch (chat.avatar) {
      'family' => const Color(0xff543d2e),
      'trip' => const Color(0xff425644),
      'uni' => const Color(0xff324858),
      'dad' => const Color(0xff58463c),
      _ => const Color(0xff343c36),
    };
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: radius,
        backgroundColor: background,
        foregroundImage: chat.picture == null ? null : MemoryImage(chat.picture!),
        foregroundColor: const Color(0xfff7f1e8),
        child: chat.initials.isEmpty
            ? const Icon(Icons.dark_mode_outlined, size: 20)
            : Text(chat.initials),
      ),
    );
  }
}
