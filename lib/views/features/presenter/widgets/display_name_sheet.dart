import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../services/local_name_service.dart';
import '../../../widgets/name_sheet.dart';

/// Asks for another name in place of `present` in `present.local`, and switches
/// to it.
Future<void> changeDisplayName(BuildContext context) async {
  final service = context.read<LocalNameService>();
  final messenger = ScaffoldMessenger.of(context);
  final before = service.name;
  final typed = await showNameSheet(
    context,
    title: 'Display address',
    label: 'Name',
    confirmLabel: 'Save',
    initialValue: before,
    suffixText: '.local',
    keyboardType: TextInputType.url,
    isValid: (value) => LocalNameService.cleanName(value).isNotEmpty,
    describe: (value) {
      final name = LocalNameService.cleanName(value);
      return name.isEmpty
          ? 'Use English letters or numbers.'
          : 'Displays will open ${service.addressOf(name)}';
    },
  );
  if (typed == null) return;
  await service.setName(typed);
  if (service.name == before) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          'Saved. Open ${service.addressOf(service.name)} on the displays '
          'from now on.',
        ),
      ),
    );
}
