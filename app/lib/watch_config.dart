import 'theme/movie_theme.dart';

/// What to watch. Hard-coded for the personal test; later this becomes
/// something the user picks in the app (district, theatre, movie).
class WatchConfig {
  const WatchConfig({
    required this.movieTitle,
    required this.format,
    required this.city,
    required this.theatreName,
    required this.buyTicketsUrl,
    required this.startDate,
    required this.checkEvery,
    required this.theme,
  });

  final String movieTitle;

  /// e.g. "IMAX"
  final String format;
  final String city;

  /// Must appear on a date's page for that date to count as open at this theatre.
  final String theatreName;

  /// BookMyShow "buytickets" URL without the trailing date.
  final String buyTicketsUrl;

  /// A date known to be open (yyyyMMdd). Used to open the page.
  final String startDate;

  final Duration checkEvery;

  /// Colours and drawn art for this movie's screens.
  final MovieTheme theme;

  /// Used in notifications and the log, e.g. "Dune: Part Three (IMAX)".
  String get label => '$movieTitle ($format)';

  Uri urlFor(String dateKey) => Uri.parse('$buyTicketsUrl$dateKey');
}

const kDuneAtBroadway = WatchConfig(
  movieTitle: 'Dune: Part Three',
  format: 'IMAX',
  city: 'Coimbatore',
  theatreName: 'Broadway Cinemas',
  buyTicketsUrl:
      'https://in.bookmyshow.com/movies/coimbatore/dune-part-three/buytickets/ET00526290/',
  startDate: '20261220',
  checkEvery: Duration(minutes: 20),
  theme: kDesertNightTheme,
);
