import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../models/celebration.dart';
import '../../../../services/celebration_service.dart';
import '../../../../services/server_service.dart';

/// Puts [occasion] on the displays. If that had to switch the presenter on,
/// says where to open it, since no display can be connected yet.
Future<void> presentCelebration(
  BuildContext context,
  ServerService serverService,
  CelebrationOccasion occasion,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final wasRunning = serverService.isRunning;
  final presented = await context.read<CelebrationService>().present(occasion);

  if (presented && wasRunning) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          presented
              ? 'Presenter started. Open ${serverService.serverUrl} on the '
                    'display.'
              : 'Could not start the presenter.',
        ),
      ),
    );
}
