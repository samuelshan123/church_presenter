import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../models/celebration.dart';
import '../../../../services/celebration_service.dart';
import '../../../../services/server_service.dart';
import '../../../widgets/start_presenter.dart';

/// Puts [occasion] on the displays, starting the presenter if needed.
Future<void> presentCelebration(
  BuildContext context,
  ServerService serverService,
  CelebrationOccasion occasion,
) async {
  final celebrations = context.read<CelebrationService>();
  if (!await startPresenter(context, serverService)) return;
  await celebrations.present(occasion);
}
