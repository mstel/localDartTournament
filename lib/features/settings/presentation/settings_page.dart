import '../../../shared/widgets/sport_settings_section.dart';
import 'package:dart_tournament_manager/shared/widgets/adaptive_content.dart';
import '../../backups/presentation/backup_panel.dart';
import '../../backups/application/local_app_reset_service.dart';
import '../../updates/presentation/android_updates_panel.dart';
import 'package:flutter/material.dart';
import '../data/planning_settings_storage.dart';
import 'general_defaults_panel.dart';
import 'tie_breaker_defaults_panel.dart';
import 'player_insight_defaults_panel.dart';
import 'tournament_trash_panel.dart';
import 'defaults_transfer_panel.dart';
import 'app_presentation_settings.dart';
import 'director_mode_defaults_dialog.dart';
import 'kratzer_defaults_panel.dart';

import '../../tournaments/domain/tournament_planning_parameters.dart';
import '../../tournaments/domain/tournament_format_planner.dart';
import 'appearance_panel.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  int _selected = 0;

  static const _sections = ['Daten', 'Updates', 'Darstellung', 'Standardwerte'];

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
              _ => const _DefaultsPanel(),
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
        DefaultsTransferPanel(onResetLocalData: onReset),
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
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showDirectorModeDefaultsDialog(context),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: const Text('Passende Turnierform finden'),
          subtitle: const Text(
            'Zeitberechnung und Standardwerte für die Turniersuche.',
          ),
          trailing: const Icon(Icons.chevron_right),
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
  final _minimumDurationHours = TextEditingController();
  final _minimumDurationMinutes = TextEditingController();
  final _maximumDurationHours = TextEditingController();
  final _maximumDurationMinutes = TextEditingController();
  final _targetDurationHours = TextEditingController();
  final _targetDurationMinutes = TextEditingController();
  Set<String> _enabledModes = TournamentPlanningSearchDefaults().enabledModes
      .toSet();
  bool _requireGroupPhase = false;
  bool _considerKnockout = true;
  int _maximumStages = 2;
  String? _preferredFinalStage;
  bool _shortenLegsFormat = false;
  int _legsSelection = 3;
  String? _durationError;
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
      final searchDefaults = await _storage.loadSearchDefaults();
      if (!mounted) return;
      for (final entry in _controllers.entries) {
        final value = parameters.value(entry.key);
        entry.value.text = entry.key.allowsFractionalMinutes
            ? formatPlanningMinutes(value)
            : value.toInt().toString();
      }
      _setDurationFields(
        searchDefaults.minimumDurationMinutes,
        _minimumDurationHours,
        _minimumDurationMinutes,
      );
      _setDurationFields(
        searchDefaults.maximumDurationMinutes,
        _maximumDurationHours,
        _maximumDurationMinutes,
      );
      _setDurationFields(
        searchDefaults.targetDurationMinutes,
        _targetDurationHours,
        _targetDurationMinutes,
      );
      _enabledModes = searchDefaults.enabledModes.toSet();
      _requireGroupPhase = searchDefaults.requireGroupPhase;
      _considerKnockout = searchDefaults.considerKnockout;
      _maximumStages = searchDefaults.maximumStages;
      _preferredFinalStage = searchDefaults.preferredFinalStage;
      _shortenLegsFormat = searchDefaults.shortenLegsFormat;
      _legsSelection = searchDefaults.legsSelection;
    } catch (_) {
      if (!mounted) return;
      _error = 'Einstellungen konnten nicht geladen werden.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || !_validateDurationRange()) {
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
        searchDefaults: _searchDefaultsFromFields(),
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
    final searchDefaults = const TournamentPlanningSearchDefaults();
    _setDurationFields(
      searchDefaults.minimumDurationMinutes,
      _minimumDurationHours,
      _minimumDurationMinutes,
    );
    _setDurationFields(
      searchDefaults.maximumDurationMinutes,
      _maximumDurationHours,
      _maximumDurationMinutes,
    );
    _setDurationFields(
      searchDefaults.targetDurationMinutes,
      _targetDurationHours,
      _targetDurationMinutes,
    );
    _enabledModes = searchDefaults.enabledModes.toSet();
    _requireGroupPhase = searchDefaults.requireGroupPhase;
    _considerKnockout = searchDefaults.considerKnockout;
    _maximumStages = searchDefaults.maximumStages;
    _preferredFinalStage = searchDefaults.preferredFinalStage;
    _shortenLegsFormat = searchDefaults.shortenLegsFormat;
    _legsSelection = searchDefaults.legsSelection;
    _durationError = null;
    _form.currentState?.validate();
    setState(() {});
  }

  void _setDurationFields(
    int totalMinutes,
    TextEditingController hours,
    TextEditingController minutes,
  ) {
    hours.text = '${totalMinutes ~/ 60}';
    minutes.text = '${totalMinutes % 60}';
  }

  int? _durationInMinutes(
    TextEditingController hours,
    TextEditingController minutes,
  ) {
    final hourValue = int.tryParse(hours.text.trim());
    final minuteValue = int.tryParse(minutes.text.trim());
    if (hourValue == null ||
        minuteValue == null ||
        hourValue < 0 ||
        minuteValue < 0 ||
        minuteValue > 59) {
      return null;
    }
    final total = hourValue * 60 + minuteValue;
    return total <= 525600 ? total : null;
  }

  bool _validateDurationRange() {
    final minimum = _durationInMinutes(
      _minimumDurationHours,
      _minimumDurationMinutes,
    );
    final maximum = _durationInMinutes(
      _maximumDurationHours,
      _maximumDurationMinutes,
    );
    final target = _durationInMinutes(
      _targetDurationHours,
      _targetDurationMinutes,
    );
    setState(() {
      _durationError =
          minimum == null ||
              maximum == null ||
              target == null ||
              target == 0 ||
              maximum == 0 ||
              minimum > maximum
          ? 'Bitte gültige Dauern eingeben. Die Maximaldauer muss mindestens der Mindestdauer entsprechen.'
          : null;
    });
    return _durationError == null;
  }

  TournamentPlanningSearchDefaults _searchDefaultsFromFields() =>
      TournamentPlanningSearchDefaults(
        enabledModes: _enabledModes,
        minimumDurationMinutes: _durationInMinutes(
          _minimumDurationHours,
          _minimumDurationMinutes,
        )!,
        maximumDurationMinutes: _durationInMinutes(
          _maximumDurationHours,
          _maximumDurationMinutes,
        )!,
        targetDurationMinutes: _durationInMinutes(
          _targetDurationHours,
          _targetDurationMinutes,
        )!,
        requireGroupPhase: _requireGroupPhase,
        considerKnockout: _considerKnockout,
        maximumStages: _maximumStages,
        preferredFinalStage: _preferredFinalStage,
        shortenLegsFormat: _shortenLegsFormat,
        legsSelection: _legsSelection,
      );

  Widget _durationFields(
    String title,
    TextEditingController hours,
    TextEditingController minutes,
  ) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: hours,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Stunden',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final parsed = int.tryParse((value ?? '').trim());
                  return parsed != null && parsed >= 0 && parsed <= 8760
                      ? null
                      : '0–8760';
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: minutes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Minuten',
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final parsed = int.tryParse((value ?? '').trim());
                  return parsed != null && parsed >= 0 && parsed <= 59
                      ? null
                      : '0–59';
                },
              ),
            ),
          ],
        ),
      ],
    ),
  );

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final controller in [
      _minimumDurationHours,
      _minimumDurationMinutes,
      _maximumDurationHours,
      _maximumDurationMinutes,
      _targetDurationHours,
      _targetDurationMinutes,
    ]) {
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
              SelectableText(_error!),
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
            'zwischen zwei belegten Zeitblöcken addiert (Standard: 5 Minuten). '
            'Gemessene Abstände zwischen Aktivierungen dienen nur der Anzeige; '
            'Zeitempfehlungen passen ausschließlich die Leg-Dauern an.',
          ),
          const SizedBox(height: 16),
          SportSettingsSection(
            title: 'Suchvorgaben',
            summary:
                '${_enabledModes.length} Turnierformen · bis zu $_maximumStages Phasen',
            icon: Icons.search,
            children: [
              const Text(
                'Diese Werte sind in „Turnier erstellen → Passende Turnierform finden“ vorbelegt.',
              ),
              const SizedBox(height: 8),
              for (final mode in TournamentPlanningRequest.modeLabels.entries)
                CheckboxListTile(
                  key: ValueKey('planner-default-mode-${mode.key}'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(mode.value),
                  value: _enabledModes.contains(mode.key),
                  onChanged: _saving
                      ? null
                      : (selected) => setState(() {
                          if (selected == true) {
                            _enabledModes.add(mode.key);
                          } else {
                            _enabledModes.remove(mode.key);
                          }
                        }),
                ),
              _durationFields(
                'Voreingestellte Mindestdauer',
                _minimumDurationHours,
                _minimumDurationMinutes,
              ),
              _durationFields(
                'Voreingestellte Maximaldauer',
                _maximumDurationHours,
                _maximumDurationMinutes,
              ),
              _durationFields(
                'Voreingestellte Wunschdauer',
                _targetDurationHours,
                _targetDurationMinutes,
              ),
              if (_durationError != null) ...[
                const SizedBox(height: 8),
                Text(
                  _durationError!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 12),
              SwitchListTile(
                key: const ValueKey('planner-default-require-groups'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Gruppenphase erforderlich'),
                value: _requireGroupPhase,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _requireGroupPhase = value),
              ),
              SwitchListTile(
                key: const ValueKey('planner-default-consider-knockout'),
                contentPadding: EdgeInsets.zero,
                title: const Text('KO-Phase berücksichtigen'),
                subtitle: const Text(
                  'Bevorzugt eine abschließende KO-Phase; Mehrphasen-Gruppen-/Swiss-Kombinationen werden nur als Fallback gesucht.',
                ),
                value: _considerKnockout,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _considerKnockout = value),
              ),
              DropdownButtonFormField<int>(
                key: const ValueKey('planner-default-maximum-stages'),
                initialValue: _maximumStages,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Maximale Phasen',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (var stages = 1; stages <= 4; stages++)
                    DropdownMenuItem(value: stages, child: Text('$stages')),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _maximumStages = value);
                        }
                      },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                key: const ValueKey('planner-default-final-stage'),
                initialValue: _preferredFinalStage,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Gewünschte letzte Phase',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: null,
                    child: Text('Egal - Alle Finalformen zulassen'),
                  ),
                  DropdownMenuItem(
                    value: 'single_knockout',
                    child: Text('KO-Phase'),
                  ),
                  DropdownMenuItem(
                    value: 'double_knockout',
                    child: Text('Doppel KO Phase'),
                  ),
                  DropdownMenuItem(
                    value: 'triple_knockout',
                    child: Text('Trippel KO Phase'),
                  ),
                  DropdownMenuItem(
                    value: 'groups',
                    child: Text('Gruppenphase'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _preferredFinalStage = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: const ValueKey('planner-default-leg-selection'),
                initialValue: _legsSelection,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Voreingestellte Spieldistanz',
                  border: OutlineInputBorder(),
                ),
                items: const [
                  DropdownMenuItem(
                    value: 0,
                    child: Text('Egal (Bo3 und Bo5 bevorzugt)'),
                  ),
                  DropdownMenuItem(value: 1, child: Text('1 Leg')),
                  DropdownMenuItem(value: 3, child: Text('Best of 3 Legs')),
                  DropdownMenuItem(value: 5, child: Text('Best of 5 Legs')),
                  DropdownMenuItem(value: 7, child: Text('Best of 7 Legs')),
                  DropdownMenuItem(value: 9, child: Text('Best of 9 Legs')),
                  DropdownMenuItem(value: 11, child: Text('Best of 11 Legs')),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _legsSelection = value ?? 3),
              ),
              SwitchListTile(
                key: const ValueKey('planner-default-shorten-legs'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Spieldistanz verkürzen'),
                subtitle: const Text(
                  'Erlaubt kürzere Distanzen als in vorherigen Phasen. Bo5 → Bo3 bleibt fachlich unzulässig.',
                ),
                value: _shortenLegsFormat,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _shortenLegsFormat = value),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final category
              in PlanningParameter.values
                  .where((p) => p.category != 'Bewertung (Strafpunkte)')
                  .map((p) => p.category)
                  .toSet())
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
            summary: 'Leg-Dauern für die Turniersuche erklärt',
            icon: Icons.info_outline,
            children: [
              Text(
                'Leg-Dauern sind Schätzwerte. Pro Match gilt der Mittelwert aus minimaler und maximaler Leg-Zahl: Bo3 = 2,5; Bo5 = 4; Bo101 = 76; Bo1 = 1 Leg. Bei Sets wird zusätzlich mit der mittleren Set-Zahl gerechnet. Double In verwendet die Double-Out-Dauer. Teilnehmerzahl, Boards, Zeitfenster, Punktzahl und Checkout werden weiterhin je Turniersuche festgelegt.',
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
