import 'dart:io';

import 'package:flutter/foundation.dart';

import 'mdns_responder.dart';
// dart:ffi doesn't exist on the web, and the web build must still compile.
import 'apple_name_publisher_stub.dart'
    if (dart.library.ffi) 'apple_name_publisher.dart';

/// One of this device's addresses on a network that displays can join.
typedef LanAddress = ({int interface, String address});

/// Makes a `.local` name lead to this device, for everyone on its networks.
abstract class LocalNamePublisher {
  /// The system does it on iOS and macOS, where an app may not listen for the
  /// questions itself. Everywhere else the app answers them.
  factory LocalNamePublisher() =>
      !kIsWeb && (Platform.isIOS || Platform.isMacOS)
      ? AppleNamePublisher()
      : MdnsResponder();

  /// Called when a published name stops working: because another device has it
  /// ([isTaken]), or because the system dropped it.
  set onLost(void Function({required bool isTaken})? callback);

  /// Publishes [host] in place of any earlier name. False if another device
  /// has it already.
  Future<bool> publish(String host, List<LanAddress> addresses);

  Future<void> stop();
}
