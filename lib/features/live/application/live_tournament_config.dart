/// Public viewer URLs and legacy storage paths.
class LiveTournamentConfig {
  const LiveTournamentConfig._();

  static const channel = 'verein-live';
  static const bucket = 'live-tournament';
  static const viewerObject = '$channel/index.html';
  static const payloadObject = '$channel/latest.json';

  static const projectUrl = 'https://rbcsrqisbuutnnxpmcvp.supabase.co';
  static const viewerUrl = 'https://mstel.github.io/localDartTournament/live/';
  static const viewerStorageUrl =
      '$projectUrl/storage/v1/object/public/$bucket/$viewerObject';
  static const payloadUrl =
      '$projectUrl/storage/v1/object/public/$bucket/$payloadObject';

  static String viewerUrlFor({
    required String publicationId,
    required String publicApiKey,
  }) => Uri.parse(viewerUrl)
      .replace(
        queryParameters: {'publication': publicationId, 'apikey': publicApiKey},
      )
      .toString();
}
