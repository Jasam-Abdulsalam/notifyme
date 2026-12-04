/// What the add-watch screen reads off a BookMyShow "buytickets" page, as
/// suggestions the user confirms or edits before saving the watch.
class PageInfo {
  const PageInfo({
    required this.url,
    required this.movieTitle,
    required this.format,
    required this.city,
    required this.theatres,
  });

  final Uri url;
  final String movieTitle;

  /// e.g. "IMAX 2D"; empty if the page didn't say.
  final String format;
  final String city;

  /// Theatre lines found on the page, e.g. "Broadway Cinemas: Coimbatore".
  final List<String> theatres;

  /// A page for one movie on one date: `.../buytickets/ET00526290/20261220`.
  static final _watchablePath = RegExp(r'/buytickets/ET\d+/\d{8}/?$');

  static bool isWatchable(Uri? url) =>
      url != null && url.host.endsWith('bookmyshow.com') && _watchablePath.hasMatch(url.path);

  /// JavaScript that collects the raw text [fromPage] needs.
  static const extractJs = r'''
(function () {
  const norm = (s) => (s || '').trim().replace(/\s+/g, ' ');
  const h1 = document.querySelector('h1');
  const text = document.body ? document.body.innerText : '';
  const lines = text.split('\n').map(norm).filter((l) => l.length > 0 && l.length < 90);
  return JSON.stringify({ url: location.href, title: document.title, h1: h1 ? norm(h1.innerText) : '', lines: lines.slice(0, 800) });
})()
''';

  static final _formatToken = RegExp(r'\b(IMAX|4DX|MX4D|ScreenX|ICE|Dolby|EPIQ|P\[XL\]|2D|3D|4D)\b', caseSensitive: false);
  static final _theatreLine = RegExp(r'^[^:]{3,60}: [^:]{2,40}$');
  static final _timeOrRuntime = RegExp(r'\d{1,2}:\d{2}|\b(AM|PM)\b|\d+\s*h(rs?)?\s*\d*\s*m', caseSensitive: false);

  /// Best guesses from the page's text. Never throws; anything not found is
  /// left empty for the user to fill in.
  static PageInfo fromPage({
    required Uri url,
    required String title,
    required String h1,
    required List<String> lines,
  }) {
    final segments = url.pathSegments;
    final moviesAt = segments.indexOf('movies');
    final city = moviesAt >= 0 && moviesAt + 1 < segments.length ? _titleCase(segments[moviesAt + 1]) : '';
    final slug = moviesAt >= 0 && moviesAt + 2 < segments.length ? segments[moviesAt + 2] : '';

    return PageInfo(
      url: url,
      movieTitle: _movieTitle(title, h1, slug),
      format: _format(lines),
      city: city,
      theatres: _theatres(lines),
    );
  }

  /// "Dune: Part Three Movie Showtimes in Coimbatore | …" → "Dune: Part Three".
  static String _movieTitle(String title, String h1, String slug) {
    final fromTitle = RegExp(r'^(.+?)\s+(Movie|Showtimes|Show Timings|Tickets|Book Tickets)\b', caseSensitive: false)
        .firstMatch(title.trim())
        ?.group(1)
        ?.trim();
    if (fromTitle != null && fromTitle.isNotEmpty) return fromTitle;
    if (h1.trim().isNotEmpty && h1.length <= 60) return h1.trim();
    return _titleCase(slug);
  }

  /// The first short line naming a format, e.g. "English • IMAX 2D" → "IMAX 2D".
  static String _format(List<String> lines) {
    for (final line in lines) {
      if (line.length > 40 || !_formatToken.hasMatch(line)) continue;
      final parts = line.split(RegExp(r'\s*[•·|,]\s*'));
      final formats = parts.where(_formatToken.hasMatch).join(' ');
      return formats.isNotEmpty ? formats : line;
    }
    return '';
  }

  /// A line shaped like "Theatre Name: Area" (not a show time or runtime).
  static bool looksLikeTheatre(String line) => _theatreLine.hasMatch(line) && !_timeOrRuntime.hasMatch(line);

  /// Lines shaped like "Theatre Name: Area", minus show times and runtimes.
  static List<String> _theatres(List<String> lines) {
    final found = <String>{};
    for (final line in lines) {
      if (looksLikeTheatre(line)) found.add(line);
      if (found.length == 20) break;
    }
    return found.toList();
  }

  static String _titleCase(String slug) => slug
      .split(RegExp(r'[-_\s]+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
