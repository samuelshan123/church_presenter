import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'local_name_publisher.dart';
import 'server_service.dart';

/// Gives the presenter an address that stays the same, `present.local` unless
/// the user picks another name, however often the network hands this device a
/// new IP.
///
/// Only an extra: some displays can't open `.local` names, so the screens keep
/// showing the IP address as well, and presenting never waits for this.
///
/// Like casting, [ServerService] knows nothing about it.
class LocalNameService extends ChangeNotifier {
  LocalNameService({
    required ServerService serverService,
    LocalNamePublisher? publisher,
    Future<List<LanAddress>> Function() findAddresses = lanAddresses,
  }) : _server = serverService,
       _publisher = publisher ?? LocalNamePublisher(),
       _findAddresses = findAddresses {
    _publisher.onLost = _onLost;
    _server.addListener(_onServerChanged);
    _onServerChanged();
    _loadName();
  }

  static const String _nameKey = 'display_name';

  /// A second presenter on the same network becomes present-2.local, so that a
  /// display never shows the slides of the wrong one.
  static const int _maxNumber = 9;

  /// The hotspot may be switched on, or the Wi-Fi changed, after starting.
  static const Duration _checkEvery = Duration(seconds: 10);

  final ServerService _server;
  final LocalNamePublisher _publisher;
  final Future<List<LanAddress>> Function() _findAddresses;

  Timer? _timer;
  bool _isWanted = false;
  bool _isBusy = false;
  bool _isDisposed = false;
  String _name = 'present';
  int _number = 1;
  List<LanAddress> _published = const [];
  String _publishedName = '';
  String? _host;

  /// What the user chose to call this presenter, without the `.local`.
  String get name => _name;

  /// The address to open on a display, or null while there is none.
  String? get url => _host == null ? null : 'http://$_host:${_server.port}';

  /// The address that a presenter called [name] has.
  String addressOf(String name) => 'http://$name.local:${_server.port}';

  /// Turns what someone typed into a name that works in an address, or an
  /// empty string if there are no English letters or numbers in it. The whole
  /// address may be typed or pasted too.
  static String cleanName(String typed) {
    final name = typed
        .trim()
        .toLowerCase()
        .replaceFirst(RegExp(r'^https?://'), '')
        .replaceFirst(RegExp(r'[:/].*$'), '')
        .replaceFirst(RegExp(r'\.local\.?$'), '')
        .replaceAll(RegExp("['’]"), '')
        .replaceAll(RegExp('[^a-z0-9]+'), '-');
    // A part of an address has at most 63 letters, but this is typed with a
    // TV remote.
    final short = name.length > 40 ? name.substring(0, 40) : name;
    return short.replaceAll(RegExp(r'^-+|-+$'), '');
  }

  Future<void> _loadName() async {
    final prefs = await SharedPreferences.getInstance();
    _useName(cleanName(prefs.getString(_nameKey) ?? ''));
  }

  /// Takes effect right away, also while presenting. Displays that are open
  /// stay connected.
  Future<void> setName(String typed) async {
    final name = cleanName(typed);
    if (name.isEmpty) return;
    _useName(name);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_nameKey, name);
  }

  void _useName(String name) {
    if (name.isEmpty || name == _name || _isDisposed) return;
    _name = name;
    _number = 1;
    _host = null;
    notifyListeners();
    _refresh();
  }

  /// The server also notifies on every slide.
  void _onServerChanged() {
    if (_server.isRunning == _isWanted) return;
    _isWanted = _server.isRunning;
    _timer?.cancel();
    _timer = _isWanted ? Timer.periodic(_checkEvery, (_) => _refresh()) : null;
    if (_isWanted) _number = 1;
    _refresh();
  }

  void _onLost({required bool isTaken}) {
    _published = const [];
    if (isTaken) _number++;
    _refresh();
  }

  Future<void> _refresh() async {
    if (_isBusy) return;
    _isBusy = true;
    final wasWanted = _isWanted;
    final name = _name;
    try {
      final addresses = wasWanted ? await _findAddresses() : <LanAddress>[];
      if (name != _publishedName || !listEquals(addresses, _published)) {
        await _publish(name, addresses);
      }
    } catch (e) {
      debugPrint('Local name unavailable: $e');
      await _publisher.stop();
      _published = const [];
      _setHost(null);
    } finally {
      _isBusy = false;
    }
    // Started, stopped or renamed in the meantime.
    if (_isWanted != wasWanted || _name != name) await _refresh();
  }

  Future<void> _publish(String name, List<LanAddress> addresses) async {
    _published = const [];
    _publishedName = name;
    for (; addresses.isNotEmpty && _number <= _maxNumber; _number++) {
      final host = _number == 1 ? '$name.local' : '$name-$_number.local';
      if (await _publisher.publish(host, addresses)) {
        _published = addresses;
        // Renamed meanwhile: _refresh() goes on to the new name.
        if (_name == name) _setHost(host);
        return;
      }
      if (!_isWanted || _name != name) break;
    }
    await _publisher.stop();
    if (_number > _maxNumber) _number = 1;
    _setHost(null);
  }

  void _setHost(String? host) {
    if (host == _host || _isDisposed) return;
    _host = host;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _timer?.cancel();
    _server.removeListener(_onServerChanged);
    _publisher
      ..onLost = null
      ..stop();
    super.dispose();
  }
}

/// Mobile data, VPNs and AirDrop: no display can be on these.
const _notForDisplays = [
  'rmnet', 'pdp_ip', 'ccmni', //
  'utun', 'tun', 'tap', 'ppp', 'ipsec', //
  'awdl', 'llw', 'anpi',
];

/// This device's IPv4 addresses on networks that displays can join, its own
/// hotspot among them.
Future<List<LanAddress>> lanAddresses() async => [
  for (final interface in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  ))
    if (!_notForDisplays.any(interface.name.toLowerCase().startsWith))
      for (final address in interface.addresses)
        (interface: interface.index, address: address.address),
];
