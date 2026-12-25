import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tiwee/core/providers.dart';
import 'package:tiwee/core/utils/show_snackbar.dart';
import 'package:tiwee/domain/entities/channel_entity.dart';
import 'package:tiwee/presentation/screens/home/player.dart';

/// Opens the player for [channel], handing it every playable source so it can
/// fall back when one is offline, and puts the channel on the Recent list.
///
/// The future completes once the player is closed and gone from the screen.
Future<void> launchChannelPlayer(BuildContext context, ChannelEntity channel) {
  final streams = (channel.streams ?? const <StreamEntity>[])
      .where((stream) => stream.url.isNotEmpty)
      .toList();

  if (streams.isEmpty) {
    ShowSnackBar(
      context: context,
      text: 'Stream unavailable for ${channel.name}',
    ).show();
    return Future<void>.value();
  }

  ProviderScope.containerOf(context, listen: false)
      .read(recentChannelIdsProvider.notifier)
      .add(channel.id);

  final route = MaterialPageRoute<void>(
    builder: (context) => Player(
      title: channel.name,
      streams: streams,
    ),
  );
  unawaited(Navigator.push<void>(context, route));
  return route.completed;
}
