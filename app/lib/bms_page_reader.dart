import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'filters.dart';

/// One date cell from BookMyShow's date strip.
class DateCell {
  const DateCell({required this.dateKey, required this.label, required this.open});

  /// yyyyMMdd, same format as the URL.
  final String dateKey;

  /// As shown on the page, e.g. "MON 21 DEC".
  final String label;

  /// Closed dates are grey and show a "not-allowed" cursor.
  final bool open;

  /// "21 DEC"
  String get shortLabel => label.split(' ').skip(1).join(' ');

  Map<String, dynamic> toJson() => {'dateKey': dateKey, 'label': label, 'open': open};
  factory DateCell.fromJson(Map<String, dynamic> j) =>
      DateCell(dateKey: j['dateKey'] as String, label: j['label'] as String, open: j['open'] as bool);
}

/// What the page looked like after loading.
class PageSnapshot {
  const PageSnapshot({
    required this.url,
    required this.blocked,
    required this.theatreFound,
    required this.dates,
    this.showtimes = const [],
  });

  final String url;

  /// Cloudflare block or "are you human" page.
  final bool blocked;
  final bool theatreFound;
  final List<DateCell> dates;

  /// Show times listed for the theatre on this page (minutes after midnight).
  /// Empty if none or if they couldn't be read.
  final List<DayMinutes> showtimes;

  List<DateCell> get openDates => dates.where((d) => d.open).toList();
}

class PageLoadException implements Exception {
  PageLoadException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Loads BookMyShow pages in an off-screen ("headless") browser view, so it
/// works while the app is closed, and reads the date strip.
///
/// It doesn't try to hide itself or get past blocks: if the site shows a block
/// or challenge page, it reports `blocked` and the caller stops.
class BmsPageReader {
  /// Same size as a phone screen, so BookMyShow serves the mobile layout we tested.
  static const _viewSize = Size(412, 915);

  Future<PageSnapshot> load(Uri url, {required String theatreName}) async {
    final loaded = Completer<InAppWebViewController>();
    final view = HeadlessInAppWebView(
      initialSize: _viewSize,
      initialUrlRequest: URLRequest(url: WebUri.uri(url)),
      initialSettings: InAppWebViewSettings(javaScriptEnabled: true),
      onLoadStop: (controller, _) {
        if (!loaded.isCompleted) loaded.complete(controller);
      },
      onReceivedError: (controller, request, error) {
        if ((request.isForMainFrame ?? true) && !loaded.isCompleted) {
          loaded.completeError(PageLoadException('Page failed to load: ${error.description}'));
        }
      },
    );

    try {
      await view.run();
      final controller = await loaded.future.timeout(
        const Duration(seconds: 45),
        onTimeout: () => throw PageLoadException('Page took too long to load'),
      );

      // Dates are filled in by JavaScript after load: wait up to ~15 s for them.
      Map<String, dynamic> data = {};
      for (var i = 0; i < 15; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        data = await _inspect(controller, theatreName);
        if (data['blocked'] == true || (data['dates'] as List).isNotEmpty) break;
      }

      final urlDate = url.pathSegments.last;
      final startYear = int.parse(urlDate.substring(0, 4));
      final startMonth = int.parse(urlDate.substring(4, 6));
      return PageSnapshot(
        url: data['url'] as String? ?? url.toString(),
        blocked: data['blocked'] == true,
        theatreFound: data['theatre'] == true,
        showtimes: Showtimes.atTheatre([for (final l in data['lines'] as List? ?? const []) l as String], theatreName),
        dates: [
          for (final d in (data['dates'] as List? ?? []))
            if (toDateKey(d['text'] as String, startYear, startMonth) case final key?)
              DateCell(dateKey: key, label: d['text'] as String, open: d['closed'] != true),
        ],
      );
    } finally {
      await view.dispose();
    }
  }

  Future<Map<String, dynamic>> _inspect(InAppWebViewController controller, String theatreName) async {
    final raw = await controller.evaluateJavascript(source: _inspectJs(theatreName));
    // The result may arrive as a JSON string, or already decoded.
    var decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is String) decoded = jsonDecode(decoded);
    return Map<String, dynamic>.from(decoded as Map);
  }

  static String _inspectJs(String theatreName) => '''
(function () {
  const norm = (s) => (s || '').trim().replace(/\\s+/g, ' ');
  const isDateCell = (e) => /^(MON|TUE|WED|THU|FRI|SAT|SUN) \\d{1,2} [A-Z]{3}\$/i.test(norm(e.innerText));
  const all = [...document.querySelectorAll('body *')].filter(isDateCell);
  const cells = all.filter((e) => !all.some((o) => o !== e && e.contains(o)));
  const raw = document.body ? document.body.innerText : '';
  // Whitespace collapsed, like the theatre names the add-watch screen saves.
  const text = norm(raw);
  const page = (document.title + ' ' + text).toLowerCase();
  return JSON.stringify({
    url: location.href,
    blocked: ['attention required', 'you have been blocked', 'just a moment', 'verify you are human']
      .some((s) => page.includes(s)),
    theatre: text.toLowerCase().includes(${jsonEncode(theatreName.toLowerCase())}),
    lines: raw.split('\\n').map(norm).filter((l) => l.length > 0 && l.length < 90).slice(0, 1500),
    dates: cells.map((e) => ({
      text: norm(e.innerText),
      closed: getComputedStyle(e).cursor === 'not-allowed',
    })),
  });
})()
''';

  static const _months = {
    'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4, 'MAY': 5, 'JUN': 6,
    'JUL': 7, 'AUG': 8, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12,
  };

  /// "MON 21 DEC" -> "20261221". The page shows no year, so take the year
  /// from the URL's date, rolling over when the strip crosses into January.
  @visibleForTesting
  static String? toDateKey(String label, int startYear, int startMonth) {
    final parts = label.toUpperCase().split(' ');
    if (parts.length != 3) return null;
    final day = int.tryParse(parts[1]);
    final month = _months[parts[2]];
    if (day == null || month == null) return null;
    final year = month < startMonth ? startYear + 1 : startYear;
    return '$year${month.toString().padLeft(2, '0')}${day.toString().padLeft(2, '0')}';
  }
}
