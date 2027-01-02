import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

enum HutMarkerState {
  defaultHut,
  hasAccess,
  candidate,
  inTrip,
  active,
}

class HutMarkerWidget extends StatelessWidget {
  const HutMarkerWidget({
    super.key,
    required this.name,
    required this.state,
    required this.onTap,
    this.badgeNumber,
    this.accentColor,
    this.isAlpine = false,
  });

  final String name;
  final HutMarkerState state;
  final VoidCallback onTap;
  final int? badgeNumber;
  final Color? accentColor;
  final bool isAlpine;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isHighlighted = state == HutMarkerState.active ||
        state == HutMarkerState.inTrip ||
        state == HutMarkerState.candidate;

    final (Color bg, Color fg, Color border, double size, double iconSize) =
        switch (state) {
      HutMarkerState.active => (
          scheme.primary,
          scheme.onPrimary,
          scheme.surface,
          36.0,
          20.0,
        ),
      HutMarkerState.inTrip => (
          const Color(0xFF174C3A),
          Colors.white,
          Colors.white,
          32.0,
          18.0,
        ),
      HutMarkerState.candidate => (
          accentColor ?? scheme.secondaryContainer,
          accentColor != null ? Colors.white : scheme.onSecondaryContainer,
          Colors.white,
          30.0,
          17.0,
        ),
      HutMarkerState.hasAccess => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          scheme.primary.withValues(alpha: 0.7),
          22.0,
          13.0,
        ),
      HutMarkerState.defaultHut => (
          scheme.surface.withValues(alpha: 0.9),
          scheme.onSurfaceVariant,
          scheme.outline,
          18.0,
          11.0,
        ),
    };

    // Keep non-highlighted markers ultra-lightweight (no BoxShadow or Tooltip)
    // so panning across 500+ huts stays smooth on Flutter Web.
    final hutBadge = DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.30),
        border: Border.all(
          color: border,
          width: isHighlighted ? 2.0 : 1.0,
        ),
        boxShadow: isHighlighted
            ? [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: state == HutMarkerState.active ? 0.28 : 0.18,
                  ),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ]
            : null,
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(
          Icons.cabin_rounded,
          size: iconSize,
          color: fg,
        ),
      ),
    );

    if (!isHighlighted) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(child: hutBadge),
      );
    }

    return Tooltip(
      message: name,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            hutBadge,
            if (badgeNumber != null)
              Positioned(
                top: -5,
                right: -5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.onSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    child: Text(
                      '$badgeNumber',
                      style: TextStyle(
                        color: scheme.surface,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              )
            else if (state == HutMarkerState.candidate && isAlpine)
              Positioned(
                top: -5,
                right: -5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF1565C0),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                  child: const SizedBox(
                    width: 16,
                    height: 16,
                    child: Icon(
                      Icons.warning_amber_rounded,
                      size: 11,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class PtStopMarkerWidget extends StatelessWidget {
  const PtStopMarkerWidget({
    super.key,
    required this.name,
    this.color = const Color(0xFF174C3A),
  });

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: l10n.ptStopTooltip(name),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: const SizedBox(
          width: 28,
          height: 28,
          child: Icon(
            Icons.directions_transit_rounded,
            size: 16,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
