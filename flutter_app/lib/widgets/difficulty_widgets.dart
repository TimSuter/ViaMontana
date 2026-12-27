import 'package:flutter/material.dart';

import '../models/models.dart';

/// Official Swiss trail blaze swatch:
/// - Wanderweg (T1): solid yellow
/// - Bergwanderweg (T2–T3): red-white-red
/// - Alpinwanderweg (T4–T6): blue-white-blue
class TrailSignageMarker extends StatelessWidget {
  const TrailSignageMarker({
    super.key,
    required this.category,
    this.width = 16,
    this.height = 10,
  });

  final String category;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (category == 'Wanderweg') {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFF2C94C),
          borderRadius: BorderRadius.circular(2.5),
          border: Border.all(
            color: const Color(0xFFB38B00).withValues(alpha: 0.6),
            width: 0.8,
          ),
        ),
      );
    }

    if (category == 'Bergwanderweg' || category == 'Alpinwanderweg') {
      final stripeColor = category == 'Alpinwanderweg'
          ? const Color(0xFF1565C0)
          : const Color(0xFFC62828);
      return ClipRRect(
        borderRadius: BorderRadius.circular(2.5),
        child: Container(
          width: width,
          height: height,
          decoration: BoxDecoration(
            border: Border.all(
              color: stripeColor.withValues(alpha: 0.55),
              width: 0.6,
            ),
            borderRadius: BorderRadius.circular(2.5),
          ),
          child: Row(
            children: [
              Expanded(child: Container(color: stripeColor)),
              Expanded(child: Container(color: Colors.white)),
              Expanded(child: Container(color: stripeColor)),
            ],
          ),
        ),
      );
    }

    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: scheme.outlineVariant,
        borderRadius: BorderRadius.circular(2.5),
      ),
    );
  }
}

/// Compact Swiss trail-color difficulty badge with optional unverified cue.
class DifficultyBadge extends StatelessWidget {
  const DifficultyBadge({
    super.key,
    required this.category,
    this.difficultyStatus,
    this.compact = false,
  });

  final String category;
  final String? difficultyStatus;
  final bool compact;

  String get _label => switch (category) {
        'Wanderweg' => 'Wanderweg (T1)',
        'Bergwanderweg' => 'Bergwanderweg (T2–T3)',
        'Alpinwanderweg' => 'Alpinwanderweg (T4–T6)',
        _ => 'Unknown difficulty',
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isAlpine = isAlpinwanderweg(category);
    final unverified =
        difficultyStatus != null && isUnverifiedDifficulty(difficultyStatus!);

    final Color bgColor;
    final Color fgColor;
    final Color borderColor;

    if (isAlpine) {
      bgColor = isDark
          ? const Color(0xFF0D2B4F)
          : const Color(0xFFE3F0FF);
      fgColor = isDark
          ? const Color(0xFF90CAF9)
          : const Color(0xFF0D47A1);
      borderColor = isDark
          ? const Color(0xFF42A5F5).withValues(alpha: 0.55)
          : const Color(0xFF1565C0).withValues(alpha: 0.45);
    } else if (category == 'Bergwanderweg') {
      bgColor = isDark
          ? const Color(0xFF3E1818)
          : const Color(0xFFFDECEC);
      fgColor = isDark
          ? const Color(0xFFEF9A9A)
          : const Color(0xFF8E1B1B);
      borderColor = const Color(0xFFC62828).withValues(alpha: 0.35);
    } else if (category == 'Wanderweg') {
      bgColor = isDark
          ? const Color(0xFF3B3008)
          : const Color(0xFFFFF8DC);
      fgColor = isDark
          ? const Color(0xFFFFE082)
          : const Color(0xFF6B5200);
      borderColor = const Color(0xFFB38B00).withValues(alpha: 0.35);
    } else {
      bgColor = scheme.surfaceContainerHighest;
      fgColor = scheme.onSurfaceVariant;
      borderColor = scheme.outlineVariant;
    }

    final badge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TrailSignageMarker(
            category: category,
            width: compact ? 13 : 15,
            height: compact ? 8 : 9,
          ),
          const SizedBox(width: 6),
          if (isAlpine) ...[
            Icon(
              Icons.warning_amber_rounded,
              size: compact ? 12 : 14,
              color: fgColor,
            ),
            const SizedBox(width: 3),
          ],
          Flexible(
            child: Text(
              unverified && category != 'unknown'
                  ? '$_label · Unverified'
                  : _label,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: fgColor,
                fontWeight: isAlpine ? FontWeight.w700 : FontWeight.w600,
                fontSize: compact ? 10.5 : 11.5,
              ),
            ),
          ),
        ],
      ),
    );

    if (unverified) {
      return Tooltip(
        message: difficultyStatus == 'partial'
            ? 'Some trail segments on this route lack official swisstopo classification.'
            : 'Trail difficulty is not classified in the swisstopo dataset.',
        child: badge,
      );
    }
    return badge;
  }
}

/// Non-blocking inline warning shown whenever a trip or itinerary contains
/// an Alpinwanderweg (T4–T6) leg.
class AlpineWarningBanner extends StatelessWidget {
  const AlpineWarningBanner({
    super.key,
    this.compact = false,
  });

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bgColor =
        isDark ? const Color(0xFF0D2B4F) : const Color(0xFFEAF3FF);
    final borderColor = isDark
        ? const Color(0xFF42A5F5).withValues(alpha: 0.6)
        : const Color(0xFF1565C0).withValues(alpha: 0.45);
    final fgColor =
        isDark ? const Color(0xFFBBDEFB) : const Color(0xFF0D3B7A);

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 8 : 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.warning_amber_rounded,
            size: compact ? 16 : 18,
            color: fgColor,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Includes Alpinwanderweg (T4–T6). Check the official hut route '
              'descriptions, current alpine conditions, and required gear before going.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: fgColor,
                fontSize: compact ? 11.5 : 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One-time confirmation dialog shown before enabling Alpinwanderweg (T4–T6).
Future<bool> showAlpineDisclaimerDialog(BuildContext context) async {
  final scheme = Theme.of(context).colorScheme;
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        icon: const Icon(
          Icons.warning_amber_rounded,
          color: Color(0xFF1565C0),
          size: 32,
        ),
        title: const Text('Enable Alpinwanderweg (T4–T6)?'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Swiss hiking trails follow the SAC scale:\n'
                '• Wanderweg (T1): yellow hiking trails\n'
                '• Bergwanderweg (T2–T3): red-white-red mountain trails\n'
                '• Alpinwanderweg (T4–T6): blue-white-blue alpine routes',
              ),
              const SizedBox(height: 12),
              Text(
                'Swisstopo data groups T4 to T6 together and cannot distinguish '
                'T4 from T6. Alpinwanderweg routes may involve exposed, pathless, '
                'scrambling, or glaciated terrain requiring alpine experience and '
                'specialized gear.',
                style: TextStyle(color: scheme.onSurface),
              ),
              const SizedBox(height: 12),
              const Text(
                'Before considering any Alpinwanderweg route, always check the '
                'official route descriptions for the huts and current alpine conditions.',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('I understand, enable'),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
