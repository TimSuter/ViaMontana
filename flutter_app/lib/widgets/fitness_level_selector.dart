import 'package:flutter/material.dart';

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
                'Fitness level',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                '${widget.value.label} · ${widget.value.paceHint}',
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
            label: '${widget.value.label} (${widget.value.paceHint})',
            semanticFormatterCallback: (raw) {
              final level = FitnessLevel.fromLevel(raw.round());
              return '${level.label}, ${level.paceHint}';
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
                  'Leisurely',
                  style: captionStyle,
                  textAlign: TextAlign.left,
                ),
              ),
              Expanded(
                child: Text(
                  'Standard',
                  style: captionStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              Expanded(
                child: Text(
                  'Fast',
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
