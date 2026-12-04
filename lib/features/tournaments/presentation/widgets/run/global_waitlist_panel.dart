import 'package:flutter/material.dart';

import '../../../../../app/app_theme.dart';
import '../../../application/tournament_director_snapshot.dart';
import '../../../domain/engines/board_scheduling_engine.dart';
import '../../../domain/tournament_models.dart';

/// Shared presentation of the tournament-wide waiting list.
///
/// The same widget is used by the tournament director and by the standalone
/// second monitor, so both views always show the same upcoming matches in the
/// same order.
class GlobalWaitlistPanel extends StatelessWidget {
  const GlobalWaitlistPanel({
    super.key,
    required this.snapshot,
    this.onFixedCountChanged,
    this.dense = false,
  });

  final TournamentDirectorSnapshot snapshot;
  final ValueChanged<int>? onFixedCountChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final plan = snapshot.globalWaitlist;
    final theme = Theme.of(context);
    final accent = appAccentColor(context);
    final surface = theme.colorScheme.surfaceContainerHighest;
    final readableText = theme.colorScheme.onSurface;
    final spacing = dense ? 6.0 : 10.0;

    return Semantics(
      label: 'Gemeinsame Warteliste',
      child: Container(
        key: const ValueKey('global-waitlist-panel'),
        padding: EdgeInsets.all(dense ? 10 : 14),
        decoration: BoxDecoration(
          color: surface.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.list_alt, color: accent),
                    const SizedBox(width: 8),
                    Text(
                      'Gemeinsame Warteliste',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: readableText,
                      ),
                    ),
                  ],
                ),
                if (onFixedCountChanged != null)
                  SizedBox(
                    width: 190,
                    child: DropdownButtonFormField<int>(
                      key: ValueKey(
                        'global-waitlist-panel-fixed-count-${plan.fixedCount}',
                      ),
                      initialValue: plan.fixedCount,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Fixierte Begegnungen',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (var count = 1; count <= 12; count++)
                          DropdownMenuItem(
                            value: count,
                            child: Text('$count Begegnungen'),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) onFixedCountChanged!(value);
                      },
                    ),
                  ),
              ],
            ),
            SizedBox(height: spacing),
            Text(
              'Die nächste Begegnung startet an einem freien Board.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: readableText.withValues(alpha: 0.82),
              ),
            ),
            if ([
              ...plan.fixed,
              ...plan.dynamic,
              ...plan.skipped,
            ].any(plan.isSkipped))
              Padding(
                padding: EdgeInsets.only(top: spacing / 2),
                child: Text(
                  'Einige Begegnungen sind vorläufig übersprungen, weil ihre Spieler noch spielen.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: readableText.withValues(alpha: 0.82),
                  ),
                ),
              ),
            SizedBox(height: spacing),
            if (plan.fixed.isEmpty && plan.dynamic.isEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: spacing),
                child: Text(
                  'Derzeit sind keine spielbaren Begegnungen verfügbar.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              for (
                var index = 0;
                index < plan.fixed.length + plan.dynamic.length;
                index++
              )
                _MatchRow(
                  key: ValueKey('global-waitlist-entry-$index'),
                  number: index + 1,
                  entry: index < plan.fixed.length
                      ? plan.fixed[index]
                      : plan.dynamic[index - plan.fixed.length],
                  fixed: index < plan.fixed.length,
                  showFixedIndicator: true,
                  skipped: plan.isSkipped(
                    index < plan.fixed.length
                        ? plan.fixed[index]
                        : plan.dynamic[index - plan.fixed.length],
                  ),
                  dense: dense,
                ),
          ],
        ),
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({
    super.key,
    required this.number,
    required this.entry,
    required this.fixed,
    required this.showFixedIndicator,
    required this.skipped,
    required this.dense,
  });

  final int number;
  final PlayEntry entry;
  final bool fixed;
  final bool showFixedIndicator;
  final bool skipped;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final GroupMatch match = entry.match;
    final group = _groupShortLabel(entry.groupKey);
    final isFixed = fixed && showFixedIndicator;
    return Padding(
      padding: EdgeInsets.only(top: dense ? 3 : 4),
      child: Row(
        children: [
          Container(
            width: dense ? 24 : 28,
            height: dense ? 24 : 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isFixed
                  ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
                  : theme.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.65,
                    ),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$number',
              style: theme.textTheme.labelMedium?.copyWith(
                color: isFixed
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          SizedBox(width: dense ? 6 : 8),
          Expanded(
            child: Text(
              match.participantShortLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: isFixed ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          if (group.isNotEmpty) ...[
            const SizedBox(width: 6),
            Text(
              '· $group',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
          if (skipped)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text(
                '· übersprungen',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (isFixed)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Icon(
                Icons.lock_outline,
                size: 14,
                color: theme.colorScheme.onSurface,
              ),
            ),
        ],
      ),
    );
  }

  String _groupShortLabel(String? key) {
    if (key == null || key.isEmpty) return '';
    final separator = key.indexOf(':');
    var name = separator >= 0 ? key.substring(separator + 1) : key;
    name = name.replaceFirst(RegExp(r'^Gruppe\s+'), '');
    return name;
  }
}
