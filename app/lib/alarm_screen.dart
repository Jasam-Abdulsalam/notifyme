import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'alert_notifier.dart';

/// Full-screen alarm, shown over the lock screen when a date opens (or when
/// the alarm notification is tapped). Both buttons stop the ringing.
class AlarmScreen extends StatelessWidget {
  const AlarmScreen({super.key, required this.alarm, required this.notifier});

  final BookingAlarm alarm;
  final AlertNotifier notifier;

  Future<void> _book(BuildContext context) async {
    await notifier.stopAlarm(alarm.id);
    // Opens the BookMyShow app if installed, otherwise the browser.
    await launchUrl(Uri.parse(alarm.url), mode: LaunchMode.externalApplication);
    if (context.mounted) Navigator.of(context).maybePop();
  }

  Future<void> _stop(BuildContext context) async {
    await notifier.stopAlarm(alarm.id);
    if (context.mounted) Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEB4E62),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              const Icon(Icons.alarm, size: 96, color: Colors.white),
              const SizedBox(height: 24),
              Text(
                alarm.title,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Text(
                alarm.body,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 18),
              ),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 64,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                  onPressed: () => _book(context),
                  icon: const Icon(Icons.local_activity),
                  label: const Text('Open BookMyShow', style: TextStyle(fontSize: 20)),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white),
                  ),
                  onPressed: () => _stop(context),
                  child: const Text('Stop alarm', style: TextStyle(fontSize: 18)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
