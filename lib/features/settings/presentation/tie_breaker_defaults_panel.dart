import 'package:flutter/material.dart';

import '../../tournaments/application/group_tie_breaker_preferences.dart';
import '../../tournaments/domain/tournament_models.dart';
import '../../tournaments/presentation/widgets/creation/stage_setup_widgets.dart';

class TieBreakerDefaultsPanel extends StatefulWidget {
  const TieBreakerDefaultsPanel({super.key, this.showTitle = true});

  final bool showTitle;

  @override
  State<TieBreakerDefaultsPanel> createState() =>
      _TieBreakerDefaultsPanelState();
}

class _TieBreakerDefaultsPanelState extends State<TieBreakerDefaultsPanel> {
  final _preferences = GroupTieBreakerPreferences();
  List<String> _groupTieBreakers = List<String>.from(defaultGroupTieBreakers);
  List<String> _swissTieBreakers = List<String>.from(defaultSwissTieBreakers);
  Set<String> _activeGroup = defaultGroupTieBreakers.toSet();
  Set<String> _activeSwiss = defaultSwissTieBreakers.toSet();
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
      final saved = await Future.wait([
        _preferences.load(),
        _preferences.load(swiss: true),
        _preferences.loadActive(),
        _preferences.loadActive(swiss: true),
      ]);
      if (!mounted) return;
      setState(() {
        _groupTieBreakers = List<String>.from(saved[0]);
        _swissTieBreakers = List<String>.from(saved[1]);
        _activeGroup = saved[2].toSet();
        _activeSwiss = saved[3].toSet();
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _error =
            'Standard-Tie-Breaker konnten nicht geladen werden: $error',
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setDefaultActive(
    String id,
    bool active, {
    bool swiss = false,
  }) async {
    final previous = Set<String>.from(swiss ? _activeSwiss : _activeGroup);
    final updated = Set<String>.from(previous);
    if (active) {
      updated.add(id);
    } else {
      updated.remove(id);
    }
    setState(() {
      if (swiss) {
        _activeSwiss = updated;
      } else {
        _activeGroup = updated;
      }
      _saving = true;
      _error = null;
    });
    try {
      await _preferences.saveActive(updated.toList(), swiss: swiss);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (swiss) {
          _activeSwiss = previous;
        } else {
          _activeGroup = previous;
        }
        _error = 'Standardaktivierung konnte nicht gespeichert werden: $error';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _move(int index, int direction, {bool swiss = false}) async {
    final current = swiss ? _swissTieBreakers : _groupTieBreakers;
    final nextIndex = index + direction;
    if (nextIndex < 0 || nextIndex >= current.length || _loading || _saving) {
      return;
    }
    final previous = List<String>.from(current);
    final updated = List<String>.from(current);
    final value = updated.removeAt(index);
    updated.insert(nextIndex, value);
    setState(() {
      if (swiss) {
        _swissTieBreakers = updated;
      } else {
        _groupTieBreakers = updated;
      }
      _saving = true;
      _error = null;
    });
    try {
      await _preferences.save(updated, swiss: swiss);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (swiss) {
          _swissTieBreakers = previous;
        } else {
          _groupTieBreakers = previous;
        }
        _error =
            'Standard-Tie-Breaker konnten nicht gespeichert werden: $error';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Alle verfügbaren Kriterien sind enthalten. Hier legst du nur ihre Reihenfolge fest; in einzelnen Turnierphasen kannst du Kriterien weiterhin hinzufügen oder entfernen.',
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error case final error?) ...[
          const SizedBox(height: 12),
          SelectableText(
            error,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
          TextButton(onPressed: _load, child: const Text('Erneut laden')),
        ],
        const SizedBox(height: 12),
        const Text(
          'Gruppenphasen',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        GroupTieBreakerSetup(
          tieBreakers: _groupTieBreakers,
          allowSelectionChanges: false,
          defaultActiveTieBreakers: _activeGroup,
          onDefaultActiveChanged: (id, active) => _setDefaultActive(id, active),
          onMoveTieBreaker: _move,
        ),
        const SizedBox(height: 16),
        const Text(
          'Swiss-Phasen',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        GroupTieBreakerSetup(
          tieBreakers: _swissTieBreakers,
          swiss: true,
          allowSelectionChanges: false,
          defaultActiveTieBreakers: _activeSwiss,
          onDefaultActiveChanged: (id, active) =>
              _setDefaultActive(id, active, swiss: true),
          onMoveTieBreaker: (index, direction) =>
              _move(index, direction, swiss: true),
        ),
      ],
    );
    if (!widget.showTitle) return content;
    return ExpansionTile(
      leading: const Icon(Icons.rule_folder_outlined),
      title: const Text('Tie Breaker Standardwerte'),
      subtitle: const Text(
        'Reihenfolge der Tabellenwertung für Gruppen- und Swiss-Phasen festlegen.',
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [content],
    );
  }
}
