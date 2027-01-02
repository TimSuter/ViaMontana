import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_extensions.dart';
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final isDark = theme.brightness == Brightness.dark;
    final isAlpine = isAlpinwanderweg(category);
    final unverified =
        difficultyStatus != null && isUnverifiedDifficulty(difficultyStatus!);
    final label = l10n.difficultyLabelWithSac(category);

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
                  ? '$label · ${l10n.difficultyUnverified}'
                  : label,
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
            ? l10n.difficultyPartialTooltip
            : l10n.difficultyUnknownTooltip,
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
    final l10n = AppLocalizations.of(context)!;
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
              l10n.alpineWarningBanner,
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

/// Result returned by [showAlpineSelectionWarningDialog].
class AlpineWarningDialogResult {
  const AlpineWarningDialogResult({
    required this.confirmed,
    required this.dontShowAgain,
  });

  final bool confirmed;
  final bool dontShowAgain;
}

/// Confirmation dialog shown when a user selects an Alpinwanderweg (T4–T6)
/// route or itinerary, with an optional "Don't show again" toggle.
Future<AlpineWarningDialogResult> showAlpineSelectionWarningDialog(
  BuildContext context,
) async {
  final scheme = Theme.of(context).colorScheme;
  final l10n = AppLocalizations.of(context)!;
  var dontShowAgain = false;
  final result = await showDialog<AlpineWarningDialogResult>(
    context: context,
    builder: (dialogContext) {
      return StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            icon: const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFF1565C0),
              size: 32,
            ),
            title: Text(l10n.alpineWarningTitle),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.alpineWarningSacIntro),
                  const SizedBox(height: 12),
                  Text(
                    l10n.alpineWarningSwisstopoNote,
                    style: TextStyle(color: scheme.onSurface),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.alpineWarningAdvice,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: dontShowAgain,
                    onChanged: (value) {
                      setDialogState(() => dontShowAgain = value ?? false);
                    },
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(l10n.alpineWarningDontShowAgain),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(
                  const AlpineWarningDialogResult(
                    confirmed: false,
                    dontShowAgain: false,
                  ),
                ),
                child: Text(l10n.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(
                  AlpineWarningDialogResult(
                    confirmed: true,
                    dontShowAgain: dontShowAgain,
                  ),
                ),
                child: Text(l10n.alpineWarningConfirm),
              ),
            ],
          );
        },
      );
    },
  );
  return result ??
      const AlpineWarningDialogResult(
        confirmed: false,
        dontShowAgain: false,
      );
}
