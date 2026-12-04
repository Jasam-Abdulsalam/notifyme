import 'filters.dart';
import 'theme/movie_theme.dart';

/// How a watch tells you a date opened.
enum AlertStyle {
  /// Rings like an alarm clock until stopped, full screen over the lock screen.
  alarm,

  /// A normal (loud) notification.
  notification,
}

/// One thing to watch: a movie, at a theatre, in a format. Saved on the
/// phone by WatchStore; the user adds watches by browsing BookMyShow in the app.
class WatchConfig {
  const WatchConfig({
    required this.id,
    required this.movieTitle,
    required this.format,
    required this.city,
    required this.theatreName,
    required this.pageUrl,
    this.alertStyle = AlertStyle.alarm,
    this.themeId = kDefaultThemeId,
    this.onlyDates = const [],
    this.showsBetween,
  });

  /// Stable id: keys this watch's saved state, seen dates and alarms.
  final String id;

  final String movieTitle;

  /// e.g. "IMAX 2D". May be empty if the page didn't say.
  final String format;
  final String city;

  /// Must appear on a date's page for that date to count as open at this theatre.
  final String theatreName;

  /// A BookMyShow "buytickets" page for one date, as the user found it, e.g.
  /// `.../buytickets/ET00526290/20261220?language=english`. The last path
  /// segment is the date; the query (language, format) is kept.
  final String pageUrl;

  final AlertStyle alertStyle;

  /// Which look this watch's screens use (see kMovieThemes).
  final String themeId;

  /// Only alert for these dates (yyyyMMdd, sorted). Empty: any date.
  final List<String> onlyDates;

  /// Only alert when the theatre has a show in this window. Null: any time.
  final TimeWindow? showsBetween;

  bool wantsDate(String dateKey) => onlyDates.isEmpty || onlyDates.contains(dateKey);

  MovieTheme get theme => kMovieThemes[themeId]?.theme ?? kMovieThemes[kDefaultThemeId]!.theme;

  /// Used in notifications and the log, e.g. "Dune: Part Three (IMAX)".
  String get label => format.isEmpty ? movieTitle : '$movieTitle ($format)';

  /// The date in [pageUrl] (yyyyMMdd), known to be open when the watch was added.
  String get startDate => Uri.parse(pageUrl).pathSegments.last;

  /// The same page for another date.
  Uri urlFor(String dateKey) {
    final uri = Uri.parse(pageUrl);
    final segments = [...uri.pathSegments]..[uri.pathSegments.length - 1] = dateKey;
    return uri.replace(pathSegments: segments);
  }

  WatchConfig copyWith({
    String? movieTitle,
    String? format,
    String? theatreName,
    AlertStyle? alertStyle,
    String? themeId,
    List<String>? onlyDates,
    TimeWindow? Function()? showsBetween,
  }) =>
      WatchConfig(
        id: id,
        movieTitle: movieTitle ?? this.movieTitle,
        format: format ?? this.format,
        city: city,
        theatreName: theatreName ?? this.theatreName,
        pageUrl: pageUrl,
        alertStyle: alertStyle ?? this.alertStyle,
        themeId: themeId ?? this.themeId,
        onlyDates: onlyDates ?? this.onlyDates,
        showsBetween: showsBetween != null ? showsBetween() : this.showsBetween,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'movieTitle': movieTitle,
        'format': format,
        'city': city,
        'theatreName': theatreName,
        'pageUrl': pageUrl,
        'alertStyle': alertStyle.name,
        'themeId': themeId,
        'onlyDates': onlyDates,
        'showsBetween': showsBetween?.toJson(),
      };

  factory WatchConfig.fromJson(Map<String, dynamic> j) => WatchConfig(
        id: j['id'] as String,
        movieTitle: j['movieTitle'] as String,
        format: j['format'] as String? ?? '',
        city: j['city'] as String? ?? '',
        theatreName: j['theatreName'] as String,
        pageUrl: j['pageUrl'] as String,
        alertStyle: AlertStyle.values.asNameMap()[j['alertStyle']] ?? AlertStyle.alarm,
        themeId: j['themeId'] as String? ?? kDefaultThemeId,
        onlyDates: [for (final d in j['onlyDates'] as List? ?? const []) d as String],
        showsBetween: TimeWindow.fromJson(j['showsBetween']),
      );
}

/// The watch from before the app supported several watches. Existing installs
/// get it moved into the watch list (with its saved state) by WatchStore.
const kDuneAtBroadway = WatchConfig(
  id: 'dune-broadway',
  movieTitle: 'Dune: Part Three',
  format: 'IMAX',
  city: 'Coimbatore',
  theatreName: 'Broadway Cinemas',
  pageUrl: 'https://in.bookmyshow.com/movies/coimbatore/dune-part-three/buytickets/ET00526290/20261220',
  themeId: 'desert',
);
