import 'local_name_publisher.dart';

/// Stands in for the real one on the web, where it is never used.
class AppleNamePublisher implements LocalNamePublisher {
  @override
  set onLost(void Function({required bool isTaken})? callback) {}

  @override
  Future<bool> publish(String host, List<LanAddress> addresses) =>
      throw UnsupportedError('Only on iOS and macOS');

  @override
  Future<void> stop() async {}
}
