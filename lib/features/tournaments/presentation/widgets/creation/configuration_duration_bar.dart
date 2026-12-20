import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../../application/configuration_duration_estimator.dart';
import '../../../domain/engines/tournament_engine.dart';
import '../../../domain/tournament_models.dart';
import '../../../domain/tournament_planning_parameters.dart';
import '../../../application/tournament_timing.dart';
import '../../../data/tournament_storage.dart';
import '../../../../settings/data/planning_settings_storage.dart';

class ConfigurationDurationBar extends StatefulWidget {
  const ConfigurationDurationBar({
    super.key,
    required this.stages,
    required this.boards,
    required this.onBoardsChanged,
    this.editing = false,
    this.parameters,
    this.onEstimateChanged,
  });
  final List<TournamentStage> stages;
  final int boards;
  final ValueChanged<int> onBoardsChanged;
  final bool editing;
  final TournamentPlanningParameters? parameters;
  final ValueChanged<ConfigurationEstimate?>? onEstimateChanged;

  @override
  State<ConfigurationDurationBar> createState() =>
      _ConfigurationDurationBarState();
}

class _ConfigurationDurationBarState extends State<ConfigurationDurationBar> {
  Timer? _timer;
  String? _signature;
  int? _minutes;
  ConfigurationEstimate? _estimate;
  Map<String, double> _historicalMatchMinutesByFormat = const {};
  bool _loading = true;
  String? _error;
  TournamentPlanningParameters? _parameters;
  DateTime _estimatedStartAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _parameters = widget.parameters ?? await PlanningSettingsStorage().load();
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _schedule();
        });
      }
      try {
        final tournaments = await TournamentStorage().loadTournaments();
        _historicalMatchMinutesByFormat =
            TournamentTiming.historicalMatchMinutesByFormat(tournaments);
      } catch (_) {
        _historicalMatchMinutesByFormat = const {};
      }
      if (mounted) {
        _signature = null;
        _schedule();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Zeiteinstellungen konnten nicht geladen werden.';
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant ConfigurationDurationBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _schedule();
  }

  void _schedule() {
    if (_parameters == null) return;
    final signature =
        '${widget.boards}:${jsonEncode(widget.stages.map((s) => s.toJson()).toList())}';
    if (signature == _signature) return;
    _signature = signature;
    _timer?.cancel();
    if (ConfigurationDurationEstimator.exceedsAutomaticEstimateLimit(
      widget.stages,
    )) {
      setState(() {
        _loading = false;
        _estimate = null;
        _minutes = null;
        _error =
            'Zeitschätzung aus Sicherheitsgründen deaktiviert: '
            'pro Phase sind höchstens '
            '${TournamentEngine.maximumMatchesPerPhase} Begegnungen erlaubt.';
      });
      widget.onEstimateChanged?.call(null);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    _timer = Timer(const Duration(milliseconds: 250), () {
      try {
        final estimate = const ConfigurationDurationEstimator().preview(
          widget.stages,
          widget.boards,
          _parameters!,
          historicalMatchMinutesByFormat: _historicalMatchMinutesByFormat,
        );
        if (mounted) {
          setState(() {
            _estimate = estimate;
            _minutes = estimate?.minutes;
            _loading = false;
          });
          widget.onEstimateChanged?.call(estimate);
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _loading = false;
            _error = 'Konfiguration für eine Schätzung noch unvollständig.';
          });
          widget.onEstimateChanged?.call(null);
        }
      }
    });
  }

  Future<void> _selectEstimatedStart() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _estimatedStartAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Geplanten Turnierstart auswählen',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_estimatedStartAt),
      helpText: 'Startuhrzeit auswählen',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (time == null) return;
    setState(() {
      _estimatedStartAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  String _formatDateTime(DateTime value) {
    final date = value.toLocal();
    return '${date.day.toString().padLeft(2, '0')}.'
        '${date.month.toString().padLeft(2, '0')}.${date.year} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Geschätzte Turnierdauer',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            _loading
                ? 'Wird berechnet …'
                : _error ??
                      (_minutes == null
                          ? 'Bitte eine vollständige Phase konfigurieren.'
                          : _minutes! < 60
                          ? 'ca. ${_minutes!} min'
                          : 'ca. ${_minutes! ~/ 60} h ${_minutes! % 60} min'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (!_loading && _error == null && _minutes != null) ...[
            const SizedBox(height: 8),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _selectEstimatedStart,
                  icon: const Icon(Icons.schedule),
                  label: Text('Start: ${_formatDateTime(_estimatedStartAt)}'),
                ),
                Text(
                  'Voraussichtliches Ende: ${_formatDateTime(_estimatedStartAt.add(Duration(minutes: _minutes!)))}',
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (!_loading && _error == null && _estimate != null) ...[
            Text(
              '${_estimate!.variableMatches ? 'ca. ' : ''}${_estimate!.totalMatches} Begegnungen insgesamt',
            ),
            Text(
              'Garantiert mindestens ${_estimate!.minimumMatches} Begegnungen je Teilnehmer',
            ),
            Text(
              'Zusätzliche Pausen- und Leerstandszeit: '
              'ca. ${_estimate!.waitMinutes.ceil()} min '
              '(Leerstand '
              '${formatPlanningMinutes(_parameters!.boardIdleMinutes)} '
              'min je Boardwechsel).',
            ),
            const Text(
              'Begegnungen, nicht einzelne Legs. Freilose zählen nicht als Begegnung. Spätere Phasen zählen zur Mindestzahl nur, wenn alle Teilnehmer sie erreichen. Zusätzliche Entscheidungsspiele sind nicht enthalten.',
            ),
            if (_estimate!.variableMatches)
              const Text(
                'Die Gesamtzahl hängt vom Turnierverlauf ab; angezeigt wird die Simulation der Zeitvorschau.',
              ),
            const SizedBox(height: 12),
          ],
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${widget.boards} Boards'),
              IconButton(
                tooltip: 'Ein Board weniger',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: widget.boards > 1
                    ? () => widget.onBoardsChanged(widget.boards - 1)
                    : null,
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: 'Ein Board mehr',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                onPressed: widget.boards < 64
                    ? () => widget.onBoardsChanged(widget.boards + 1)
                    : null,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          Text(
            widget.editing
                ? 'Vorschau inklusive der aktuell bearbeiteten Phase.'
                : 'Berechnet für die hinzugefügten Phasen.',
          ),
          const Text(
            'Die Schätzung addiert die durchschnittliche Matchdauer je Zeitblock. '
            'Gleichzeitig spielbare Matches teilen sich einen Block; der Board-Leerstand '
            'wird nur zwischen belegten Blöcken berücksichtigt. Abhängige KO- und '
            'Swiss-Runden werden nacheinander eingeplant. Ergebnisse, Entscheidungsspiele '
            'und zusätzliche Pausen können die Dauer verändern.',
          ),
        ],
      ),
    ),
  );
}
