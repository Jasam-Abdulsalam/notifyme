import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import 'page_info.dart';
import 'theme/app_theme.dart';
import 'theme/movie_theme.dart';
import 'watch_config.dart';
import 'watch_service.dart';
import 'watch_store.dart';
import 'widgets/common.dart';
import 'widgets/motion.dart';

/// Add a watch by browsing BookMyShow in the app: open a movie, pick the
/// format and a date, then tap "Watch this page". It's an ordinary visible
/// browser, so the user does what they'd do on the site anyway.
///
/// Pops with true when a watch was saved.
class AddWatchScreen extends StatefulWidget {
  const AddWatchScreen({super.key});

  static final startUrl = WebUri('https://in.bookmyshow.com/');

  @override
  State<AddWatchScreen> createState() => _AddWatchScreenState();
}

class _AddWatchScreenState extends State<AddWatchScreen> {
  InAppWebViewController? _web;
  Uri? _url;
  double _progress = 0;
  bool _reading = false;

  bool get _watchable => PageInfo.isWatchable(_url);

  Future<void> _watchThisPage() async {
    final web = _web;
    if (web == null) return;
    setState(() => _reading = true);
    PageInfo info;
    try {
      final raw = await web.evaluateJavascript(source: PageInfo.extractJs);
      var j = raw is String ? jsonDecode(raw) : raw;
      if (j is String) j = jsonDecode(j);
      final m = Map<String, dynamic>.from(j as Map);
      info = PageInfo.fromPage(
        url: Uri.parse(m['url'] as String),
        title: m['title'] as String? ?? '',
        h1: m['h1'] as String? ?? '',
        lines: [for (final l in m['lines'] as List? ?? const []) l as String],
      );
    } catch (_) {
      // Couldn't read the page: still let the user fill it in by hand.
      info = PageInfo.fromPage(url: _url!, title: '', h1: '', lines: const []);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
    if (!mounted) return;

    final watch = await showModalBottomSheet<WatchConfig>(
      context: context,
      isScrollControlled: true,
      backgroundColor: MovieTheme.of(context).surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ConfirmSheet(info: info),
    );
    if (watch == null || !mounted) return;

    final existing = await WatchStore.load();
    final duplicate = existing.any((w) =>
        w.urlFor('00000000').path == watch.urlFor('00000000').path &&
        w.theatreName.toLowerCase() == watch.theatreName.toLowerCase());
    if (duplicate) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You\'re already watching this movie at that theatre.')),
        );
      }
      return;
    }
    await WatchStore.add(watch);
    WatchService.watchesChanged(); // checked right away if watching is on
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return PopScope(
      canPop: false,
      // Back goes back in the browser first, then closes the screen.
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final web = _web;
        if (web != null && await web.canGoBack()) {
          await web.goBack();
        } else if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close_rounded, color: m.text),
                      tooltip: 'Close',
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Add a watch', style: AppType.body(16, weight: 700, color: m.text)),
                          Text(
                            _url?.host ?? 'in.bookmyshow.com',
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body(12, color: m.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedOpacity(
                opacity: _progress < 1 ? 1 : 0,
                duration: Motion.medium,
                child: LinearProgressIndicator(
                  value: _progress,
                  minHeight: 2,
                  color: m.accent,
                  backgroundColor: Colors.transparent,
                ),
              ),
              Expanded(
                child: InAppWebView(
                  initialUrlRequest: URLRequest(url: AddWatchScreen.startUrl),
                  initialSettings: InAppWebViewSettings(
                    javaScriptEnabled: true,
                    useShouldOverrideUrlLoading: true,
                  ),
                  onWebViewCreated: (c) => _web = c,
                  onProgressChanged: (_, p) => setState(() => _progress = p / 100),
                  onUpdateVisitedHistory: (_, url, _) => setState(() => _url = url),
                  // Stay in this browser: links that would open the BookMyShow
                  // app or the Play Store (intent:, market:) are ignored.
                  shouldOverrideUrlLoading: (_, action) async {
                    final scheme = action.request.url?.scheme ?? '';
                    return scheme == 'http' || scheme == 'https'
                        ? NavigationActionPolicy.ALLOW
                        : NavigationActionPolicy.CANCEL;
                  },
                ),
              ),
              _BottomBar(
                watchable: _watchable,
                reading: _reading,
                onWatch: _watchThisPage,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.watchable, required this.reading, required this.onWatch});
  final bool watchable;
  final bool reading;
  final VoidCallback onWatch;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
      decoration: BoxDecoration(
        color: m.background,
        border: Border(top: BorderSide(color: m.hairline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: Motion.medium,
            child: Text(
              watchable
                  ? 'This page can be watched.'
                  : 'Open a movie, tap Book tickets, pick the format and a date.',
              key: ValueKey(watchable),
              textAlign: TextAlign.center,
              style: AppType.body(12.5, color: m.muted),
            ),
          ),
          const SizedBox(height: 10),
          PrimaryButton(
            label: reading ? 'Reading the page…' : 'Watch this page',
            color: m.accent,
            textColor: Colors.white,
            onTap: watchable && !reading ? onWatch : null,
          ),
        ],
      ),
    );
  }
}

/// Confirms what was read from the page; pops with the new watch.
class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({required this.info});
  final PageInfo info;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  static const _typeIt = '';

  late final _title = TextEditingController(text: widget.info.movieTitle);
  late final _format = TextEditingController(text: widget.info.format);
  final _customTheatre = TextEditingController();
  late String _theatre = widget.info.theatres.isNotEmpty ? widget.info.theatres.first : _typeIt;
  AlertStyle _alert = AlertStyle.alarm;
  String _themeId = kDefaultThemeId;

  @override
  void initState() {
    super.initState();
    for (final c in [_title, _customTheatre]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _format.dispose();
    _customTheatre.dispose();
    super.dispose();
  }

  String get _theatreName => (_theatre == _typeIt ? _customTheatre.text : _theatre).trim();
  bool get _valid => _title.text.trim().isNotEmpty && _theatreName.isNotEmpty;

  void _save() {
    final info = widget.info;
    Navigator.of(context).pop(WatchConfig(
      id: WatchStore.newId(),
      movieTitle: _title.text.trim(),
      format: _format.text.trim(),
      city: info.city,
      theatreName: _theatreName,
      pageUrl: info.url.toString(),
      alertStyle: _alert,
      themeId: _themeId,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final theatres = widget.info.theatres;
    return Padding(
      // Stay above the keyboard.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: m.hairline, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 20),
            Text('Watch this?', style: AppType.body(22, weight: 750, color: m.text)),
            const SizedBox(height: 6),
            Text(
              'You\'ll be alerted when a new date opens at the theatre you pick.',
              style: AppType.body(13.5, color: m.muted),
            ),
            const SizedBox(height: 24),
            _Field(label: 'MOVIE', controller: _title),
            const SizedBox(height: 16),
            _Field(label: 'FORMAT', controller: _format, hint: 'e.g. IMAX 2D (optional)'),
            const SizedBox(height: 24),
            Section(
              label: 'THEATRE',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (theatres.isNotEmpty)
                    ChoicePills<String>(
                      options: {for (final t in theatres) t: t, _typeIt: 'Type it'},
                      selected: _theatre,
                      onSelected: (v) => setState(() => _theatre = v),
                    ),
                  if (_theatre == _typeIt) ...[
                    if (theatres.isNotEmpty) const SizedBox(height: 12),
                    _Field(
                      controller: _customTheatre,
                      hint: 'Exactly as BookMyShow shows it',
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Section(
              label: 'ALERT ME WITH',
              child: ChoicePills<AlertStyle>(
                options: const {AlertStyle.alarm: 'Alarm', AlertStyle.notification: 'Notification'},
                selected: _alert,
                onSelected: (v) => setState(() => _alert = v),
              ),
            ),
            const SizedBox(height: 24),
            Section(
              label: 'LOOK',
              child: ChoicePills<String>(
                options: {for (final e in kMovieThemes.entries) e.key: e.value.name},
                selected: _themeId,
                onSelected: (v) => setState(() => _themeId = v),
              ),
            ),
            const SizedBox(height: 32),
            PrimaryButton(
              label: 'Start watching this',
              color: m.accent,
              textColor: Colors.white,
              onTap: _valid ? _save : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({this.label, required this.controller, this.hint});
  final String? label;
  final TextEditingController controller;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final m = MovieTheme.of(context);
    final field = TextField(
      controller: controller,
      style: AppType.body(15, weight: 550, color: m.text),
      cursorColor: m.accent,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppType.body(15, color: m.muted),
        filled: true,
        fillColor: m.background.withValues(alpha: 0.6),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: m.hairline)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: m.hairline)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: m.text.withValues(alpha: 0.4)),
        ),
      ),
    );
    return label == null ? field : Section(label: label!, child: field);
  }
}
