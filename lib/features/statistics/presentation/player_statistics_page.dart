import 'package:flutter/material.dart';

import '../../../shared/widgets/adaptive_content.dart';
import 'local_player_statistics_page.dart';
import 'player_comparison_page.dart';
import '../../tournaments/data/app_database.dart';
import '../../tournaments/data/tournament_storage.dart';

class PlayerStatisticsPage extends StatefulWidget {
  const PlayerStatisticsPage({
    super.key,
    LocalAppDatabase? database,
    TournamentStorage? tournamentStorage,
  }) : _database = database,
       _tournamentStorage = tournamentStorage;

  final LocalAppDatabase? _database;
  final TournamentStorage? _tournamentStorage;

  @override
  State<PlayerStatisticsPage> createState() => _PlayerStatisticsPageState();
}

class _PlayerStatisticsPageState extends State<PlayerStatisticsPage> {
  late final LocalAppDatabase _database =
      widget._database ?? LocalAppDatabase();
  late final TournamentStorage _tournamentStorage =
      widget._tournamentStorage ?? TournamentStorage();
  late Future<List<PlayerProfile>> _players = _database.loadPlayerProfiles();
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openPlayer(PlayerProfile player) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LocalPlayerStatisticsPage(
          name: player.displayName,
          profileIds: {player.id},
          database: _database,
          tournamentStorage: _tournamentStorage,
        ),
      ),
    );
  }

  void _openComparison() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => const PlayerComparisonPage()),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Spielerstatistiken')),
    body: FutureBuilder<List<PlayerProfile>>(
      future: _players,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return AdaptiveContentList(
            children: [
              const Text('Spielerstatistiken konnten nicht geladen werden.'),
              TextButton(
                onPressed: () =>
                    setState(() => _players = _database.loadPlayerProfiles()),
                child: const Text('Erneut versuchen'),
              ),
            ],
          );
        }
        final profiles = snapshot.data;
        if (profiles == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final players =
            profiles
                .where(
                  (player) =>
                      _query.isEmpty ||
                      player.displayName.toLowerCase().contains(_query),
                )
                .toList()
              ..sort(
                (left, right) => left.displayName.toLowerCase().compareTo(
                  right.displayName.toLowerCase(),
                ),
              );
        return AdaptiveContentList(
          children: [
            Text(
              'Spielerstatistiken',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 8),
            const Text(
              'Alle erfassten Spielerdaten unabhängig von einer Rangliste ansehen. '
              'Im Spielerprofil kannst du nach Jahr und Rangliste filtern.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 360,
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      labelText: 'Teilnehmer suchen',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Suche löschen',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              icon: const Icon(Icons.clear),
                            ),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (value) =>
                        setState(() => _query = value.trim().toLowerCase()),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _openComparison,
                  icon: const Icon(Icons.compare_arrows_outlined),
                  label: const Text('Spieler vergleichen'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (players.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    profiles.isEmpty
                        ? 'Noch keine Teilnehmerprofile vorhanden.'
                        : 'Keine Teilnehmer für „$_query“ gefunden.',
                  ),
                ),
              )
            else
              for (final player in players)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(player.displayName),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _openPlayer(player),
                  ),
                ),
          ],
        );
      },
    ),
  );
}
