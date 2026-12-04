import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'watch_config.dart';
import 'watch_service.dart';
import 'watch_state.dart';

/// Shows what the background service is doing. Closing this screen doesn't
/// stop the checks; only "Stop watching" does.
class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key});

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  static const _config = kDuneAtBroadway;

  WatchState? _state;
  bool _running = false;
  bool _busy = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    FlutterForegroundTask.addTaskDataCallback(_onServiceUpdate);
    // Refresh when coming back to the app; the service kept working meanwhile.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _refresh();
  }

  @override
  void dispose() {
    FlutterForegroundTask.removeTaskDataCallback(_onServiceUpdate);
    _lifecycle.dispose();
    super.dispose();
  }

  void _onServiceUpdate(Object _) => _refresh();

  /// Test the whole flow: the background service runs a real check, pretends
  /// the next closed date just opened, and rings the alarm.
  void _simulateOpening() {
    WatchService.simulateOpen();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      duration: Duration(seconds: 6),
      content: Text('Simulating: lock your phone now. The alarm should ring within about a minute.'),
    ));
  }

  Future<void> _refresh() async {
    final state = await WatchState.load();
    final running = await WatchService.isRunning;
    if (mounted) {
      setState(() {
        _state = state;
        _running = running;
      });
    }
  }

  Future<void> _toggle() async {
    setState(() => _busy = true);
    final result = _running ? await WatchService.stop() : await WatchService.start();
    if (result is ServiceRequestFailure && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed: ${result.error}')));
    }
    await _refresh();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return Scaffold(
      appBar: AppBar(title: const Text('notifyme')),
      body: state == null
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _StatusCard(
                  state: state,
                  running: _running,
                  busy: _busy,
                  onToggle: _toggle,
                  onCheckNow: WatchService.checkNow,
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    // Needs the background service, like a real check.
                    onPressed: _running && state.status != WatchStatus.checking ? _simulateOpening : null,
                    icon: const Icon(Icons.science),
                    label: const Text('Simulate a date opening (test)'),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final e in state.log)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text('${formatTime(e.time)}  ${e.message}', style: const TextStyle(fontSize: 13)),
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.state,
    required this.running,
    required this.busy,
    required this.onToggle,
    required this.onCheckNow,
  });

  final WatchState state;
  final bool running;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onCheckNow;

  @override
  Widget build(BuildContext context) {
    final (label, color) = !running
        ? ('Not watching', Colors.grey)
        : switch (state.status) {
            WatchStatus.checking => ('Checking now…', Colors.blue),
            WatchStatus.waiting => ('Watching in background ✅', Colors.green),
            WatchStatus.stopped => ('Stopped ⚠️', Colors.red),
          };

    return Container(
      width: double.infinity,
      color: color.withValues(alpha: 0.12),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_WatchScreenState._config.label, style: const TextStyle(fontWeight: FontWeight.bold)),
          Text('at ${_WatchScreenState._config.theatreName}, Coimbatore'),
          const SizedBox(height: 8),
          Text(label, style: TextStyle(fontSize: 20, color: color, fontWeight: FontWeight.bold)),
          if (running && state.stopReason != null) Text(state.stopReason!),
          if (state.lastCheck != null) Text('Last check: ${formatTime(state.lastCheck!)}'),
          if (running && state.nextCheck != null && state.nextCheck!.isAfter(DateTime.now()))
            Text('Next check: ~${formatTime(state.nextCheck!)}'),
          if (state.dates.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final d in state.dates)
                  Chip(
                    label: Text(d.shortLabel),
                    backgroundColor: d.open ? Colors.green.shade100 : Colors.grey.shade200,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.icon(
                onPressed: busy ? null : onToggle,
                icon: Icon(running ? Icons.stop : Icons.play_arrow),
                label: Text(running ? 'Stop watching' : 'Start watching'),
              ),
              OutlinedButton.icon(
                onPressed: running && state.status != WatchStatus.checking ? onCheckNow : null,
                icon: const Icon(Icons.refresh),
                label: const Text('Check now'),
              ),
            ],
          ),
          if (running)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('You can close the app: checks keep running in the background.',
                  style: TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
