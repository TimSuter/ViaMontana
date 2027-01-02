import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../l10n/l10n_extensions.dart';
import '../models/models.dart';

/// Discrete 5-stop Material Design 3 slider for selecting hiking fitness level.
class FitnessLevelSelector extends StatefulWidget {
  const FitnessLevelSelector({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final FitnessLevel value;
  final ValueChanged<FitnessLevel> onChanged;
  final ValueChanged<FitnessLevel> onChangeEnd;

  @override
  State<FitnessLevelSelector> createState() => _FitnessLevelSelectorState();
}

class _FitnessLevelSelectorState extends State<FitnessLevelSelector> {
  bool _isDragging = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final captionStyle = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 2,
            children: [
              Text(
                l10n.fitnessLevelLabel,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${l10n.fitnessLabel(widget.value)} · ${l10n.fitnessPaceHint(widget.value)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
          ),
          child: Slider(
            value: widget.value.level.toDouble(),
            min: 1,
            max: 5,
            divisions: 4,
            label:
                '${l10n.fitnessLabel(widget.value)} (${l10n.fitnessPaceHint(widget.value)})',
            semanticFormatterCallback: (raw) {
              final level = FitnessLevel.fromLevel(raw.round());
              return '${l10n.fitnessLabel(level)}, ${l10n.fitnessPaceHint(level)}';
            },
            onChangeStart: (_) => _isDragging = true,
            onChanged: (raw) {
              final next = FitnessLevel.fromLevel(raw.round());
              widget.onChanged(next);
              if (!_isDragging) {
                widget.onChangeEnd(next);
              }
            },
            onChangeEnd: (raw) {
              _isDragging = false;
              widget.onChangeEnd(FitnessLevel.fromLevel(raw.round()));
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.fitnessLeisurely,
                  style: captionStyle,
                  textAlign: TextAlign.left,
                ),
              ),
              Expanded(
                child: Text(
                  l10n.fitnessStandard,
                  style: captionStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Text(
                  l10n.fitnessFast,
                  style: captionStyle,
                  textAlign: TextAlign.right,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
