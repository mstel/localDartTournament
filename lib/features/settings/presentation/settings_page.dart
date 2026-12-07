import '../../../shared/widgets/sport_settings_section.dart';
import 'package:dart_tournament_manager/shared/widgets/adaptive_content.dart';
import '../../backups/presentation/backup_panel.dart';
import '../../backups/application/local_app_reset_service.dart';
import '../../updates/presentation/android_updates_panel.dart';
import 'package:flutter/material.dart';
import '../data/planning_settings_storage.dart';
import '../../notifications/presentation/push_sender_menu.dart';
import '../../notifications/presentation/push_device_menu.dart';
import '../../random_draw/presentation/random_draw_tool_page.dart';
import '../../team_game/presentation/team_game_page.dart';
import 'general_defaults_panel.dart';
import 'tie_breaker_defaults_panel.dart';
import 'player_insight_defaults_panel.dart';
import 'tournament_trash_panel.dart';
import 'defaults_transfer_panel.dart';
import 'app_presentation_settings.dart';
import 'director_mode_defaults_dialog.dart';
import 'kratzer_defaults_panel.dart';

import '../../tournaments/domain/tournament_planning_parameters.dart';
import 'appearance_panel.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _selected = 0;

  static const _sections = [
    'Daten',
    'Updates',
    'Darstellung',
    'Standardwerte',
    'Tools',
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Einstellungen')),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (var i = 0; i < _sections.length; i++)
                  ChoiceChip(
                    label: Text(_sections[i]),
                    avatar: Icon(
                      [
                        Icons.storage,
                        Icons.system_update_outlined,
                        Icons.palette,
                        Icons.tune,
                        Icons.construction_outlined,
                      ][i],
                    ),
                    selected: _selected == i,
                    onSelected: (_) => setState(() => _selected = i),
                  ),
              ],
            ),
          ),
          Expanded(
            child: switch (_selected) {
              0 => _DataPanel(onReset: () => _resetLocalData(context)),
              1 => const AndroidUpdatesPanel(),
              2 => const AppearancePanel(),
              3 => const _DefaultsPanel(),
              _ => const _ToolsPanel(),
            },
          ),
        ],
      ),
    ),
  );
}

class _DataPanel extends StatelessWidget {
  const _DataPanel({required this.onReset});
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => BackupPanel(
    trailing: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TournamentTrashPanel(),
        const SizedBox(height: 12),
        const DefaultsTransferPanel(),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            leading: const Icon(Icons.restart_alt),
            title: const Text('Lokale App-Daten zurücksetzen'),
            subtitle: const Text(
              'Sichert lokale Dateien bytegetreu; Cloud und andere Geräte bleiben unberührt.',
            ),
            onTap: onReset,
          ),
        ),
      ],
    ),
  );
}

class _DefaultsPanel extends StatelessWidget {
  const _DefaultsPanel();

  @override
  Widget build(BuildContext context) => AdaptiveContentList(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
    children: [
      Text('Standardwerte', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 16),
      const GeneralDefaultsPanel(),
      const KratzerDefaultsPanel(),
      const AppPresentationSettings(),
      const Card(child: PlayerInsightDefaultsPanel()),
      Card(
        child: ListTile(
          leading: const Icon(Icons.support_agent_outlined),
          title: const Text('Turnierleitermodus'),
          subtitle: const Text(
            'Legt Spielleiter-Modus, Spielplan, Vorschläge und Sprachausgabe für neue Turniere und Ligaspiele fest.',
          ),
          onTap: () => showDirectorModeDefaultsDialog(context),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: const Text('Passende Turnierform finden'),
          subtitle: const Text(
            'Zeitberechnung und Strafpunkte für die Turniersuche.',
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const PlanningParametersPage(),
            ),
          ),
        ),
      ),
      const Card(child: TieBreakerDefaultsPanel()),
    ],
  );
}

class _ToolsPanel extends StatelessWidget {
  const _ToolsPanel();

  @override
  Widget build(BuildContext context) => AdaptiveContentList(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
    children: [
      Text('Tools', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 16),
      Card(
        child: ListTile(
          leading: const Icon(Icons.casino_outlined),
          title: const Text('Auslosungsrad'),
          subtitle: const Text(
            'Unabhängige Ziehung mit manueller oder automatischer Gruppenzuordnung.',
          ),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const RandomDrawToolPage()),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.sports_score_outlined),
          title: const Text('Team Game'),
          subtitle: const Text(
            'Casual Mannschaftsmodus mit Wechsel-Anzeige auf dem Zweitmonitor.',
          ),
          onTap: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const TeamGamePage())),
        ),
      ),
      const SizedBox(height: 12),
      const PushSenderMenu(),
      const PushDeviceMenu(),
    ],
  );
}

class PlanningParametersPage extends StatelessWidget {
  const PlanningParametersPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        'Passende Turnierform finden - Zeitberechnung & Standardwerte',
      ),
    ),
    body: const SafeArea(child: _PlanningParametersPanel()),
  );
}

Future<void> _resetLocalData(BuildContext context) async {
  final controller = TextEditingController();
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Lokale App-Daten zurücksetzen?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Die aktiven lokalen Turniere, Teilnehmer, Ergebnisse, Ranglisten, Statistiken und Planungseinstellungen dieses Geräts werden nach einer bytegetreuen Sicherung entfernt. Deine Anmeldung und übrigen App-Einstellungen bleiben erhalten. Cloud-Daten und andere Geräte bleiben unberührt. Der Cloud-Abgleich läuft nicht automatisch; ein neuer Stand bleibt lokal, bis du ihn ausdrücklich manuell abgleichst oder hochlädst.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Zum Bestätigen ZURÜCKSETZEN eingeben',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            dialogContext,
            controller.text.trim() == 'ZURÜCKSETZEN',
          ),
          child: const Text('Daten zurücksetzen'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (confirmed != true || !context.mounted) return;
  try {
    await const LocalAppResetService().reset();
  } catch (error) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Zurücksetzen fehlgeschlagen: $error')),
    );
  }
}

class _PlanningParametersPanel extends StatefulWidget {
  const _PlanningParametersPanel();

  @override
  State<_PlanningParametersPanel> createState() =>
      _PlanningParametersPanelState();
}

class _PlanningParametersPanelState extends State<_PlanningParametersPanel> {
  final _storage = PlanningSettingsStorage();
  final _form = GlobalKey<FormState>();
  final _sections = {
    for (final category
        in PlanningParameter.values.map((p) => p.category).toSet())
      category: GlobalKey<SportSettingsSectionState>(),
  };
  final _controllers = {
    for (final parameter in PlanningParameter.values)
      parameter: TextEditingController(text: '${parameter.defaultValue}'),
  };
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final parameters = await _storage.load();
      if (!mounted) return;
      for (final entry in _controllers.entries) {
        final value = parameters.value(entry.key);
        entry.value.text = entry.key.allowsFractionalMinutes
            ? formatPlanningMinutes(value)
            : value.toInt().toString();
      }
    } catch (_) {
      if (!mounted) return;
      _error = 'Einstellungen konnten nicht geladen werden.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) {
      for (final section in _sections.values) {
        section.currentState?.expand();
      }
      return;
    }
    setState(() => _saving = true);
    try {
      await _storage.save(
        TournamentPlanningParameters.fromValues({
          for (final entry in _controllers.entries)
            entry.key: entry.key.allowsFractionalMinutes
                ? double.parse(entry.value.text.trim().replaceAll(',', '.'))
                : int.parse(entry.value.text.trim()),
        }),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Einstellungen gespeichert. Sie gelten für die nächste Turniersuche.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Speichern fehlgeschlagen. Bitte erneut versuchen.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _restoreDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Standardwerte wiederherstellen?'),
        content: const Text(
          'Alle angepassten Turnierplanungswerte werden durch die Standardwerte ersetzt.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Wiederherstellen'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    for (final entry in _controllers.entries) {
      entry.value.text = entry.key.allowsFractionalMinutes
          ? formatPlanningMinutes(entry.key.defaultValue)
          : entry.key.defaultValue.toInt().toString();
    }
    _form.currentState?.validate();
    setState(() {});
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!),
              TextButton(onPressed: _load, child: const Text('Erneut laden')),
            ],
          ),
        ),
      );
    }
    return Form(
      key: _form,
      child: AdaptiveContentList(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Passende Turnierform finden - Zeitberechnung & Standardwerte',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Die Parameter gelten nach dem Speichern für neue Berechnungen. Bereits erstellte Turniere bleiben unverändert.',
          ),
          const SizedBox(height: 8),
          const Text(
            'Die Minutenwerte gelten je Leg. Die Zeitvorschau berücksichtigt '
            'durchschnittliche Legs pro Match, gleichzeitig belegbare Boards '
            'und abhängige KO-/Swiss-Runden. Leerstand wird je Boardwechsel '
            'zwischen zwei belegten Zeitblöcken addiert.',
          ),
          const SizedBox(height: 16),
          for (final category
              in PlanningParameter.values.map((p) => p.category).toSet())
            SportSettingsSection(
              key: _sections[category],
              title: category,
              summary:
                  '${PlanningParameter.values.where((p) => p.category == category).length} Einstellungen · bei Bedarf anpassen',
              initiallyExpanded:
                  category == PlanningParameter.values.first.category,
              children: [
                AdaptiveTileLayout(
                  minTileWidth: 320,
                  children: [
                    for (final parameter in PlanningParameter.values.where(
                      (p) => p.category == category,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(parameter.label),
                            const SizedBox(height: 6),
                            TextFormField(
                              key: ValueKey(parameter.name),
                              controller: _controllers[parameter],
                              enabled: !_saving,
                              keyboardType: TextInputType.numberWithOptions(
                                decimal: parameter.allowsFractionalMinutes,
                              ),
                              decoration: InputDecoration(
                                border: const OutlineInputBorder(),
                                helperText:
                                    '${parameter.minimum}–${parameter.maximum}',
                                errorMaxLines: 3,
                              ),
                              validator: (text) {
                                final normalized = (text ?? '')
                                    .trim()
                                    .replaceAll(',', '.');
                                final value = parameter.allowsFractionalMinutes
                                    ? double.tryParse(normalized)
                                    : int.tryParse(normalized);
                                return value != null && parameter.accepts(value)
                                    ? null
                                    : parameter.allowsFractionalMinutes
                                    ? 'Wert von ${parameter.minimum} bis ${parameter.maximum} eingeben (maximal eine Nachkommastelle).'
                                    : 'Ganze Zahl von ${parameter.minimum} bis ${parameter.maximum} eingeben.';
                              },
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          const SizedBox(height: 12),
          const SportSettingsSection(
            title: 'So wird gerechnet',
            summary: 'Leg-Dauern, Strafpunkte und Bewertung erklärt',
            icon: Icons.info_outline,
            children: [
              Text(
                'Leg-Dauern sind Schätzwerte. Pro Match gilt der Mittelwert aus minimaler und maximaler Leg-Zahl: Bo3 = 2,5; Bo5 = 4; Bo101 = 76; Bo1 = 1 Leg. Bei Sets wird zusätzlich mit der mittleren Set-Zahl gerechnet. Double In verwendet die Double-Out-Dauer. Weniger Strafpunkte bedeuten eine bessere Platzierung. Teilnehmerzahl, Boards, Zeitfenster, Punktzahl und Checkout werden weiterhin je Turniersuche festgelegt.',
              ),
              SizedBox(height: 8),
              Text(
                'Strafpunkte sind nur Bewertungsgewichte für die Sortierung der Turniervorschläge, keine Minuspunkte für Teilnehmer. Ein fehlendes Mindestspiel pro Teilnehmer wiegt standardmäßig 10.000 Punkte, eine Minute außerhalb des Zeitfensters 10 Punkte und eine Minute Abweichung von der Maximaldauer 1 Punkt. Bei der Suche nach einer Zielzeit wird außerdem berücksichtigt, wie nah ein Vorschlag an dieser Zeit liegt. Je niedriger der Gesamtwert, desto weiter oben steht der Vorschlag.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_outlined),
                label: Text(_saving ? 'Speichert …' : 'Speichern'),
              ),
              OutlinedButton(
                onPressed: _saving ? null : _restoreDefaults,
                child: const Text('Standardwerte einsetzen'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
