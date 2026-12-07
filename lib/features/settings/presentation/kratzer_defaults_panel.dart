import 'package:flutter/material.dart';

import '../../tournaments/domain/tournament_models.dart';
import '../data/kratzer_defaults_storage.dart';

class KratzerDefaultsPanel extends StatefulWidget {
  const KratzerDefaultsPanel({super.key});

  @override
  State<KratzerDefaultsPanel> createState() => _KratzerDefaultsPanelState();
}

class _KratzerDefaultsPanelState extends State<KratzerDefaultsPanel> {
  final _storage = const KratzerDefaultsStorage();
  KratzerDefaults _defaults = const KratzerDefaults();
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final defaults = await _storage.load();
      if (!mounted) return;
      setState(() {
        _defaults = defaults;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            'Kratzer-Standardwerte konnten nicht geladen werden: $error';
      });
    }
  }

  Future<void> _update(KratzerDefaults defaults) async {
    setState(() {
      _defaults = defaults;
      _saving = true;
    });
    try {
      await _storage.save(defaults);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Standardwert konnte nicht gespeichert werden: $error'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _updateFormat(
    TournamentGameFormat Function(TournamentGameFormat) change,
  ) {
    _update(_defaults.copyWith(gameFormat: change(_defaults.gameFormat)));
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ExpansionTile(
      key: const ValueKey('kratzer-defaults'),
      title: const Text('Kratzer-Einstellungen'),
      subtitle: const Text('Startwerte für neue Kratzer-Turniere'),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        if (_loading) const LinearProgressIndicator(),
        if (_loadError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _loadError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_saving) const LinearProgressIndicator(),
        DropdownButtonFormField<KratzerPairingMode>(
          key: ValueKey('kratzer-default-mode-${_defaults.pairingMode.name}'),
          initialValue: _defaults.pairingMode,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Spielplanmodus'),
          items: const [
            DropdownMenuItem(
              value: KratzerPairingMode.dynamicMix,
              child: Text('Dynamisch mischen'),
            ),
            DropdownMenuItem(
              value: KratzerPairingMode.balanced,
              child: Text('Teilnehmer mit gleichem Lebensstand bevorzugen'),
            ),
            DropdownMenuItem(
              value: KratzerPairingMode.groupsUntilElimination,
              child: Text(
                'Gruppen bis zum Ausscheiden eines Spielers beibehalten',
              ),
            ),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _update(_defaults.copyWith(pairingMode: value));
                  }
                },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          key: ValueKey('kratzer-default-lives-${_defaults.startingLives}'),
          initialValue: _defaults.startingLives,
          decoration: const InputDecoration(labelText: 'Startleben'),
          items: [
            for (var value = 2; value <= 10; value++)
              DropdownMenuItem(value: value, child: Text('$value Leben')),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _update(_defaults.copyWith(startingLives: value));
                  }
                },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int?>(
          key: ValueKey('kratzer-default-board-${_defaults.playersPerBoard}'),
          initialValue: _defaults.playersPerBoard,
          decoration: const InputDecoration(labelText: 'Teilnehmer pro Board'),
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Automatisch'),
            ),
            for (var value = 2; value <= 6; value++)
              DropdownMenuItem<int?>(
                value: value,
                child: Text('$value Teilnehmer'),
              ),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) => _update(
                  _defaults.copyWith(
                    playersPerBoard: value,
                    resetPlayersPerBoard: value == null,
                  ),
                ),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<KratzerLifeDisplayStyle>(
          key: ValueKey(
            'kratzer-default-life-style-${_defaults.lifeDisplayStyle.name}',
          ),
          initialValue: _defaults.lifeDisplayStyle,
          decoration: const InputDecoration(labelText: 'Lebensanzeige'),
          items: const [
            DropdownMenuItem(
              value: KratzerLifeDisplayStyle.minimalist,
              child: Text('Minimalistisch'),
            ),
            DropdownMenuItem(
              value: KratzerLifeDisplayStyle.hearts,
              child: Text('Herzen'),
            ),
            DropdownMenuItem(
              value: KratzerLifeDisplayStyle.scratches,
              child: Text('Kratzer'),
            ),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _update(_defaults.copyWith(lifeDisplayStyle: value));
                  }
                },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<KratzerTieBehavior>(
          key: ValueKey('kratzer-default-tie-${_defaults.tieBehavior.name}'),
          initialValue: _defaults.tieBehavior,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Verhalten bei Gleichstand',
          ),
          items: const [
            DropdownMenuItem(
              value: KratzerTieBehavior.allPlayersWithHighestScore,
              child: Text(
                'Alle Spieler mit höchster Punktzahl erhalten Kratzer',
              ),
            ),
            DropdownMenuItem(
              value: KratzerTieBehavior.lastPlayerWithHighestScore,
              child: Text(
                'Letzter Spieler mit identischer Punktzahl erhält Kratzer',
              ),
            ),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _update(_defaults.copyWith(tieBehavior: value));
                  }
                },
        ),
        const Divider(height: 24),
        Text('Spielformat', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          key: ValueKey(
            'kratzer-default-score-${_defaults.gameFormat.x01Score}',
          ),
          initialValue: _defaults.gameFormat.x01Score,
          decoration: const InputDecoration(labelText: 'Punktzahl'),
          items: const [101, 170, 201, 301, 401, 501, 701, 901]
              .map(
                (value) =>
                    DropdownMenuItem(value: value, child: Text('$value')),
              )
              .toList(),
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _updateFormat(
                      (format) => TournamentGameFormat(
                        x01Score: value,
                        checkoutType: format.checkoutType,
                        doubleIn: format.doubleIn,
                        bestOfLegs: format.bestOfLegs,
                        bestOfSets: format.bestOfSets,
                      ),
                    );
                  }
                },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          key: ValueKey(
            'kratzer-default-checkout-${_defaults.gameFormat.checkoutType}',
          ),
          initialValue: _defaults.gameFormat.checkoutType,
          decoration: const InputDecoration(labelText: 'Ausmachen'),
          items: const [
            DropdownMenuItem(value: 'single_out', child: Text('Single Out')),
            DropdownMenuItem(value: 'double_out', child: Text('Double Out')),
            DropdownMenuItem(value: 'master_out', child: Text('Master Out')),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _updateFormat(
                      (format) => TournamentGameFormat(
                        x01Score: format.x01Score,
                        checkoutType: value,
                        doubleIn: format.doubleIn,
                        bestOfLegs: format.bestOfLegs,
                        bestOfSets: format.bestOfSets,
                      ),
                    );
                  }
                },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Double In'),
          value: _defaults.gameFormat.doubleIn,
          onChanged: _loading || _saving
              ? null
              : (value) => _updateFormat(
                  (format) => TournamentGameFormat(
                    x01Score: format.x01Score,
                    checkoutType: format.checkoutType,
                    doubleIn: value,
                    bestOfLegs: format.bestOfLegs,
                    bestOfSets: format.bestOfSets,
                  ),
                ),
        ),
        DropdownButtonFormField<int>(
          key: ValueKey(
            'kratzer-default-legs-${_defaults.gameFormat.bestOfLegs}',
          ),
          initialValue: _defaults.gameFormat.bestOfLegs,
          decoration: const InputDecoration(labelText: 'Best of Legs'),
          items:
              ([
                    ...TournamentGameFormat.supportedBestOfLegs,
                    if (_defaults.gameFormat.bestOfSets == 1)
                      ...TournamentGameFormat.supportedDrawLegs,
                  ]..sort())
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(
                        TournamentGameFormat.supportedDrawLegs.contains(
                                  value,
                                ) &&
                                _defaults.gameFormat.bestOfSets == 1
                            ? '$value Legs · Unentschieden möglich'
                            : 'Best of $value Legs',
                      ),
                    ),
                  )
                  .toList(),
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _updateFormat(
                      (format) => TournamentGameFormat(
                        x01Score: format.x01Score,
                        checkoutType: format.checkoutType,
                        doubleIn: format.doubleIn,
                        bestOfLegs: value,
                        bestOfSets: format.bestOfSets,
                      ),
                    );
                  }
                },
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          key: ValueKey(
            'kratzer-default-sets-${_defaults.gameFormat.bestOfSets}',
          ),
          initialValue: _defaults.gameFormat.bestOfSets,
          decoration: const InputDecoration(labelText: 'Best of Sets'),
          items: [
            for (final value in [1, 3, 5])
              DropdownMenuItem(
                value: value,
                child: Text(value == 1 ? 'Nur Legs' : 'Best of $value Sets'),
              ),
          ],
          onChanged: _loading || _saving
              ? null
              : (value) {
                  if (value != null) {
                    _updateFormat(
                      (format) => TournamentGameFormat(
                        x01Score: format.x01Score,
                        checkoutType: format.checkoutType,
                        doubleIn: format.doubleIn,
                        bestOfLegs: format.bestOfLegs,
                        bestOfSets: value,
                      ),
                    );
                  }
                },
        ),
      ],
    ),
  );
}
