import 'package:flutter/material.dart';

import '../../services/server_service.dart';

/// Makes sure the presenter is running, and says so if it can't start.
Future<bool> startPresenter(
  BuildContext context,
  ServerService serverService,
) async {
  final messenger = ScaffoldMessenger.of(context);
  if (serverService.isRunning || await serverService.startServer()) return true;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(content: Text('Could not start the presenter.')),
    );
  return false;
}
