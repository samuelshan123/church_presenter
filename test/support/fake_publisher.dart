import 'package:church_presenter/services/local_name_publisher.dart';

/// Publishes nothing, and says which names other devices have.
class FakePublisher implements LocalNamePublisher {
  final Set<String> taken = {};
  bool isFailing = false;
  String? host;
  List<LanAddress> addresses = const [];
  int publishCount = 0;

  void Function({required bool isTaken})? lost;

  @override
  set onLost(void Function({required bool isTaken})? callback) =>
      lost = callback;

  @override
  Future<bool> publish(String host, List<LanAddress> addresses) async {
    publishCount++;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (isFailing) throw StateError('No network');
    this.host = host;
    this.addresses = addresses;
    return !taken.contains(host);
  }

  @override
  Future<void> stop() async => host = null;
}
