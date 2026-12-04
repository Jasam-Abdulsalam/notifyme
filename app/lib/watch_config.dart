/// What to watch. Hard-coded for the personal test; later this becomes
/// something the user picks in the app (district, theatre, movie).
class WatchConfig {
  const WatchConfig({
    required this.label,
    required this.theatreName,
    required this.buyTicketsUrl,
    required this.startDate,
    required this.checkEvery,
  });

  /// Shown in the app and in notifications, e.g. "Dune IMAX".
  final String label;

  /// Must appear on a date's page for that date to count as open at this theatre.
  final String theatreName;

  /// BookMyShow "buytickets" URL without the trailing date.
  final String buyTicketsUrl;

  /// A date known to be open (yyyyMMdd). Used to open the page.
  final String startDate;

  final Duration checkEvery;

  Uri urlFor(String dateKey) => Uri.parse('$buyTicketsUrl$dateKey');
}

const kDuneAtBroadway = WatchConfig(
  label: 'Dune: Part Three (IMAX)',
  theatreName: 'Broadway Cinemas',
  buyTicketsUrl:
      'https://in.bookmyshow.com/movies/coimbatore/dune-part-three/buytickets/ET00526290/',
  startDate: '20261220',
  checkEvery: Duration(minutes: 20),
);
