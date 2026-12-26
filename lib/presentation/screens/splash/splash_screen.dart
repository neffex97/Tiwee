import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/home_page.dart';

/// Upper bound on how long the splash waits for data. After this the menu
/// takes over and shows its own loading state, so a slow network can never
/// leave the user staring at the splash.
const Duration _kMaximumSplashDuration = Duration(seconds: 8);

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    // Start loading the catalog now instead of when the menu first builds, so
    // the download overlaps the splash animation rather than following it.
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      await Future.wait([
        ref.read(channelsProvider.future),
        ref.read(categoriesProvider.future),
      ], eagerError: true).timeout(_kMaximumSplashDuration);
    } catch (error) {
      // Failures and timeouts both fall through: the menu renders the loading
      // or error state, with a retry, from the same providers.
      debugPrint('Tiwee: catalog not ready when leaving splash ($error)');
    }

    // A warm catalog can be ready before the first frame finishes.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final refresher = ref.read(catalogRefresherProvider);
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (context) => const HomePage()),
      ),
    );
    unawaited(refresher.refreshStale());
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Assets.animation.splashLoading.lottie(width: width / 4),
            const SizedBox(height: 20),
            const Text(
              'hmm its time to TV show 😜',
              style: TextStyle(fontSize: 20, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
