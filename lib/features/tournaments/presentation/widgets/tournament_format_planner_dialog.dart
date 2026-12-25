part of '../../../../tournament_workspace.dart';

class TournamentFormatPlannerDialog extends StatefulWidget {
  const TournamentFormatPlannerDialog({
    super.key,
    this.initialPlayerCount,
    this.initialBoardCount,
    this.initialMinimumMatches,
    this.initialTargetMinutes,
    this.initialMinimumDurationMinutes,
    this.initialMaximumDurationMinutes,
    this.initialEnabledModes,
    this.initialMaximumStages,
    this.initialRequireGroupPhase,
    this.initialSearchDefaults,
    this.lockBoardCount = false,
    this.initialPreferredFinalStage,
    this.initialAllowEloSeeding = false,
    this.initialGameFormat,
  });

  final int? initialPlayerCount;
  final int? initialBoardCount;
  final int? initialMinimumMatches;
  final int? initialTargetMinutes;
  final int? initialMinimumDurationMinutes;
  final int? initialMaximumDurationMinutes;
  final Set<String>? initialEnabledModes;
  final int? initialMaximumStages;
  final bool? initialRequireGroupPhase;
  final TournamentPlanningSearchDefaults? initialSearchDefaults;
  final bool lockBoardCount;
  final String? initialPreferredFinalStage;
  final bool initialAllowEloSeeding;
  final TournamentGameFormat? initialGameFormat;

  @override
  State<TournamentFormatPlannerDialog> createState() =>
      _TournamentFormatPlannerDialogState();
}

class _TournamentFormatPlannerDialogState
    extends State<TournamentFormatPlannerDialog> {
  final _players = TextEditingController(text: '8');
  final _boards = TextEditingController(text: '4');
  final _maximumGroups = TextEditingController();
  String? _maximumGroupsError;
  final _manualQualifiers = TextEditingController();
  String? _manualQualifiersError;
  int _bestOfLegs = 3;
  bool _shortenLegsFormat = false;
  bool _exactGroupCount = false;
  final _structureKey = GlobalKey<SportSettingsSectionState>();
  final _minimumMatches = TextEditingController(text: '3');
  // Duration fields: store as whole minutes to avoid decimal confusion
  final _minHours = TextEditingController(text: '2');
  final _minMinutes = TextEditingController(text: '0');
  final _maxHours = TextEditingController(text: '4');
  final _maxMinutes = TextEditingController(text: '0');
  final _targetHours = TextEditingController(text: '3');
  final _targetMinutes = TextEditingController(text: '0');
  bool _useTargetDuration = false;
  bool _considerBestWorstCase = false;
  String? _targetError;
  String? _durationError;
  String _checkoutType = 'double_out';
  final _scrollController = ScrollController();
  final _resultsKey = GlobalKey();

  String _x01Selection = '501';

  List<TournamentFormatSuggestion>? _suggestions;
  bool _calculating = false;
  bool _cancelled = false;
  VoidCallback? _cancelCalculation;
  void _cancel() {
    _cancelled = true;
    _cancelCalculation?.call();
  }

  bool _allowSets = false;
  bool _allowDraws = false;
  TournamentPlanningParameters _planningParameters =
      const TournamentPlanningParameters();
  bool _requireGroupPhase = false;
  bool _considerKnockout = true;
  int _maximumStages = 2;
  int _maximumLives = 5;
  int _suggestionPageSize = 3;
  String? _preferredFinalStage;
  bool _allowEloSeeding = false;
  String _knockoutSeedingMode = 'cross';
  final Set<int> _knockoutPlacementPlaces = {3};
  final Set<String> _enabledModes = {
    'groups:round_robin',
    'groups:double_round_robin',
    'groups:swiss',
    'single_knockout',
  };

  static const _modeDescriptions = <String, String>{
    'single_knockout':
        'Einfaches KO-System (Single Elimination):\n\n'
        'Wer eine Begegnung verliert, scheidet sofort aus dem Turnier aus. Der Gewinner zieht in die nächste Runde ein, bis im Finale der Turniersieger ermittelt wird.',
    'double_knockout':
        'Doppel-KO-System (Double Elimination):\n\n'
        'Jeder Teilnehmer hat zwei Chancen. Wer in der Hauptrunde (Winners Bracket) verliert, scheidet nicht aus, sondern wechselt in die Verliererrunde (Losers Bracket). Erst bei der zweiten Niederlage scheidet ein Teilnehmer endgültig aus.',
    'triple_knockout':
        'Triple-KO-System (Triple Elimination):\n\n'
        'Jeder Teilnehmer scheidet erst nach der dritten Niederlage aus. Neben der Hauptrunde gibt es zwei Auffangrunden (B- und C-Bracket), wodurch allen Teilnehmern mindestens drei garantierte KO-Partien geboten werden.',
    'kratzer':
        'Kratzer-Modus (Leben-System):\n\n'
        'Alle Teilnehmer starten mit einer festen Anzahl an Leben (z. B. 3 bis 5 Leben). Jede verlorene Partie kostet ein Leben („Kratzer“). Wer alle Leben aufgebraucht hat, scheidet aus. Die verbleibenden Teilnehmer treten gegeneinander an, bis nur noch ein Sieger übrig ist.',
    'groups:round_robin':
        'Gruppenphase: Jeder gegen jeden (einmal):\n\n'
        'Innerhalb jeder Gruppe spielt jeder Teilnehmer genau einmal gegen jeden anderen Gruppengegner. Die Rangfolge ergibt sich aus Siegen, Leg-Differenz und direktem Vergleich.',
    'groups:double_round_robin':
        'Gruppenphase: Jeder gegen jeden (zweimal):\n\n'
        'Innerhalb jeder Gruppe spielt jeder Teilnehmer zweimal gegen jeden anderen Gruppengegner. Die doppelte Spielanzahl gibt eine breitere Bewertungsgrundlage, verlängert aber die Turnierdauer.',
    'groups:limited_round_robin':
        'Gruppenphase: Rundenformat mit max. 5 Spielen:\n\n'
        'Für größere Teilnehmergruppen: Jeder Teilnehmer absolviert maximal 5 festgelegte Runden gegen verschiedene Gegner, um die Turnierdauer verlässlich einzugrenzen, ohne dass alle Kombinationen ausgespielt werden müssen.',
    'groups:swiss':
        'Schweizer System:\n\n'
        'In jeder Runde werden Teilnehmer mit identischem oder ähnlichem Punktestand gegeneinander gepaart. Niemand scheidet vorzeitig aus, und die Begegnungen bleiben durch das dynamische Nachrücken bis zum Ende ausgeglichen.',
  };

  void _activateDurationRange() {
    setState(() {
      _useTargetDuration = false;
      _targetError = null;
      _suggestions = null;
    });
  }

  void _activateTargetDuration() {
    setState(() {
      _useTargetDuration = true;
      _considerBestWorstCase = false;
      _durationError = null;
      _suggestions = null;
    });
  }

  Widget _durationOptionCard({
    required String key,
    required IconData icon,
    required String title,
    required String value,
    required bool selected,
    required VoidCallback onPressed,
    bool enabled = true,
  }) => Card(
    key: ValueKey(key),
    color: selected ? Theme.of(context).colorScheme.primaryContainer : null,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 116),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(value),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: !enabled
                  ? OutlinedButton(onPressed: null, child: const Text('Ändern'))
                  : selected
                  ? FilledButton.tonal(
                      onPressed: _calculating ? null : onPressed,
                      child: const Text('Ändern'),
                    )
                  : OutlinedButton(
                      onPressed: _calculating ? null : onPressed,
                      child: const Text('Ändern'),
                    ),
            ),
          ],
        ),
      ),
    ),
  );

  Future<void> _pickMinDuration() async {
    _activateDurationRange();
    final curH = int.tryParse(_minHours.text) ?? 2;
    final curM = int.tryParse(_minMinutes.text) ?? 0;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: curH.clamp(0, 23),
        minute: curM.clamp(0, 59),
      ),
      helpText: 'Mindestdauer auswählen',
      confirmText: 'Übernehmen',
      cancelText: 'Abbrechen',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _minHours.text = '${picked.hour}';
        _minMinutes.text = '${picked.minute}';
        _suggestions = null;
      });
    }
  }

  Future<void> _pickMaxDuration() async {
    _activateDurationRange();
    final curH = int.tryParse(_maxHours.text) ?? 4;
    final curM = int.tryParse(_maxMinutes.text) ?? 0;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: curH.clamp(0, 23),
        minute: curM.clamp(0, 59),
      ),
      helpText: 'Maximaldauer auswählen',
      confirmText: 'Übernehmen',
      cancelText: 'Abbrechen',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _maxHours.text = '${picked.hour}';
        _maxMinutes.text = '${picked.minute}';
        _suggestions = null;
      });
    }
  }

  Future<void> _pickTargetDuration() async {
    _activateTargetDuration();
    final curH = int.tryParse(_targetHours.text) ?? 3;
    final curM = int.tryParse(_targetMinutes.text) ?? 0;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: curH.clamp(0, 23),
        minute: curM.clamp(0, 59),
      ),
      helpText: 'Wunschdauer auswählen',
      confirmText: 'Übernehmen',
      cancelText: 'Abbrechen',
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _targetHours.text = '${picked.hour}';
        _targetMinutes.text = '${picked.minute}';
        _suggestions = null;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    final widget = this.widget;
    final searchDefaults =
        widget.initialSearchDefaults ??
        const TournamentPlanningSearchDefaults();
    if (widget.initialPlayerCount != null) {
      _players.text = '${widget.initialPlayerCount}';
    }
    if (widget.initialBoardCount != null) {
      _boards.text = '${widget.initialBoardCount}';
    }
    if (widget.initialMinimumMatches != null) {
      _minimumMatches.text = '${widget.initialMinimumMatches}';
    }
    final targetMinutes = widget.initialTargetMinutes;
    if (targetMinutes != null && targetMinutes > 0) {
      _targetHours.text = '${targetMinutes ~/ 60}';
      _targetMinutes.text = '${targetMinutes % 60}';
      _useTargetDuration = true;
    }
    final minDurationMinutes = widget.initialMinimumDurationMinutes;
    if (minDurationMinutes != null && minDurationMinutes >= 0) {
      _minHours.text = '${minDurationMinutes ~/ 60}';
      _minMinutes.text = '${minDurationMinutes % 60}';
    } else {
      _setDurationFields(
        searchDefaults.minimumDurationMinutes,
        _minHours,
        _minMinutes,
      );
    }
    final maxDurationMinutes = widget.initialMaximumDurationMinutes;
    if (maxDurationMinutes != null && maxDurationMinutes >= 0) {
      _maxHours.text = '${maxDurationMinutes ~/ 60}';
      _maxMinutes.text = '${maxDurationMinutes % 60}';
    } else {
      _setDurationFields(
        searchDefaults.maximumDurationMinutes,
        _maxHours,
        _maxMinutes,
      );
    }
    if (targetMinutes == null) {
      _setDurationFields(
        searchDefaults.targetDurationMinutes,
        _targetHours,
        _targetMinutes,
      );
    }
    if (widget.initialEnabledModes != null) {
      _enabledModes
        ..clear()
        ..addAll(widget.initialEnabledModes!);
    } else {
      _enabledModes
        ..clear()
        ..addAll(searchDefaults.enabledModes);
    }
    _maximumStages =
        (widget.initialMaximumStages ?? searchDefaults.maximumStages).clamp(
          1,
          4,
        );
    _bestOfLegs = searchDefaults.legsSelection;
    _shortenLegsFormat = searchDefaults.shortenLegsFormat;
    _preferredFinalStage =
        widget.initialPreferredFinalStage ?? searchDefaults.preferredFinalStage;
    _requireGroupPhase =
        widget.initialRequireGroupPhase ?? searchDefaults.requireGroupPhase;
    _considerKnockout = searchDefaults.considerKnockout;
    _allowEloSeeding = widget.initialAllowEloSeeding;
    final gameFormat = widget.initialGameFormat;
    if (gameFormat != null) {
      _bestOfLegs = gameFormat.bestOfLegs;
      _shortenLegsFormat = false;
      _x01Selection = '${gameFormat.x01Score}';
      _checkoutType = gameFormat.doubleIn
          ? 'double_in_out'
          : gameFormat.checkoutType;
      _allowSets = gameFormat.bestOfSets > 1;
      _allowDraws = gameFormat.allowsDraws;
    }
    for (final controller in [
      _players,
      _boards,
      _maximumGroups,
      _manualQualifiers,
      _minimumMatches,
      _minHours,
      _minMinutes,
      _maxHours,
      _maxMinutes,
      _targetHours,
      _targetMinutes,
    ]) {
      controller.addListener(() {
        if (_calculating) _cancel();
        if (mounted && _suggestions != null) {
          setState(() => _suggestions = null);
        }
      });
    }
    if (widget.initialBoardCount == null) {
      unawaited(_loadBoardDefault());
    }
  }

  void _setDurationFields(
    int totalMinutes,
    TextEditingController hours,
    TextEditingController minutes,
  ) {
    hours.text = '${totalMinutes ~/ 60}';
    minutes.text = '${totalMinutes % 60}';
  }

  Future<void> _loadBoardDefault() async {
    try {
      final defaults = await const GeneralDefaultsStorage().load();
      if (!mounted) return;
      _boards.text = '${defaults.defaultBoardCount}';
    } catch (_) {
      // Keep the built-in default when stored preferences are unavailable.
    }
  }

  String get _inputSignature => [
    _players.text,
    _boards.text,
    _maximumGroups.text,
    _manualQualifiers.text,
    _bestOfLegs,
    _shortenLegsFormat,
    _exactGroupCount,
    _minimumMatches.text,
    '${_minHours.text}h${_minMinutes.text}m',
    '${_maxHours.text}h${_maxMinutes.text}m',
    '${_targetHours.text}h${_targetMinutes.text}m',
    _useTargetDuration,
    _considerBestWorstCase,
    _checkoutType,
    _x01Selection,
    _allowSets,
    _allowDraws,
    _requireGroupPhase,
    _considerKnockout,
    _maximumStages,
    _maximumLives,
    _preferredFinalStage,
    _knockoutSeedingMode,
    (_knockoutPlacementPlaces.toList()..sort()).join(','),
    (_enabledModes.toList()..sort()).join(','),
  ].join('|');

  @override
  void dispose() {
    _cancel();
    _scrollController.dispose();
    _maximumGroups.dispose();
    _manualQualifiers.dispose();
    _players.dispose();
    _boards.dispose();
    _minimumMatches.dispose();
    _minHours.dispose();
    _minMinutes.dispose();
    _maxHours.dispose();
    _maxMinutes.dispose();
    _targetHours.dispose();
    _targetMinutes.dispose();
    super.dispose();
  }

  Future<void> _calculate() async {
    // Parse target duration (hours + minutes)
    final th = int.tryParse(_targetHours.text.trim());
    final tm = int.tryParse(_targetMinutes.text.trim());
    final targetTotalMinutes = _useTargetDuration
        ? ((th ?? 0) * 60 + (tm ?? 0))
        : null;
    if (_useTargetDuration &&
        (th == null ||
            tm == null ||
            tm < 0 ||
            tm > 59 ||
            targetTotalMinutes! < 1 ||
            targetTotalMinutes > 525600)) {
      setState(() {
        _targetError = 'Gültige Dauer eingeben (max. 365 Tage). Minuten: 0–59.';
        _suggestions = null;
      });
      return;
    }
    setState(() => _targetError = null);

    // Parse min/max duration (hours + minutes) – Fix 1.1: was int.tryParse only
    final minH = int.tryParse(_minHours.text.trim()) ?? 0;
    final minM = int.tryParse(_minMinutes.text.trim()) ?? 0;
    final maxH = int.tryParse(_maxHours.text.trim()) ?? 4;
    final maxM = int.tryParse(_maxMinutes.text.trim()) ?? 0;
    final minTotal = minH * 60 + minM.clamp(0, 59);
    final maxTotal = maxH * 60 + maxM.clamp(0, 59);

    if (!_useTargetDuration && maxTotal < 1) {
      setState(() {
        _durationError = 'Max. Dauer muss mindestens 1 Minute betragen.';
        _suggestions = null;
      });
      return;
    }
    setState(() => _durationError = null);

    final groupText = _maximumGroups.text.trim();
    final groupLimit = int.tryParse(groupText);
    if (groupText.isNotEmpty &&
        (groupLimit == null || groupLimit < 1 || groupLimit > 64)) {
      _structureKey.currentState?.expand();
      setState(() {
        _maximumGroupsError = 'Ganze Zahl von 1 bis 64 eingeben.';
        _suggestions = null;
      });
      return;
    }
    setState(() => _maximumGroupsError = null);

    final qualifiersText = _manualQualifiers.text.trim();
    final manualQualifiers = int.tryParse(qualifiersText);
    final playersCount = int.tryParse(_players.text.trim()) ?? 0;
    if (qualifiersText.isNotEmpty) {
      if (manualQualifiers == null ||
          manualQualifiers < 2 ||
          manualQualifiers >= playersCount) {
        _structureKey.currentState?.expand();
        setState(() {
          _manualQualifiersError =
              'Zahl von 2 bis ${max(2, playersCount - 1)} eingeben.';
          _suggestions = null;
        });
        return;
      }
    }
    setState(() => _manualQualifiersError = null);

    _cancelled = false;
    setState(() => _calculating = true);
    final inputSignature = _inputSignature;
    try {
      final parameters = await PlanningSettingsStorage().load();
      if (!mounted || _cancelled) return;
      _planningParameters = parameters;
      final suggestions = await ExpandedFormatPlanner(parameters: parameters)
          .suggest(
            TournamentPlanningRequest(
              players: playersCount,
              boards: int.tryParse(_boards.text) ?? 0,
              maximumGroups: groupLimit,
              requireGroupPhase: _requireGroupPhase,
              maximumStages: _maximumStages,
              maximumLives: _maximumLives,
              enabledModes: Set.unmodifiable(_enabledModes),
              bestOfLegs: _bestOfLegs,
              lockLegsFormat: !_shortenLegsFormat,
              shortenLegsFormat: _shortenLegsFormat,
              exactGroupCount: _exactGroupCount,
              manualQualifiers: manualQualifiers,
              minimumMatchesPerPlayer: int.tryParse(_minimumMatches.text) ?? 1,
              minimumMinutes: minTotal,
              maximumMinutes: maxTotal,
              targetMinutes: targetTotalMinutes,
              x01Selection: _x01Selection,
              checkoutType: _checkoutType,
              allowSets: _allowSets,
              allowDraws: _allowDraws,
              preferredFinalStage: _preferredFinalStage,
              considerBestWorstCase: _considerBestWorstCase,
              considerKnockout: _considerKnockout,
            ),
            allResults: true,
            onCancel: (cancel) => _cancelCalculation = cancel,
          );
      if (!mounted) return;
      if (_inputSignature != inputSignature) return;
      setState(() {
        _suggestions = suggestions;
        _suggestionPageSize = parameters.maximumSuggestions;
      });
      // Fix 1.7: Scroll to results after calculation
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_resultsKey.currentContext != null) {
          Scrollable.ensureVisible(
            _resultsKey.currentContext!,
            duration: const Duration(milliseconds: 400),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (_) {
      if (!mounted || _cancelled) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Einstellungen konnten nicht geladen werden. Bitte erneut versuchen.',
          ),
        ),
      );
    } finally {
      _cancelCalculation = null;
      if (mounted) setState(() => _calculating = false);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: constraints.maxWidth < 600 ? 12 : 40,
        vertical: 20,
      ),
      contentPadding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      title: const Text('Passende Turnierform finden'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          controller: _scrollController,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Die Schätzung berücksichtigt Runden, begrenzt nutzbare Boards und Wartezeiten zwischen KO-Phasen.',
              ),
              const SizedBox(height: 16),
              AdaptiveTileLayout(
                minTileWidth: 220,
                children: [
                  _numberField(_players, 'Anzahl Teilnehmer'),
                  _numberField(
                    _boards,
                    'Anzahl Boards',
                    enabled: !_calculating && !widget.lockBoardCount,
                  ),
                  _numberField(_minimumMatches, 'Mindestspiele / Spieler'),
                ],
              ),
              const SizedBox(height: 12),
              AdaptiveTileLayout(
                minTileWidth: 220,
                children: [
                  _durationOptionCard(
                    key: 'planner-min-duration',
                    icon: Icons.hourglass_top_outlined,
                    title: 'Mindestdauer',
                    value:
                        '${_minHours.text} Std. ${_minMinutes.text.padLeft(2, '0')} Min.',
                    selected: false,
                    onPressed: _pickMinDuration,
                  ),
                  _durationOptionCard(
                    key: 'planner-max-duration',
                    icon: Icons.hourglass_bottom_outlined,
                    title: 'Maximaldauer',
                    value:
                        '${_maxHours.text} Std. ${_maxMinutes.text.padLeft(2, '0')} Min.',
                    selected: false,
                    onPressed: _pickMaxDuration,
                  ),
                  _durationOptionCard(
                    key: 'planner-target-duration',
                    icon: Icons.timer_outlined,
                    title: 'Wunschdauer',
                    value:
                        '${_targetHours.text} Std. ${_targetMinutes.text.padLeft(2, '0')} Min.',
                    selected: _useTargetDuration,
                    onPressed: _pickTargetDuration,
                    enabled: !_considerBestWorstCase,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const ValueKey('planner-best-worst-case'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Best/Worst Case berücksichtigen?'),
                subtitle: const Text(
                  'Prüft das gesamte Zeitfenster (Minimal- bis Maximaldauer) statt nur des Mittelwerts.',
                ),
                value: _considerBestWorstCase,
                onChanged: _calculating
                    ? null
                    : (val) => setState(() {
                        _considerBestWorstCase = val ?? false;
                        if (_considerBestWorstCase) {
                          _useTargetDuration = false;
                          _targetError = null;
                        }
                        _suggestions = null;
                      }),
              ),
              if (_targetError != null || _durationError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 12),
                  child: Text(
                    _targetError ?? _durationError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 12,
                    ),
                  ),
                ),
              const SizedBox(height: 16),

              SportSettingsSection(
                title: 'Turnierformen',
                summary:
                    '${_enabledModes.length} Formen in der Suche berücksichtigt',
                icon: Icons.account_tree_outlined,
                children: [
                  const Text('Berücksichtigte Turnierformen'),
                  const Text(
                    'Die Auswahl gilt für jede Phase. Gruppen-Spielarten können unabhängig von den KO-Phasen gewählt werden.',
                  ),
                  for (final mode
                      in TournamentPlanningRequest.modeLabels.entries)
                    Row(
                      children: [
                        Expanded(
                          child: CheckboxListTile(
                            key: ValueKey('planner-mode-${mode.key}'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(mode.value),
                            value: _enabledModes.contains(mode.key),
                            onChanged: _calculating
                                ? null
                                : (selected) => setState(() {
                                    if (selected == true) {
                                      _enabledModes.add(mode.key);
                                    } else {
                                      _enabledModes.remove(mode.key);
                                    }
                                    _suggestions = null;
                                  }),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.help_outline, size: 20),
                          tooltip: 'Erklärung zur Turnierform',
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: Text(mode.value),
                              content: Text(
                                _modeDescriptions[mode.key] ??
                                    'Keine Beschreibung vorhanden.',
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Schließen'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (_enabledModes.isEmpty)
                    const Text('Bitte mindestens eine Turnierform auswählen.'),
                  if (_requireGroupPhase &&
                      !_enabledModes.any((m) => m.startsWith('groups:')))
                    const Text(
                      'Für die erforderliche Gruppenphase bitte eine Gruppen-Spielart auswählen.',
                    ),
                  const SizedBox(height: 16),
                ],
              ),
              SportSettingsSection(
                key: _structureKey,
                title: 'Aufbau & Gruppen',
                summary:
                    'Bis zu $_maximumStages Phasen · ${_requireGroupPhase ? 'mit Gruppenphase' : 'Gruppenphase optional'}',
                icon: Icons.groups_outlined,
                children: [
                  TextField(
                    key: const ValueKey('planner-maximum-groups'),
                    controller: _maximumGroups,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Gruppenzahl je Gruppenphase',
                      helperText:
                          'Obergrenze je Gruppenphase, keine Pflicht für Gruppen. Leer: gespeicherter Wert. Mindestens 3 Teilnehmer je Gruppe.',
                      helperMaxLines: 3,
                      errorText: _maximumGroupsError,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  SwitchListTile(
                    key: const ValueKey('planner-exact-group-count'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Gruppenzahl exakt begrenzen'),
                    subtitle: const Text(
                      'Wenn aktiviert, wird die eingegebene Gruppenzahl als harte Vorgabe verwendet.',
                    ),
                    value: _exactGroupCount,
                    onChanged: _calculating
                        ? null
                        : (value) => setState(() {
                            _exactGroupCount = value;
                            _suggestions = null;
                          }),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('planner-manual-qualifiers'),
                    controller: _manualQualifiers,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Teilnehmer (Top X / Finalrunde)',
                      helperText:
                          'Anzahl Teilnehmer für die Final-/KO-Phase (z. B. 6 für Top 6 mit Freilosen bei 12 Teilnehmern). Leer: automatisch.',
                      helperMaxLines: 3,
                      errorText: _manualQualifiersError,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    key: const ValueKey('planner-require-groups'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Gruppenphase erforderlich'),
                    value: _requireGroupPhase,
                    onChanged: _calculating
                        ? null
                        : (value) => setState(() {
                            _requireGroupPhase = value;
                            _suggestions = null;
                          }),
                  ),
                  SwitchListTile(
                    key: const ValueKey('planner-consider-knockout'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('KO-Phase berücksichtigen'),
                    subtitle: const Text(
                      'Sucht zuerst nach einer abschließenden, sinnvollen KO-Phase.',
                    ),
                    value: _considerKnockout,
                    onChanged: _calculating
                        ? null
                        : (value) => setState(() {
                            _considerKnockout = value;
                            if (!value) {
                              _enabledModes.removeWhere(
                                (mode) =>
                                    mode.contains('knockout') ||
                                    mode == 'qualification_playoff',
                              );
                            } else if (!_enabledModes.contains(
                              'single_knockout',
                            )) {
                              _enabledModes.add('single_knockout');
                            }
                            _suggestions = null;
                          }),
                  ),
                  const Text(
                    'Nur Vorschläge mit Gruppenphase. Weitere Phasen bleiben möglich.',
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: _maximumStages,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Maximale Phasen',
                      helperText: 'Suche nach Kombinationen aller Turniermodi.',
                      helperMaxLines: 3,
                    ),
                    items: [
                      for (var n = 1; n <= 4; n++)
                        DropdownMenuItem(value: n, child: Text('$n')),
                    ],
                    onChanged: _calculating
                        ? null
                        : (n) => setState(() {
                            _maximumStages = n!;
                            _suggestions = null;
                          }),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('planner-preferred-final-stage'),
                    initialValue: _preferredFinalStage,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Gewünschte letzte Phase',
                      helperText:
                          'Legt fest, mit welchem Format das Turnier enden soll.',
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
                    onChanged: _calculating
                        ? null
                        : (val) => setState(() {
                            _preferredFinalStage = val;
                            _suggestions = null;
                          }),
                  ),
                  if (_preferredFinalStage != null &&
                      _preferredFinalStage!.contains('knockout')) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Optionale Platzierungsspiele',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (
                          var place = 3;
                          place < (int.tryParse(_players.text) ?? 0);
                          place += 2
                        )
                          FilterChip(
                            label: Text('Platz $place'),
                            selected: _knockoutPlacementPlaces.contains(place),
                            onSelected: _calculating
                                ? null
                                : (selected) => setState(() {
                                    if (selected) {
                                      _knockoutPlacementPlaces.add(place);
                                    } else {
                                      _knockoutPlacementPlaces.remove(place);
                                    }
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('planner-knockout-seeding'),
                      initialValue: _knockoutSeedingMode,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Auslosungsmethode',
                        helperText:
                            'Gilt nur für die gewünschte letzte Phase (KO-Phase), nicht für alle ausgewählten Phasen.',
                        helperMaxLines: 2,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: 'cross',
                          child: Text('Setzliste nach Teilnehmerreihenfolge'),
                        ),
                        if (_allowEloSeeding)
                          const DropdownMenuItem(
                            value: 'elo',
                            child: Text('Leistungsbasierte Setzliste (ELO)'),
                          ),
                        const DropdownMenuItem(
                          value: 'manual',
                          child: Text('Manuelle Paarungszuordnung'),
                        ),
                        const DropdownMenuItem(
                          value: 'random',
                          child: Text('Zufallsauslosung beim Turnierstart'),
                        ),
                      ],
                      onChanged: _calculating
                          ? null
                          : (value) {
                              if (value == null) return;
                              setState(() {
                                _knockoutSeedingMode = value;
                                _suggestions = null;
                              });
                            },
                    ),
                  ],
                  if (_enabledModes.contains('kratzer'))
                    DropdownButtonFormField<int>(
                      initialValue: _maximumLives,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Maximale Leben im Kratzer-Modus',
                      ),
                      items: [
                        for (var n = 2; n <= 10; n++)
                          DropdownMenuItem(value: n, child: Text('$n')),
                      ],
                      onChanged: _calculating
                          ? null
                          : (n) => setState(() {
                              _maximumLives = n!;
                              _suggestions = null;
                            }),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
              SportSettingsSection(
                title: 'Spielregeln',
                summary:
                    '${_bestOfLegs == 0 ? 'Spieldistanz egal' : 'Best of $_bestOfLegs Legs'}${_shortenLegsFormat ? ' · kürzen erlaubt' : ' · Verlängerung bevorzugt'} · ${_x01Selection == 'variable_301_501' ? '301 oder 501' : _x01Selection} · ${_checkoutType == 'double_out'
                        ? 'Double Out'
                        : _checkoutType == 'single_out'
                        ? 'Single Out'
                        : _checkoutType == 'master_out'
                        ? 'Master Out'
                        : 'Double In / Double Out'} · ${_allowSets ? 'Legs und Sets' : 'Legs'}',
                icon: Icons.sports_score,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _x01Selection,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'X01-Punktzahl',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: '101', child: Text('101')),
                      DropdownMenuItem(value: '170', child: Text('170')),
                      DropdownMenuItem(value: '201', child: Text('201')),
                      DropdownMenuItem(value: '301', child: Text('301')),
                      DropdownMenuItem(value: '401', child: Text('401')),
                      DropdownMenuItem(value: '501', child: Text('501')),
                      DropdownMenuItem(value: '701', child: Text('701')),
                      DropdownMenuItem(value: '901', child: Text('901')),
                      DropdownMenuItem(
                        value: 'variable_301_501',
                        child: Text('Variabel (301 oder 501)'),
                      ),
                    ],
                    onChanged: (value) => setState(() {
                      _x01Selection = value!;
                      _suggestions = null;
                    }),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _checkoutType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Checkout-Modus',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'double_out',
                        child: Text('Double Out'),
                      ),
                      DropdownMenuItem(
                        value: 'single_out',
                        child: Text('Single Out'),
                      ),
                      DropdownMenuItem(
                        value: 'master_out',
                        child: Text('Master Out'),
                      ),
                      DropdownMenuItem(
                        value: 'double_in_out',
                        child: Text('Double In / Double Out'),
                      ),
                    ],
                    onChanged: (value) => setState(() {
                      _checkoutType = value!;
                      _suggestions = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<int>(
                    key: const ValueKey('planner-best-of-legs'),
                    initialValue: _bestOfLegs,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Spieldistanz (Best of Legs)',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 0,
                        child: Text('Egal (Bo3 und Bo5 bevorzugt)'),
                      ),
                      DropdownMenuItem(
                        value: 1,
                        child: Text('1 Leg (Single Leg)'),
                      ),
                      DropdownMenuItem(
                        value: 3,
                        child: Text('Best of 3 Legs (Standard)'),
                      ),
                      DropdownMenuItem(value: 5, child: Text('Best of 5 Legs')),
                      DropdownMenuItem(value: 7, child: Text('Best of 7 Legs')),
                      DropdownMenuItem(value: 9, child: Text('Best of 9 Legs')),
                      DropdownMenuItem(
                        value: 11,
                        child: Text('Best of 11 Legs'),
                      ),
                    ],
                    onChanged: _calculating
                        ? null
                        : (val) => setState(() {
                            _bestOfLegs = val!;
                            _suggestions = null;
                          }),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    key: const ValueKey('planner-shorten-legs-format'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Spieldistanz verkürzen'),
                    subtitle: const Text(
                      'Nur wenn aktiviert, darf der Planer kürzere Spieldistanzen als in den vorherigen Phasen verwenden.',
                    ),
                    value: _shortenLegsFormat,
                    onChanged: _calculating
                        ? null
                        : (val) => setState(() {
                            _shortenLegsFormat = val;
                            _suggestions = null;
                          }),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    key: const ValueKey('planner-allow-draws'),
                    title: const Text('Unentschieden erlauben'),
                    subtitle: const Text(
                      'Zusätzlich gerade Leg-Längen in Liga-/Gruppenphasen: 1 Punkt je Teilnehmer. KO und Set-Formate benötigen einen Sieger.',
                    ),
                    value: _allowDraws,
                    onChanged: _calculating
                        ? null
                        : (value) => setState(() {
                            _allowDraws = value;
                            _suggestions = null;
                          }),
                  ),
                  SwitchListTile(
                    key: const ValueKey('planner-allow-sets'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Sets in Vorschlägen erlauben'),
                    subtitle: const Text(
                      'Ausgeschaltet: nur Legs. Eingeschaltet: zusätzlich Best of 3 oder 5 Sets.',
                    ),
                    value: _allowSets,
                    onChanged: _calculating
                        ? null
                        : (value) => setState(() {
                            _allowSets = value;
                            _suggestions = null;
                          }),
                  ),
                ],
              ),
              const ExpansionTile(
                title: Text(
                  'So entsteht die Schätzung',
                  style: TextStyle(fontSize: 14),
                ),
                subtitle: Text(
                  'Spieldistanz, Zeitansatz und weitere Phasen',
                  style: TextStyle(fontSize: 12),
                ),
                leading: Icon(Icons.info_outline, size: 20),
                children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Text(
                      'Spätere Phasen bleiben bei gleicher Distanz oder steigen höchstens um eine Best-of-Stufe (Bo3 → Bo5); dies gilt für Legs und Sets. Jede Phase erhält einen eigenen Vorschlag: Best of 1 bis 101 Legs; bei erlaubtem Unentschieden zusätzlich gerade Leg-Längen bis 100 und optional Best of 3 oder 5 Sets. Bei variabler Punktzahl werden 301 und 501 je Phase verglichen. Zeitansatz: Mittelwert aus minimaler und maximaler Anzahl Legs bzw. Sets. Bo3 = 2,5; Bo4 = 3,5; Bo5 = 4; Bo101 = 76. Bo1 = 1.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
              if (_calculating)
                TextButton(
                  onPressed: _cancel,
                  child: const Text('Berechnung abbrechen'),
                ),
              if (_suggestions != null) ...[
                SizedBox(key: _resultsKey, height: 16),
                const Text(
                  'Mehr Boards ändern bei gleichem Turnieraufbau nur die Dauer, nicht die Spielanzahl. Dadurch können andere Gruppenaufteilungen ins Zeitfenster passen und die Vorschläge anders sortiert werden. Bei variabler Punktzahl kann sich auch 301/501 ändern.',
                ),
                const SizedBox(height: 12),
                if (_suggestions!.isEmpty)
                  Text(
                    _requireGroupPhase &&
                            (int.tryParse(_players.text.trim()) ?? 0) < 3
                        ? 'Keine Gruppenaufteilung möglich: Jede Gruppe benötigt mindestens 3 Teilnehmer.'
                        : 'Keine passende Turnierform im gewählten Zeitfenster gefunden. Bitte Dauer anpassen oder weitere Spielarten zulassen.',
                  ),
                PlanningSuggestionList(
                  suggestions: _suggestions!,
                  pageSize: _suggestionPageSize,
                  onSelected: (suggestion) => Navigator.of(
                    context,
                  ).pop(_withKnockoutOptions(suggestion)),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        FilledButton.icon(
          onPressed:
              _calculating ||
                  _enabledModes.isEmpty ||
                  (_requireGroupPhase &&
                      !_enabledModes.any((m) => m.startsWith('groups:')))
              ? null
              : _calculate,
          icon: const Icon(Icons.search),
          label: Text(_calculating ? 'Berechnet …' : 'Vorschläge berechnen'),
        ),

        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
      ],
    ),
  );

  Widget _numberField(
    TextEditingController controller,
    String label, {
    bool enabled = true,
  }) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    enabled: enabled,
    decoration: InputDecoration(
      labelText: label,
      border: const OutlineInputBorder(),
    ),
  );

  TournamentFormatSuggestion _withKnockoutOptions(
    TournamentFormatSuggestion suggestion,
  ) {
    final lastType = suggestion.configurations.isNotEmpty
        ? suggestion.configurations.last.type
        : suggestion.stages.lastOrNull?.type;
    if (lastType == null || !lastType.contains('knockout')) return suggestion;
    final placementPlaces = _knockoutPlacementPlaces.toList()..sort();
    final configurations = List<TournamentStage>.from(
      suggestion.configurations,
    );
    if (configurations.isNotEmpty) {
      final last = configurations.last;
      configurations[configurations.length - 1] = TournamentStage.fromJson({
        ...last.toJson(),
        'placementPlaces': placementPlaces,
        'knockoutSeedingMode': _knockoutSeedingMode,
        'knockoutSlotOrder': const <int?>[],
        'knockoutDrawOnStart': _knockoutSeedingMode == 'random',
      });
    }
    final estimate = const ConfigurationDurationEstimator().preview(
      configurations,
      int.tryParse(_boards.text) ?? 1,
      _planningParameters,
    );
    final effectiveTotalMatches =
        estimate?.totalMatches ?? suggestion.totalMatches;
    final effectiveMinutes = estimate?.minutes ?? suggestion.estimatedMinutes;
    return TournamentFormatSuggestion(
      title: suggestion.title,
      stages: suggestion.stages,
      minimumMatchesPerPlayer: suggestion.minimumMatchesPerPlayer,
      totalMatches: effectiveTotalMatches,
      estimatedMinutes: effectiveMinutes,
      effectiveBoards: suggestion.effectiveBoards,
      participantCount: suggestion.participantCount,
      isClosestAlternative: suggestion.isClosestAlternative,
      qualifiersPerGroup: suggestion.qualifiersPerGroup,
      duration: suggestion.duration,
      boardCount: suggestion.boardCount,
      configurations: configurations,
      stageMatchCounts: suggestion.stageMatchCounts,
      variableMatches: suggestion.variableMatches,
      knockoutPlacementPlaces: placementPlaces,
      knockoutSeedingMode: _knockoutSeedingMode,
      qualityScore: suggestion.qualityScore,
      formatPriority: suggestion.formatPriority,
      groupQualityScore: suggestion.groupQualityScore,
      opponentDiversityScore: suggestion.opponentDiversityScore,
      repeatMatchCount: suggestion.repeatMatchCount,
      playBalanceScore: suggestion.playBalanceScore,
      finalSizeScore: suggestion.finalSizeScore,
      distanceScore: suggestion.distanceScore,
      timeScore: effectiveMinutes.toDouble(),
      deduplicationKey: suggestion.deduplicationKey,
    );
  }
}

class _StageGameFormatSetup extends StatelessWidget {
  const _StageGameFormatSetup({required this.value, required this.onChanged});
  final TournamentGameFormat value;
  final ValueChanged<TournamentGameFormat> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Spielformat',
        style: Theme.of(
          context,
        ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _field(
            width: 160,
            child: DropdownButtonFormField<int>(
              key: ValueKey('x01-${value.x01Score}'),
              initialValue: value.x01Score,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'X01-Punktzahl',
                border: OutlineInputBorder(),
              ),
              items: const [101, 170, 201, 301, 401, 501, 701, 901]
                  .map(
                    (score) =>
                        DropdownMenuItem(value: score, child: Text('$score')),
                  )
                  .toList(),
              onChanged: (score) => _change(x01Score: score),
            ),
          ),
          _field(
            width: 180,
            child: DropdownButtonFormField<String>(
              key: ValueKey('checkout-${value.checkoutType}'),
              initialValue: value.checkoutType,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Checkout',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(
                  value: 'double_out',
                  child: Text('Double Out'),
                ),
                DropdownMenuItem(
                  value: 'single_out',
                  child: Text('Single Out'),
                ),
                DropdownMenuItem(
                  value: 'master_out',
                  child: Text('Master Out'),
                ),
              ],
              onChanged: (checkout) => _change(checkoutType: checkout),
            ),
          ),
          _field(
            width: 145,
            child: DropdownButtonFormField<int>(
              key: ValueKey('legs-${value.bestOfLegs}'),
              initialValue: value.bestOfLegs,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Best of Legs',
                border: OutlineInputBorder(),
              ),
              items:
                  ([
                        ...TournamentGameFormat.supportedBestOfLegs,
                        if (value.bestOfSets == 1)
                          ...TournamentGameFormat.supportedDrawLegs,
                      ]..sort())
                      .map(
                        (legs) => DropdownMenuItem(
                          value: legs,
                          child: Text('$legs Legs'),
                        ),
                      )
                      .toList(),
              onChanged: (legs) => _change(bestOfLegs: legs),
            ),
          ),
          _field(
            width: 180,
            child: DropdownButtonFormField<int>(
              key: ValueKey('sets-${value.bestOfSets}'),
              initialValue: value.bestOfSets,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Best of Sets',
                border: OutlineInputBorder(),
              ),
              items: const [1, 3, 5]
                  .map(
                    (sets) => DropdownMenuItem(
                      value: sets,
                      child: Text(sets == 1 ? 'Nur Legs' : '$sets Sets'),
                    ),
                  )
                  .toList(),
              onChanged: (sets) => _change(bestOfSets: sets),
            ),
          ),
          _field(
            width: 160,
            child: DropdownButtonFormField<bool>(
              key: ValueKey('double-in-${value.doubleIn}'),
              initialValue: value.doubleIn,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Double In',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: false, child: Text('Nein')),
                DropdownMenuItem(value: true, child: Text('Ja')),
              ],
              onChanged: (doubleIn) => _change(doubleIn: doubleIn),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _field({required double width, required Widget child}) =>
      SizedBox(width: width, child: child);
  void _change({
    int? x01Score,
    String? checkoutType,
    int? bestOfLegs,
    int? bestOfSets,
    bool? doubleIn,
  }) => onChanged(
    TournamentGameFormat(
      x01Score: x01Score ?? value.x01Score,
      checkoutType: checkoutType ?? value.checkoutType,
      bestOfLegs:
          bestOfSets != null && bestOfSets > 1 && value.bestOfLegs.isEven
          ? value.bestOfLegs + 1
          : bestOfLegs ?? value.bestOfLegs,
      bestOfSets: bestOfSets ?? value.bestOfSets,
      doubleIn: doubleIn ?? value.doubleIn,
    ),
  );
}
