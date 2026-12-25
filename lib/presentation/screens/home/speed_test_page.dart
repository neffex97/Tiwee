import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/data/datasources/speed_tester.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/focusable_tile.dart';
import 'package:tiwee/presentation/widgets/setting/speed_gauge.dart';

/// What a connection of [mbps] megabits per second is good for. A 720p channel
/// takes about 4, 1080p about 8 and 4K about 25.
String speedAdvice(double mbps) => switch (mbps) {
  < 2 => 'Too slow for live TV without pauses.',
  < 5 => 'Good for one channel in low quality.',
  < 10 => 'Good for one 720p channel.',
  < 25 => 'Good for 1080p, or two channels in Multi-Screen.',
  _ => 'Good for 4K, and for two channels in Multi-Screen.',
};

enum _Phase { ready, running, done, failed, refused }

/// Measures the internet speed, opened from Settings.
class SpeedTestPage extends ConsumerStatefulWidget {
  const SpeedTestPage({super.key});

  @override
  ConsumerState<SpeedTestPage> createState() => _SpeedTestPageState();
}

class _SpeedTestPageState extends ConsumerState<SpeedTestPage> {
  _Phase _phase = _Phase.ready;
  double _bytesPerSecond = 0;
  StreamSubscription<double>? _run;

  @override
  void dispose() {
    _run?.cancel();
    super.dispose();
  }

  void _onButton() {
    if (_phase == _Phase.running) {
      _run?.cancel();
      _show(_Phase.ready, 0);
      return;
    }
    _show(_Phase.running, 0);
    _run = ref
        .read(speedTesterProvider)
        .measure()
        .listen(
          (speed) => _show(_Phase.running, speed),
          onError: (Object error) => _show(
            error is SpeedTestException && error.refused
                ? _Phase.refused
                : _Phase.failed,
            0,
          ),
          onDone: () => _show(_Phase.done, _bytesPerSecond),
          cancelOnError: true,
        );
  }

  void _show(_Phase phase, double bytesPerSecond) => setState(() {
    _phase = phase;
    _bytesPerSecond = bytesPerSecond;
  });

  @override
  Widget build(BuildContext context) {
    final gauge = SpeedGauge(megabytesPerSecond: _bytesPerSecond / 1e6);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const AppTopBar(
              title: Text.rich(
                TextSpan(
                  text: 'Settings',
                  children: [
                    TextSpan(
                      text: '  Speed test',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.normal,
                      ),
                    ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: kAppTopBarTitleStyle,
              ),
              current: AppMenuItem.settings,
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth > constraints.maxHeight) {
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: Row(
                            children: [
                              Expanded(flex: 3, child: Center(child: gauge)),
                              const SizedBox(width: 16),
                              Expanded(
                                flex: 2,
                                child: Center(
                                  child: SingleChildScrollView(child: _panel()),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Column(
                          children: [
                            gauge,
                            const SizedBox(height: 24),
                            _panel(),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _panel() {
    final mbps = _bytesPerSecond * 8 / 1e6;
    final (title, text, button) = switch (_phase) {
      _Phase.ready => (
        'How fast is your internet?',
        'Takes about 10 seconds. Downloads test data from Cloudflare, up to '
            '250 MB on a fast connection.',
        'Start',
      ),
      _Phase.running => ('Measuring…', 'Keep this page open.', 'Stop'),
      _Phase.done => (
        '${mbps.toStringAsFixed(mbps < 10 ? 1 : 0)} Mbps',
        '${speedAdvice(mbps)} Your provider may be slower than your internet.',
        'Test again',
      ),
      _Phase.failed => (
        'No result',
        'The test server could not be reached. Check your connection.',
        'Try again',
      ),
      _Phase.refused => (
        'No result',
        'The test server is busy. Try again in a few minutes.',
        'Try again',
      ),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white54, fontSize: 13),
        ),
        const SizedBox(height: 18),
        FocusableTile(
          autofocus: true,
          borderRadius: 14,
          onTap: _onButton,
          child: Container(
            constraints: const BoxConstraints(minWidth: 160),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
            decoration: BoxDecoration(
              color: kPurple,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              button,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
