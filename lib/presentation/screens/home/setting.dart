import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:line_icons/line_icon.dart';
import 'package:line_icons/line_icons.dart';
import 'package:tiwee/core/app_notices.dart';
import 'package:tiwee/core/consts.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/theme/app_colors.dart';
import 'package:tiwee/core/utils/show_snackbar.dart';
import 'package:tiwee/core/utils/sleep_timer.dart';
import 'package:tiwee/gen/assets.gen.dart';
import 'package:tiwee/presentation/screens/home/parental_control_page.dart';
import 'package:tiwee/presentation/screens/home/speed_test_page.dart';
import 'package:tiwee/presentation/shell/app_menu.dart';
import 'package:tiwee/presentation/widgets/app_top_bar.dart';
import 'package:tiwee/presentation/widgets/setting/setting_card.dart';
import 'package:tiwee/presentation/widgets/setting/sleep_timer_picker.dart';
import 'package:url_launcher/url_launcher.dart';

const ColorFilter _whiteSvgFilter = ColorFilter.mode(
  Colors.white70,
  BlendMode.srcIn,
);

const ColorFilter _greenSvgFilter = ColorFilter.mode(
  Colors.green,
  BlendMode.srcIn,
);

/// Height of the short, wide tiles (speed test and update).
const double _kShortTileExtent = 68;

/// [Setting] under the shared top bar, pushed over Home.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            AppTopBar(
              title: Text('Settings', style: kAppTopBarTitleStyle),
              current: AppMenuItem.settings,
            ),
            Expanded(child: Setting()),
          ],
        ),
      ),
    );
  }
}

/// The settings tiles; [SettingsPage] puts them under the top bar.
class Setting extends ConsumerWidget {
  const Setting({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final adultAllowed = ref.watch(
      parentalSettingsProvider.select((it) => it.allowAdultChannels),
    );

    Future<void> openLink(String url, String label) async {
      final uri = Uri.parse(url);
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        ShowSnackBar(context: context, text: 'Could not open $label').show();
      }
    }

    final primaryTiles = <Widget>[
      const _ThemeTile(),
      const _SleepTimerTile(),
      SettingCard(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (context) => const ParentalControlPage(),
          ),
        ),
        child: _ScaledTileBody(
          children: [
            Assets.icons.parentLock.svg(
              colorFilter: adultAllowed ? _whiteSvgFilter : _greenSvgFilter,
              width: 38,
            ),
            const SizedBox(height: 12),
            const Text(
              'Parental',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const Text(
              'Control',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      // Two small tiles in the space of one, beside Parental Control.
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Expanded(
            child: SettingCard(
              onTap: () => openLink(kTelegramUrl, 'Telegram'),
              child: const LineIcon.telegram(
                color: Colors.blueAccent,
                size: 24,
              ),
            ),
          ),
          Expanded(
            child: SettingCard(
              onTap: () => openLink(kGithubUrl, 'GitHub'),
              child: const LineIcon.github(color: Colors.white, size: 24),
            ),
          ),
        ],
      ),
    ];

    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: Column(
                      children: [
                        // Two or four in a row, never three: the links would
                        // drop to a row of their own.
                        LayoutBuilder(
                          builder: (context, constraints) => GridView.count(
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            physics: const NeverScrollableScrollPhysics(),
                            crossAxisCount: constraints.maxWidth < 450 ? 2 : 4,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                            children: primaryTiles,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const SizedBox(
                          height: _kShortTileExtent,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 8,
                            children: [
                              Expanded(child: _SpeedTestTile()),
                              Expanded(child: _UpdateTile()),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

/// Switches between the two dark palettes.
///
/// Both are dark by design — the app has no light theme — so this trades the
/// purple-tinted surfaces for true black, which switches OLED pixels off.
class _ThemeTile extends ConsumerWidget {
  const _ThemeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = ref.watch(themePaletteProvider);
    final isAmoled = palette == ThemePalette.amoled;

    return SettingCard(
      onTap: () => ref.read(themePaletteProvider.notifier).toggle(),
      child: _ScaledTileBody(
        children: [
          Icon(
            isAmoled ? LineIcons.moon : LineIcons.sun,
            size: 44,
            color: Colors.white70,
          ),
          const SizedBox(height: 12),
          const Text(
            'Toggle theme',
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
          Text(
            palette.label,
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

/// Sleep timer: stops playback after a chosen delay.
///
/// This replaces the old "Set alarm" tile, which never did anything. An alarm
/// that wakes you needs OS notification scheduling; a sleep timer is the thing
/// a TV app can actually deliver, and it is what the icon is useful for.
class _SleepTimerTile extends ConsumerWidget {
  const _SleepTimerTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timer = ref.watch(sleepTimerProvider);
    final endsAt = timer.endsAt;

    return SettingCard(
      onTap: () => showSleepTimerPicker(context, ref),
      child: _ScaledTileBody(
        children: [
          Assets.icons.alarm.svg(
            colorFilter: timer.isActive ? _greenSvgFilter : _whiteSvgFilter,
            width: 44,
          ),
          const SizedBox(height: 12),
          const Text(
            'Sleep timer',
            style: TextStyle(color: Colors.white70, fontSize: 16),
          ),
          if (endsAt != null)
            Text(
              'until ${DateFormat.jm().format(endsAt)}',
              style: const TextStyle(color: Colors.green, fontSize: 12),
            )
          else
            const Text(
              'Off',
              style: TextStyle(color: Colors.white38, fontSize: 12),
            ),
        ],
      ),
    );
  }
}

/// Opens the speed test.
class _SpeedTestTile extends StatelessWidget {
  const _SpeedTestTile();

  @override
  Widget build(BuildContext context) {
    return SettingCard(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (context) => const SpeedTestPage()),
      ),
      child: const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Speed test',
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              ),
            ),
            Icon(
              LineIcons.alternateTachometer,
              color: Colors.white70,
              size: 26,
            ),
          ],
        ),
      ),
    );
  }
}

/// "Check for update": asks GitHub for the latest release and reports back.
class _UpdateTile extends ConsumerStatefulWidget {
  const _UpdateTile();

  @override
  ConsumerState<_UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends ConsumerState<_UpdateTile> {
  bool _checking = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);

    final version = await ref.read(appVersionProvider.future);
    final status =
        await ref.read(updateCheckerProvider).check(currentVersion: version);

    if (!mounted) return;
    setState(() => _checking = false);

    if (status.hasError) {
      ShowSnackBar(context: context, text: status.error!).show();
      return;
    }

    if (!status.isUpdateAvailable) {
      ShowSnackBar(
        context: context,
        text: 'Tiwee $version is the latest version.',
      ).show();
      return;
    }

    ref.read(appNoticesProvider.notifier).post(
          AppNotice(
            id: 'update',
            title: 'Update available',
            message: 'Version ${status.latestVersion} is available',
          ),
        );

    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: kGray,
        title: Text('Version ${status.latestVersion} is available'),
        content: Text('You are running $version.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Later'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              launchUrl(
                Uri.parse(status.releaseUrl!),
                mode: LaunchMode.externalApplication,
              ).ignore();
            },
            child: const Text('Open release'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final version = ref.watch(appVersionProvider).value;

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Check for update',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: Colors.white70, fontSize: 14),
                  ),
                  if (version != null)
                    Text(
                      'Version $version',
                      style: const TextStyle(
                        color: Colors.white38,
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_checking)
            SizedBox(
              width: 26,
              height: 26,
              child: Assets.animation.loading.lottie(
                key: const Key('update-check-loader'),
              ),
            )
          else
            Assets.icons.update.svg(colorFilter: _greenSvgFilter, width: 24),
        ],
      ),
    );

    return SettingCard(onTap: _check, child: content);
  }
}

/// Centres and scales down a square Settings tile's column only when large
/// text scales or narrow cells would otherwise overflow it.
class _ScaledTileBody extends StatelessWidget {
  const _ScaledTileBody({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}
