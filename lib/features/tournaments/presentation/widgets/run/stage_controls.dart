import '../../../../../shared/widgets/sport_section_navigation.dart';
import '../../../../../app/app_theme.dart';
import 'package:flutter/material.dart';

import '../../../domain/tournament_models.dart';

enum StageViewMode {
  dashboard,
  results,
  settings,
  director,
  overview,
  playOrder,
  orderOfPlay,
  players,
}

class StageProgressBar extends StatelessWidget {
  const StageProgressBar({
    super.key,
    required this.stages,
    required this.activeStageIndex,
    required this.completedStageIndexes,
    required this.onStageSelected,
  });

  final List<TournamentRunStage> stages;
  final int activeStageIndex;
  final Set<int> completedStageIndexes;
  final ValueChanged<int> onStageSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 840 ||
            MediaQuery.textScalerOf(context).scale(16) > 24) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SportSectionNavigation<int>(
              key: const ValueKey('stage-phase-switcher'),
              label: 'Phase',
              selected: activeStageIndex,
              onChanged: onStageSelected,
              sections: [
                for (var i = 0; i < stages.length; i++)
                  SportSection(
                    i,
                    '${i + 1}. ${stages[i].name}',
                    completedStageIndexes.contains(i)
                        ? Icons.check_circle_outline
                        : Icons.flag_outlined,
                  ),
              ],
            ),
          );
        }
        return Material(
          color: colorScheme.surface,
          child: SingleChildScrollView(
            key: const ValueKey('stage-phase-switcher'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                for (var index = 0; index < stages.length; index++) ...[
                  _StageProgressChip(
                    label: stages[index].name,
                    number: index + 1,
                    isActive: index == activeStageIndex,
                    isComplete: completedStageIndexes.contains(index),
                    onTap: () => onStageSelected(index),
                  ),
                  if (index < stages.length - 1)
                    Container(
                      width: 28,
                      height: 1,
                      color: colorScheme.outlineVariant,
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StageProgressChip extends StatelessWidget {
  const _StageProgressChip({
    required this.label,
    required this.number,
    required this.isActive,
    required this.isComplete,
    required this.onTap,
  });

  final String label;
  final int number;
  final bool isActive;
  final bool isComplete;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = appAccentColor(context);
    final backgroundColor = isActive
        ? colorScheme.primaryContainer
        : colorScheme.surface;
    final borderColor = isActive ? accent : colorScheme.outlineVariant;

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: backgroundColor,
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: isComplete
                  ? colorScheme.primary
                  : colorScheme.surface,
              child: Icon(
                isComplete ? Icons.check : Icons.flag_outlined,
                size: 15,
                color: isComplete ? colorScheme.onPrimary : accent,
              ),
            ),
            const SizedBox(width: 8),
            Text('$number. $label'),
          ],
        ),
      ),
    );
  }
}

class StageViewModeSwitch extends StatelessWidget {
  const StageViewModeSwitch({
    super.key,
    required this.selectedMode,
    required this.onModeChanged,
    this.canLead = true,
    this.directorModeEnabled = false,
  });

  final StageViewMode selectedMode;
  final ValueChanged<StageViewMode> onModeChanged;
  final bool canLead;
  final bool directorModeEnabled;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
    child: SportSectionNavigation<StageViewMode>(
      label: 'Turnieransicht',
      selected: selectedMode,
      onChanged: onModeChanged,
      sections: [
        if (canLead)
          const SportSection(
            StageViewMode.dashboard,
            'Übersicht',
            Icons.dashboard_outlined,
          ),
        if (canLead && directorModeEnabled)
          const SportSection(
            StageViewMode.director,
            'Leitung',
            Icons.sports_score_rounded,
          ),
        const SportSection(
          StageViewMode.results,
          'Partien & Ergebnisse',
          Icons.sports_score_outlined,
        ),
        if (canLead)
          const SportSection(
            StageViewMode.settings,
            'Einstellungen',
            Icons.tune_outlined,
          ),
      ],
    ),
  );
}

enum _TournamentStageAction {
  undoLastMatch,
  resetStage,
  finishStageEarly,
  completeStage,
  previewNextStage,
  reopenPreviousStage,
}

class TournamentStageActionsMenu extends StatelessWidget {
  const TournamentStageActionsMenu({
    super.key,
    this.onUndoLastMatch,
    this.canUndoLastMatch = false,
    this.onResetStage,
    this.canResetStage = false,
    this.onFinishStageEarly,
    this.canFinishStageEarly = false,
    this.onCompleteStage,
    this.canCompleteStage = false,
    this.onPreviewNextStage,
    this.onReopenPreviousStage,
    this.canReopenPreviousStage = false,
  });

  final VoidCallback? onUndoLastMatch;
  final bool canUndoLastMatch;
  final VoidCallback? onResetStage;
  final bool canResetStage;
  final VoidCallback? onFinishStageEarly;
  final bool canFinishStageEarly;
  final VoidCallback? onCompleteStage;
  final bool canCompleteStage;
  final VoidCallback? onPreviewNextStage;
  final VoidCallback? onReopenPreviousStage;
  final bool canReopenPreviousStage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final filledStyle = FilledButtonTheme.of(context).style;
    final background =
        filledStyle?.backgroundColor?.resolve(const {}) ??
        colorScheme.secondaryContainer;
    final foreground =
        filledStyle?.foregroundColor?.resolve(const {}) ??
        colorScheme.onSecondaryContainer;

    return PopupMenuButton<_TournamentStageAction>(
      key: const ValueKey('tournament-stage-actions-menu'),
      tooltip: 'Phasenaktionen',
      onSelected: (action) {
        switch (action) {
          case _TournamentStageAction.undoLastMatch:
            onUndoLastMatch?.call();
          case _TournamentStageAction.resetStage:
            onResetStage?.call();
          case _TournamentStageAction.finishStageEarly:
            onFinishStageEarly?.call();
          case _TournamentStageAction.completeStage:
            onCompleteStage?.call();
          case _TournamentStageAction.previewNextStage:
            onPreviewNextStage?.call();
          case _TournamentStageAction.reopenPreviousStage:
            onReopenPreviousStage?.call();
        }
      },
      itemBuilder: (context) => [
        _item(
          _TournamentStageAction.undoLastMatch,
          'Letzte Partie rückgängig',
          Icons.undo,
          onUndoLastMatch != null && canUndoLastMatch,
        ),
        _item(
          _TournamentStageAction.resetStage,
          'Phase zurücksetzen',
          Icons.refresh,
          onResetStage != null && canResetStage,
        ),
        _item(
          _TournamentStageAction.finishStageEarly,
          'Phase vorzeitig beenden',
          Icons.block_outlined,
          onFinishStageEarly != null && canFinishStageEarly,
        ),
        _item(
          _TournamentStageAction.completeStage,
          'Phase abschließen',
          Icons.arrow_forward,
          onCompleteStage != null && canCompleteStage,
        ),
        _item(
          _TournamentStageAction.previewNextStage,
          'Vorschau nächste Phase',
          Icons.account_tree_outlined,
          onPreviewNextStage != null,
        ),
        if (onReopenPreviousStage != null)
          _item(
            _TournamentStageAction.reopenPreviousStage,
            'Vorherige Phase wieder öffnen',
            Icons.history,
            canReopenPreviousStage,
          ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.tune, color: foreground, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Phasenaktionen',
                softWrap: true,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more, color: foreground, size: 20),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<_TournamentStageAction> _item(
    _TournamentStageAction action,
    String label,
    IconData icon,
    bool enabled,
  ) => PopupMenuItem(
    value: action,
    enabled: enabled,
    child: Row(
      children: [
        Icon(icon, size: 18),
        const SizedBox(width: 12),
        Flexible(child: Text(label, softWrap: true)),
      ],
    ),
  );
}

class StageFooter extends StatelessWidget {
  const StageFooter({
    super.key,
    required this.canCompleteStage,
    required this.isLastStage,
    required this.isViewingActiveStage,
    required this.activeStageName,
    required this.onCompleteStage,
    required this.onFinishEarly,
    this.onReopenPreviousStage,
    this.canReopenPreviousStage = false,
    this.onResetCurrentStage,
    this.canResetCurrentStage = false,
  });

  final bool canCompleteStage;
  final bool isLastStage;
  final bool isViewingActiveStage;
  final String activeStageName;
  final VoidCallback onCompleteStage;
  final VoidCallback onFinishEarly;
  final VoidCallback? onReopenPreviousStage;
  final bool canReopenPreviousStage;
  final VoidCallback? onResetCurrentStage;
  final bool canResetCurrentStage;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              !isViewingActiveStage
                  ? 'Vorschau: Ergebnisse und Abschluss sind nur in der aktuellen Phase "$activeStageName" möglich.'
                  : canCompleteStage
                  ? 'Alle Ergebnisse dieser Phase sind eingetragen.'
                  : 'Trage alle Ergebnisse ein, um die Phase abzuschliessen.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton.icon(
                  onPressed: isViewingActiveStage && !canCompleteStage
                      ? onFinishEarly
                      : null,
                  icon: const Icon(Icons.block_outlined),
                  label: const Text('Phase vorzeitig beenden'),
                ),
                FilledButton.icon(
                  onPressed: canCompleteStage && isViewingActiveStage
                      ? onCompleteStage
                      : null,
                  icon: Icon(
                    isLastStage
                        ? Icons.check_circle_outline
                        : Icons.arrow_forward,
                  ),
                  label: Text(
                    isLastStage ? 'Turnier abschliessen' : 'Phase abschliessen',
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
