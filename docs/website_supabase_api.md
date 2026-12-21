# Website read-only API

For compatibility, the app continues to publish the version-1 full read model
alongside its existing private workspace backup. That model contains the
active player catalog (names, nickname, city and country), yearless birthday
month/day, external player service IDs, configured ranking names and computed
standings, per-player statistics, best performances, calendar events, and
completed tournaments. Other darts setup details are omitted.
Achievement-enabled rankings also include each eligible catalog player's level,
experience progress, and achievement states in `rankingAchievements`.
Completed tournament records retain their stored result and imported-archive
data; unfinished tournaments and the full workspace backup are not included.

The website reads the model through the `website-read-model` Supabase Edge
Function. It accepts `GET` only and requires a valid Supabase user access token.
The function uses the caller's JWT and the existing owner-folder Storage RLS
policy to read only
objects under `dart-app-backups/<authenticated-user-id>/`. It does not use a
service-role key or perform database/storage writes. Anonymous requests are
rejected. The app publishes the full `website-read-model.json` and compact
`website-tournament-index.json` for version-1 compatibility, plus independent
version-2 resources. New consumers should use the version-2 route, which reads
only the requested resource or tournament page from Storage.

Use
`GET /functions/v1/website-read-model?version=2&resource=tournaments&page=1`
to load up to ten completed tournament summaries. Increase the 1-based page
number to load the next page. Version-2 reads require a resource name. Invalid
resource/page combinations return `400`; a resource not yet published returns
`404`. Empty tournament data is published as an empty page 1 with
`hasMore: false`.

The version-1 route remains available:
`GET /functions/v1/website-read-model?view=tournaments&page=1` still reads its
compact index and falls back to the full v1 object for accounts that have not
published the index. Requests without a view or version parameter retain the
legacy full v1 response.

## Deploy

1. Confirm that the private `dart-app-backups` bucket and its owner-folder
   Storage policies from `supabase/fresh_sync_schema.sql` are installed in the
   same Supabase project as the app. Do not make this bucket public.
2. Deploy the read-only function from the repository root:

   ```powershell
   supabase functions deploy website-read-model
   ```

   The repository config enables JWT verification. The function uses Supabase's
   `SUPABASE_URL` and `SUPABASE_ANON_KEY`; no secret key needs to be configured
   in Astro or the Flutter app. This deployment is separate from the homepage
   pipeline and from **Jetzt abgleichen** in the app; deploy the function when
   its code or the published resource schema changes.
3. Install this app update. After the operator logs in, use **Jetzt abgleichen**
   in **Einstellungen → Daten** to publish the read model alongside the private
   backup. An existing account with an existing backup publishes it on its next
   manual app synchronization; local data and the existing backup are not
   migrated, replaced or deleted by this feature.
4. Verify the endpoint with the operator's short-lived access token. A logged
   out request must return `401`; before the first publication an authenticated
   request returns `404`; after sync the legacy request returns a document with
   `schemaVersion: 1` and a v2 resource request returns `schemaVersion: 2` and
   the matching `resource`. Tournament requests return at most ten summaries
   and a `tournamentPage` object containing `page`, `pageSize`, `total`, and
   `hasMore`.

## Astro server-side use

Keep the login and data fetch on the Astro server. Use the authenticated
Supabase session from the server request, and only fetch the API after checking
that session. Do not prerender protected pages, expose the access token to
client-side JavaScript, place credentials in page HTML, or use a service-role
key. The browser should receive rendered page data only after the server has
confirmed the user's session.

Example server-side request for one resource (choose the resource needed by
the current server-rendered page) after the Astro Supabase integration has
resolved the current user session:

```ts
const session = await getAuthenticatedSession(Astro);
if (!session) return Astro.redirect('/login');

const resource = 'players';
const response = await fetch(
  `${import.meta.env.SUPABASE_URL}/functions/v1/website-read-model?version=2&resource=${resource}`,
  {
    headers: {
      apikey: import.meta.env.SUPABASE_PUBLISHABLE_KEY,
      Authorization: `Bearer ${session.access_token}`,
    },
  },
);
if (!response.ok) throw new Error(`Website data API returned ${response.status}`);
const pageData = await response.json();
```

`getAuthenticatedSession` above stands for the session helper provided by the
Astro project's Supabase SSR integration; this repository does not include or
modify that separate website project. Render `pageData` in server-rendered
pages only, and leave tournament administration and write actions in the app.
The API response is privately cacheable for 60 seconds and is varied by the
authorization header.

## Response contract, schema version 2

- `generatedAt`: UTC timestamp of the last generated snapshot.
- `players`: `{ id, firstName, lastName, fullName, nickname, birthMonthDay,
  country, city, autodartsName, scoliaId, threeKDartsId, createdAt }`.
  `id` is the stable local player-profile ID. The three external IDs and
  `birthMonthDay` are nullable and are `null` when unset. `birthMonthDay` is
  `MM-DD`; any year entered in an older profile value is deliberately removed.
- `calendarEvents`: stable, read-only records with
  `{ id, kind, eventType, title, date, monthDay, recurrence, playerId,
  sourceId, showHomeReminder, reminderStart, reminderEnd,
  reminderStartOffsetDays, reminderEndOffsetDays, description }`.
  `kind` identifies the producer (`event`, `birthday`, or `tournament`);
  `eventType` is the user-facing category (`event`, `birthday`, or `other`).
  `date` is a local date-only `YYYY-MM-DD` for one-time, weekly, and monthly
  events; it is the recurrence anchor for weekly and monthly events.
  `monthDay` is `MM-DD` for yearly events; the other date field is `null`.
  Date-only values have no timezone or time-of-day. Weekly events recur on the
  anchor weekday. Monthly events recur on the anchor day number and skip months
  without that day. Yearly events recur on the same month/day; dates invalid in
  a year (for example February 29 in a non-leap year) are skipped. `playerId`
  and `sourceId` are nullable stable
  local IDs. Calendar events include `description` (an empty string when
  absent), `showHomeReminder`, and nullable date-only reminder bounds for
  one-time events. Recurring events additionally publish nullable integer
  reminder offsets in days relative to their occurrence; birthday reminders
  default to -14 and +14 days. Clients must not infer that a record is a public event:
  this resource is available only through the authenticated, read-only
  internal API. The producer emits birthdays for active catalog profiles and
  events for stored tournaments with a scheduled date or a recorded start or
  finish date; it does not infer a date from creation time. User-managed
  calendar events use a stable `event:`-prefixed ID and their local event ID
  in `sourceId`.
- `rankings`: `{ id, name, type }`, where type is `elo` or `series`.
- `rankingStandings`: `{ rankingId, entries }`; entry fields vary by ranking type
  and include the position and player ID/name.
- `eloHistory`: one public record per ELO-ranked player per completed tournament:
  `{ rankingId, playerId, tournamentId, tournamentName, occurredAt,
  ratingAfter, delta }`. `ratingAfter` is the player's final rating after that
  tournament, `delta` is the net rating change across its matches and decay
  events, and `occurredAt` is the UTC timestamp of the last history event in
  that tournament. Records are chronological. This additive field is included
  in the version-2 rankings resource; it is not inferred from current
  standings.
- `rankingAchievements`: one record per achievement-enabled ranking, with its
  ID, name, type, and eligible catalog players. Each player record contains
  their level/experience progress and achievement definitions, values, status,
  completion state, experience value, and unlock timestamp. Only players
  assigned to that ranking are included; do not display achievement data when
  no ranking is selected.
- `statistics`: `{ playerId, tournaments, matches, wins, losses, draws,
  tournamentWins, legsWon, legsLost, legsDrawn, setsWon, setsLost, currentForm }`.
  `currentForm` contains `weightedLegs`, `scoring`, `average`, and `checkoutQuote`
  for the most recent 100 weighted legs, limited to completed calendar months.
- `playerStatisticsByFilter`: one record per player, year, and ranking filter.
  `rankingId: null` means all completed tournaments in that year, including
  friendlies and tournaments not assigned to a ranking. A non-null `rankingId`
  includes only tournaments assigned to that ranking and eligible by its date
  rules. Records include match/tournament results, win rates, and counts by
  best-performance type.
- `clubStatisticsByFilter`: one annual club recap per ranking filter. A null
  `rankingId` covers all tournaments and imported monthly performance; a
  non-null ID limits tournament-result totals to that ranking. These records
  include tournament counts, monthly tournament counts, and player totals.
  The independent `monthlyClubPerformance` and `monthlyPerformance` fields
  remain year-based and are identical regardless of ranking selection.
  `year` and `rankingId` are explicit, so consumers can expose independent
  year/ranking selectors without inferring membership from current standings.
- `currentForm`: one `{ playerId, weightedLegs, scoring, average, checkoutQuote }`
  record per player, also available independently in the version-2 performance
  resource.
- `playerSpider`: comparative performance values. The `bestPerformances` count
  remains the actual total; `bestPerformanceRate` is the actual count divided
  by expected count at the cohort's average per participation, expressed as a
  percentage. The full read model's cohort covers completed tournaments across
  all rankings; the in-app player comparison uses the selected year but does
  not change when the ranking selector changes. The chart maps 0% to the
  center, 100% to the mean ring and clamps the plotted radius at 200%, while
  retaining the actual percentage as its value.
- `bestPerformances`: best-performance records with the corresponding `playerId`.
  Records also contain `tournamentId` and `tournamentName` so the website can
  link each occurrence to its tournament. Repeated performances in one
  tournament remain separate records.
  The `type` is `bigFish170`, `score171Plus`, `score180`, `highFinish`,
  `bullseyeFinish`, or `shortLeg`; Bullseye finish records may include a
  user-entered `details` string. Legacy `score170` records are exposed as
  `score171Plus`.
- `completedTournaments`: app tournament JSON objects with a non-null finish
  timestamp. Reopened tournaments are excluded until finalized again. Each
  entry also contains additive winner/detail-view fields: nullable `winnerId`
  (catalog profile ID, when the winner is a catalog player) and `winnerName`,
  plus `phaseKinds` and `phaseViews` derived from the completed run stages.
  `phaseKinds` is a compact string list with `table` (group/round-robin or
  Swiss standings), `knockout` (KO bracket) and `kratzer` (KO with lives).
  `phaseViews` is the ordered list of detail views:
  `{ index, name, type, stageKind, playType, groups?, rounds?,
  placementMatches?, eliminationLossLimit?, livesRemaining? }`.
  Table views include `groups` with standings and matches; KO views include
  `rounds`, `placementMatches` and `eliminationLossLimit` (kratzer views also
  include `livesRemaining`). These fields are derived from the stored
  tournament; clients do not need to reconstruct brackets or standings.

The endpoint accepts legacy schema-version-1 read models and continues to
serve them as version 1. Version 2 read models include current-form statistics
and are returned as version 2.

## Tournament page response

The `view=tournaments` response keeps `schemaVersion` and `generatedAt`, and
contains only compact entries in `completedTournaments`: `id`, `name`,
`finishedAt`, `startedAt`, `createdAt`, `playerCount`, `matchCount`, `mode`,
`hasImportedArchive`, and the additive `winnerId`, `winnerName`, and
`phaseKinds`. The full `phaseViews` detail list is not part of the compact
index or the v2 tournament pages; load the full read model document for that.
Winner fields are `null` when no winner can be derived. `tournamentPage` contains the
requested `page`, the fixed `pageSize` of 10, the total number of completed
tournaments, and `hasMore`.

## Version-2 resource contract

Request one resource per call. `version=2` and `resource` are required;
`page` is accepted only for `tournaments`.

| Request | Response data |
| --- | --- |
| `?version=2&resource=players` | `players` |
| `?version=2&resource=calendar` | `calendarEvents` |
| `?version=2&resource=rankings` | `rankings`, `rankingStandings` |
| `?version=2&resource=statistics` | `statistics`, `playerStatisticsByFilter`, `clubStatisticsByFilter`, `bestPerformances`, `currentForm` |
| `?version=2&resource=performance` | `monthlyPerformance`, `monthlyClubPerformance`, `winRateSeries`, `clubWinRateSeries`, `importedMonthlyStatistics`, `currentForm` |
| `?version=2&resource=achievements` | `rankingAchievements` |
| `?version=2&resource=tournaments&page=N` | One page of `completedTournaments` and `tournamentPage` |

Every response has `schemaVersion: 2`, `resource`, and `generatedAt`. A
resource response contains only its listed data keys; the endpoint reads and
validates exactly the corresponding Storage object. Tournament pages are
pre-sliced and persisted separately, so a page request does not download the
index or any other tournament page. Pages contain at most ten summaries. An
empty tournament collection is represented by page 1 with an empty list.

The `players` and `calendar` resources are authenticated internal read-only
data. They must not be exposed through an unauthenticated/public route. Their
fields are additive within resource schema version 2; consumers should handle
nullable optional profile data and unknown future `kind` values.

`monthlyPerformance` contains one row per player/month across manually
maintained performance and imported historical aggregates:
`playerId`, `period` (`YYYY-MM`), `year`, `month`, `matches`, `wins`, `losses`,
`winRate`, `weightedLegs`, `scoring`, `average`, and `checkoutQuote` (the app's
stored checkout-rate percentage). `wins` and `losses` are derived from
completed tournament match results for that player and month (draws are
possible but have no separate field here); `winRate` is the percentage of
matches won, or `0` when there are no matches. Imported aggregates are
authoritative when both sources contain the same player and month. Nullable
performance values stay null; no other values are inferred from tournament
results. Profile-private details appear only in the independently requested
`players` resource.

`monthlyClubPerformance` contains one row per month across all catalog players:
`year`, `month`, `period`, `matches`, `wins`, `losses`, `winRate`,
`weightedLegs`, `scoring`, `average`, and `checkoutQuote`. Match and leg totals
are divided by two because each recorded match/leg is represented for both
players. Scoring, average, and checkout quote are weighted by the source leg
counts. Imported monthly data is combined with manually maintained monthly data
using the same player/month precedence as `monthlyPerformance`.

`winRateSeries` and `clubWinRateSeries` are additive, chart-ready projections
of `monthlyPerformance` and `monthlyClubPerformance`. Each point contains
`period`, `year`, `month`, `matches`, `wins`, `losses`, and `winRate`;
player points also contain `playerId`, while aggregated club points omit it.
They repeat no additional data and can be ignored by clients that already
render the monthly objects. Existing monthly fields are retained unchanged.

`importedMonthlyStatistics` exposes the imported Excel-backed table without
aggregation or field renaming: each row contains `playerId`,
`sourcePlayerName`, `period`, `year`, `month`, `threeDartAverage`,
`firstNineAverage`, nullable `checkoutPercentage`, `legs`, and `matches`.
This preserves each stored player/month record 1:1 for clients that need the
original data rather than the combined performance view.

`currentForm` contains one record per player with the metrics calculated over
up to the latest 100 weighted legs. Monthly statistics are weighted by their
leg counts, and the current, incomplete calendar month is excluded. Metrics
remain null when no values have been recorded for them.

`rankingAchievements` in the achievements resource contains one entry for each
ranking with achievements enabled. Each entry has `rankingId`, `rankingName`,
`rankingType`, and `players`. A player contains `playerId`, `playerName`,
`level`, `totalExperiencePoints`, `levelEligibleExperiencePoints`,
`levelStartExperiencePoints`, `nextLevelExperiencePoints`,
`experiencePointsToNextLevel`, `levelProgress`, and `achievements`. Each
achievement contains `id`, `name`, `description`, `category`, `currentValue`,
`target`, `status`, `isCompleted`, `experiencePoints`,
`contributesToLevel`, and nullable `unlockedAt`. The app calculates and
refreshes this data during publication; the website does not need to implement
achievement rules or calculate progress.

### Compatibility and migration

The endpoint remains compatible with existing v1 full read-model snapshots;
new synchronizations publish schema version 2. Winner, phase-view and
win-rate-series fields are additive: schema versions (`2` for the full model
and resources, `1` for the tournament index) are unchanged, and older snapshots
without these fields still validate. No local records
or existing backups are migrated or removed. Existing
accounts publish the additional objects on their next synchronization. The
homepage can migrate resource by resource in its separate project, then stop
requesting the v1 full document when ready. Do not remove v1 objects or change
the default route until that consumer migration has been coordinated. Future
incompatible resource changes must increment the resource schema version and
keep the legacy v1 route available for the compatibility period.
