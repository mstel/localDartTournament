import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../application/tournament_run_simulation.dart';

class TournamentSimulationControls extends StatelessWidget {
  TournamentSimulationControls({
    super.key,
    required this.mode,
    required this.onModeChanged,
    required this.seedController,
    required this.minimumMinutesController,
    required this.maximumMinutesController,
    required this.dropoutPercentController,
    required this.unexpectedEventPercentController,
    required this.onProbabilityFieldsSubmitted,
    this.dropoutMode = TournamentSimulationDropoutMode.loseOpen,
    ValueChanged<TournamentSimulationDropoutMode>? onDropoutModeChanged,
    required this.autoStartMatches,
    required this.onAutoStartMatchesChanged,
    required this.optionsEnabled,
    required this.completedSteps,
    required this.totalSteps,
    required this.elapsed,
    required this.canUndo,
    required this.isComplete,
    required this.isStageComplete,
    required this.isBulkSimulating,
    required this.eventLog,
    required this.onNextStep,
    required this.onSimulateStage,
    required this.onUndo,
    required this.onStop,
    required this.onReset,
    required this.onAdoptResults,
  }) : onDropoutModeChanged = onDropoutModeChanged ?? ((_) {});

  final TournamentSimulationMode mode;
  final ValueChanged<TournamentSimulationMode> onModeChanged;
  final TextEditingController seedController;
  final TextEditingController minimumMinutesController;
  final TextEditingController maximumMinutesController;
  final TextEditingController dropoutPercentController;
  final TextEditingController unexpectedEventPercentController;
  final VoidCallback onProbabilityFieldsSubmitted;
  final TournamentSimulationDropoutMode dropoutMode;
  final ValueChanged<TournamentSimulationDropoutMode> onDropoutModeChanged;
  final bool autoStartMatches;
  final ValueChanged<bool> onAutoStartMatchesChanged;
  final bool optionsEnabled;
  final int completedSteps;
  final int totalSteps;
  final Duration elapsed;
  final bool canUndo;
  final bool isComplete;
  final bool isStageComplete;
  final bool isBulkSimulating;
  final List<String> eventLog;
  final VoidCallback onNextStep;
  final VoidCallback onSimulateStage;
  final VoidCallback onUndo;
  final VoidCallback onStop;
  final VoidCallback onReset;
  final VoidCallback onAdoptResults;

  String _elapsedLabel(Duration value) {
    final minutes = value.inMinutes;
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    final seconds = value.inSeconds % 60;
    return hours == 0
        ? '${remainder.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}'
        : '${hours.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  }

  Widget _numberField({
    required String label,
    required TextEditingController controller,
    required bool allowNegative,
  }) => SizedBox(
    width: 150,
    child: TextField(
      controller: controller,
      enabled: optionsEnabled,
      keyboardType: const TextInputType.numberWithOptions(
        signed: true,
        decimal: false,
      ),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          allowNegative ? RegExp(r'^-?\d*') : RegExp(r'^\d*'),
        ),
      ],
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  String _withdrawalModeLabel(TournamentSimulationDropoutMode mode) =>
      switch (mode) {
        TournamentSimulationDropoutMode.loseOpen =>
          'Rückzug: offene Spiele als Niederlage',
        TournamentSimulationDropoutMode.loseAll =>
          'Rückzug: alle Spiele als Niederlage',
        TournamentSimulationDropoutMode.ignoreOpen =>
          'Rückzug: offene Spiele ohne Wertung',
        TournamentSimulationDropoutMode.ignoreAll =>
          'Rückzug: alle Spiele ohne Wertung',
        TournamentSimulationDropoutMode.disqualified =>
          'Disqualifikation: offene Spiele als 3:0-Sieg',
      };

  Widget _dropoutPercentField() => SizedBox(
    width: 150,
    child: TextField(
      controller: dropoutPercentController,
      enabled: optionsEnabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*([,.]\d*)?$')),
      ],
      decoration: const InputDecoration(
        labelText: 'Ausstiege je Begegnung (%)',
        border: OutlineInputBorder(),
      ),
      onEditingComplete: onProbabilityFieldsSubmitted,
    ),
  );

  Widget _unexpectedEventPercentField() => SizedBox(
    width: 150,
    child: TextField(
      controller: unexpectedEventPercentController,
      enabled: optionsEnabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d*([,.]\d*)?$')),
      ],
      decoration: const InputDecoration(
        labelText: 'Unvorhergesehene Ereignisse (%)',
        border: OutlineInputBorder(),
      ),
      onEditingComplete: onProbabilityFieldsSubmitted,
    ),
  );

  Widget _dropoutModeField() => SizedBox(
    width: 360,
    child: DropdownButtonFormField<TournamentSimulationDropoutMode>(
      initialValue: dropoutMode,
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Folgen des Ausstiegs',
        border: OutlineInputBorder(),
      ),
      items: TournamentSimulationDropoutMode.values
          .map(
            (mode) => DropdownMenuItem(
              value: mode,
              child: Text(
                _withdrawalModeLabel(mode),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: optionsEnabled
          ? (value) {
              if (value != null) onDropoutModeChanged(value);
            }
          : null,
    ),
  );

  Widget _controls(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            'Turniersimulation',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const Chip(
            avatar: Icon(Icons.science_outlined, size: 18),
            label: Text('Simulation aktiv'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Text(
        'Simulationsschritt $completedSteps / $totalSteps · '
        'Simulationszeit ${_elapsedLabel(elapsed)}',
      ),
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: totalSteps == 0
            ? null
            : (completedSteps / totalSteps).clamp(0, 1).toDouble(),
      ),
      const SizedBox(height: 16),
      Text('Simulationsart', style: Theme.of(context).textTheme.titleSmall),
      RadioGroup<TournamentSimulationMode>(
        groupValue: mode,
        onChanged: (value) {
          if (value != null && optionsEnabled) onModeChanged(value);
        },
        child: Column(
          children: [
            RadioListTile<TournamentSimulationMode>(
              contentPadding: EdgeInsets.zero,
              enabled: optionsEnabled,
              value: TournamentSimulationMode.fixedStep,
              title: const Text('Fixe Schrittsimulation'),
            ),
            RadioListTile<TournamentSimulationMode>(
              contentPadding: EdgeInsets.zero,
              enabled: optionsEnabled,
              value: TournamentSimulationMode.randomStep,
              title: const Text('Zufällige Schrittsimulation'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text(
        mode == TournamentSimulationMode.fixedStep
            ? 'Standardzeiten aus den Turniereinstellungen; '
                  'Board-Leerstand wird berücksichtigt.'
            : 'Jede Partie erhält beim Start eine reproduzierbare Dauer.',
      ),
      if (mode == TournamentSimulationMode.randomStep) ...[
        const SizedBox(height: 12),
        Text(
          'Spieldauer pro Partie',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) => Wrap(
            spacing: 12,
            runSpacing: 12,
            children:
                [
                  _numberField(
                    label: 'Von (Minuten)',
                    controller: minimumMinutesController,
                    allowNegative: false,
                  ),
                  _numberField(
                    label: 'Bis (Minuten)',
                    controller: maximumMinutesController,
                    allowNegative: false,
                  ),
                  _numberField(
                    label: 'Zufalls-Seed',
                    controller: seedController,
                    allowNegative: true,
                  ),
                ].map((field) {
                  if (constraints.maxWidth >= 500) return field;
                  return SizedBox(width: constraints.maxWidth, child: field);
                }).toList(),
          ),
        ),
      ] else ...[
        const SizedBox(height: 12),
        _numberField(
          label: 'Zufalls-Seed',
          controller: seedController,
          allowNegative: true,
        ),
      ],
      const SizedBox(height: 12),
      Text(
        'Ausstiege simulieren',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 8),
      LayoutBuilder(
        builder: (context, constraints) => Wrap(
          spacing: 12,
          runSpacing: 12,
          children:
              [
                _dropoutPercentField(),
                _dropoutModeField(),
                _unexpectedEventPercentField(),
              ].map((field) {
                if (constraints.maxWidth >= 500) return field;
                return SizedBox(width: constraints.maxWidth, child: field);
              }).toList(),
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'Zufällige Ereignisse können Ergebnisse korrigieren oder '
        'zurücksetzen, Partien vorziehen oder Bestleistungen nachtragen.',
      ),
      const SizedBox(height: 4),
      Text(
        'Voreinstellung 0,5 %: im Mittel ein Ausstieg je 200 Begegnungen. '
        'Der gewählte Leitungsmodus wird auf offene und frühere Ergebnisse '
        'angewendet.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const SizedBox(height: 12),
      SwitchListTile(
        key: const ValueKey('simulation-auto-start-toggle'),
        contentPadding: EdgeInsets.zero,
        title: const Text('Partien automatisch auf aktiv stellen'),
        value: autoStartMatches,
        onChanged: isBulkSimulating ? null : onAutoStartMatchesChanged,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: isComplete || isStageComplete || isBulkSimulating
                ? null
                : onNextStep,
            icon: const Icon(Icons.skip_next),
            label: Text(
              isComplete
                  ? 'Simulation abgeschlossen'
                  : isStageComplete
                  ? 'Phase simuliert'
                  : 'Nächster Schritt',
            ),
          ),
          OutlinedButton.icon(
            key: const ValueKey('simulation-run-phase-button'),
            onPressed: isComplete || isBulkSimulating ? null : onSimulateStage,
            icon: isBulkSimulating
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow),
            label: Text(
              isBulkSimulating
                  ? 'Phase wird simuliert …'
                  : isStageComplete
                  ? 'Mit anderem Seed simulieren'
                  : 'Aktuelle Phase simulieren',
            ),
          ),
          if (isStageComplete)
            FilledButton.icon(
              key: const ValueKey('simulation-adopt-results-button'),
              onPressed: onAdoptResults,
              icon: const Icon(Icons.download_done),
              label: const Text('Ergebnisse übernehmen'),
            ),
          OutlinedButton.icon(
            onPressed: onStop,
            icon: const Icon(Icons.stop_circle_outlined),
            label: const Text('Simulation beenden'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('simulation-reset-button'),
            onPressed: isBulkSimulating ? null : onReset,
            icon: const Icon(Icons.restart_alt),
            label: const Text('Simulation zurücksetzen'),
          ),
          OutlinedButton.icon(
            onPressed: canUndo && !isBulkSimulating ? onUndo : null,
            icon: const Icon(Icons.undo),
            label: const Text('Letzter Schritt rückgängig'),
          ),
        ],
      ),
      if (!optionsEnabled)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Simulationsart, Seed und Spieldauer sind nach dem ersten Schritt fixiert.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ],
  );

  Widget _simulationLog(
    BuildContext context, {
    double? height,
    bool fillAvailable = false,
  }) {
    final theme = Theme.of(context);
    final visibleCount = eventLog.length.clamp(0, 100);
    return Container(
      key: const ValueKey('tournament-simulation-log'),
      height: fillAvailable ? null : height ?? 320,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Row(
              children: [
                const Icon(Icons.article_outlined, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Simulations-Log',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                Text('$visibleCount'),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: visibleCount == 0
                ? const Center(child: Text('Noch keine Ereignisse.'))
                : ListView.separated(
                    reverse: false,
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    itemCount: visibleCount,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, indent: 12, endIndent: 12),
                    itemBuilder: (context, index) {
                      final entry = eventLog[eventLog.length - index - 1];
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          index == 0
                              ? Icons.fiber_manual_record
                              : Icons.circle_outlined,
                          size: index == 0 ? 14 : 12,
                          color: index == 0
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline,
                        ),
                        title: Text(entry),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('tournament-simulation-controls'),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final controls = _controls(context);
          if (constraints.maxWidth >= 640) {
            final panelHeight = (MediaQuery.sizeOf(context).height * 0.72)
                .clamp(360.0, 640.0);
            return SizedBox(
              height: panelHeight,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: SingleChildScrollView(child: controls)),
                  const SizedBox(width: 16),
                  Expanded(child: _simulationLog(context, fillAvailable: true)),
                ],
              ),
            );
          }
          final log = _simulationLog(context);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [controls, const SizedBox(height: 12), log],
          );
        },
      ),
    ),
  );
}
