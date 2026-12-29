import 'package:flutter/material.dart';

import '../../services/server_service.dart';

/// Makes sure the presenter is running, and says so if it can't start.
///
/// If it was off, no display can be connected yet, so this says where to open
/// it, unless [tellAddress] is false because the screen shows that already.
Future<bool> startPresenter(
  BuildContext context,
  ServerService serverService, {
  bool tellAddress = true,
}) async {
  if (serverService.isRunning) return true;
  final messenger = ScaffoldMessenger.of(context);
  final started = await serverService.startServer();
  if (started && !tellAddress) return true;

  final message = !started
      ? 'Could not start the presenter.'
      : serverService.serverUrls.isEmpty
      ? 'Presenter started, but no network was found.'
      : 'Presenter started. Open ${serverService.serverUrl} on the display.';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  return started;
}
