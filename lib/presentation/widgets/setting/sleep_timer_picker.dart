import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/utils/show_snackbar.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';

const List<Duration> _choices = [
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 45),
  Duration(hours: 1),
  Duration(hours: 2),
];

/// Asks how long to wait, then starts (or, for "Turn off", cancels) the sleep
/// timer and confirms with a snackbar.
Future<void> showSleepTimerPicker(BuildContext context, WidgetRef ref) async {
  final isActive = ref.read(sleepTimerProvider).isActive;

  final choice = await showModalBottomSheet<Duration>(
    context: context,
    backgroundColor: kGray,
    // Without this the sheet is capped at 9/16 of the window height, which
    // clips the rows (and "Turn off") on landscape phones and TVs. The rows
    // scroll when even the full height is too short.
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Stop playback after',
                style: TextStyle(color: Colors.white, fontSize: 18),
              ),
            ),
            for (final duration in _choices)
              ListTile(
                title: Text(
                  _label(duration),
                  style: const TextStyle(color: Colors.white70),
                ),
                onTap: () => Navigator.pop(context, duration),
              ),
            if (isActive)
              ListTile(
                leading: const Icon(Icons.close, color: Colors.redAccent),
                title: const Text(
                  'Turn off',
                  style: TextStyle(color: Colors.redAccent),
                ),
                onTap: () => Navigator.pop(context, Duration.zero),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );

  if (choice == null || !context.mounted) return;

  final notifier = ref.read(sleepTimerProvider.notifier);
  if (choice == Duration.zero) {
    notifier.cancel();
    ShowSnackBar(context: context, text: 'Sleep timer off').show();
    return;
  }

  notifier.start(choice);
  ShowSnackBar(
    context: context,
    text: 'Playback stops in ${_label(choice)}',
  ).show();
}

String _label(Duration duration) {
  if (duration.inMinutes < 60) return '${duration.inMinutes} minutes';
  return duration.inHours == 1 ? '1 hour' : '${duration.inHours} hours';
}
