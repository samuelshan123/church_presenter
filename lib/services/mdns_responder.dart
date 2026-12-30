import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/mdns_message.dart';
import 'local_name_publisher.dart';

/// Answers "where is present.local?" on Android, Windows and Linux, which have
/// no way for an app to ask the system to do it.
class MdnsResponder implements LocalNamePublisher {
  static const Duration _probeGap = Duration(milliseconds: 250);
  static const Duration _reopenAfter = Duration(seconds: 5);

  /// Android drops multicast to save power unless an app asks for it
  /// (`MulticastLockController.kt`).
  static const MethodChannel _lock = MethodChannel(
    'church_presenter/multicast_lock',
  );

  void Function({required bool isTaken})? _onLost;
  String _host = '';
  List<LanAddress> _addresses = const [];

  /// One for each address, so that a network going away can't stop the others.
  final List<_Link> _links = [];

  /// Changes with every [publish] and [stop], to end what the last one began.
  int _turn = 0;

  /// While asking whether the name is free, it isn't ours to answer for.
  bool _isProbing = false;
  bool _isTaken = false;

  @override
  set onLost(void Function({required bool isTaken})? callback) =>
      _onLost = callback;

  @override
  Future<bool> publish(String host, List<LanAddress> addresses) async {
    await stop();
    final turn = ++_turn;
    _host = host;
    _addresses = addresses;
    _isProbing = true;
    _isTaken = false;
    await _setMulticastLock(true);
    for (final address in addresses) {
      await _open(address, turn);
    }

    for (var i = 0; i < 3 && !_isTaken; i++) {
      for (final link in List.of(_links)) {
        link.send(mdnsQuery(host));
      }
      await Future<void>.delayed(_probeGap);
      if (_turn != turn) return false; // Stopped meanwhile.
    }
    if (_isTaken || _links.isEmpty) {
      final isTaken = _isTaken;
      await stop();
      if (isTaken) return false;
      throw const SocketException('No network for a local name');
    }

    _isProbing = false;
    _announce();
    // Once more, in case the first was lost.
    Timer(const Duration(seconds: 1), () {
      if (_turn == turn) _announce();
    });
    return true;
  }

  @override
  Future<void> stop() async {
    if (_addresses.isEmpty) return;
    if (!_isProbing) _announce(ttl: 0);
    _turn++;
    _addresses = const [];
    for (final link in _links) {
      link.close();
    }
    _links.clear();
    await _setMulticastLock(false);
  }

  /// Opens a link for [address], and again whenever the network closes it.
  Future<void> _open(LanAddress address, int turn) async {
    _Link? link;
    try {
      link = await _Link.open(address);
    } catch (e) {
      debugPrint('Local name: no multicast on ${address.address}: $e');
    }
    if (_turn != turn) {
      link?.close();
      return;
    }

    void reopenLater() => Timer(_reopenAfter, () {
      if (_turn == turn) _open(address, turn);
    });
    if (link == null) return reopenLater();

    final opened = link;
    _links.add(opened);
    opened.listen(
      onDatagram: (datagram) => _onDatagram(opened, datagram),
      onClosed: () {
        if (_links.remove(opened) && _turn == turn) reopenLater();
      },
    );
    if (!_isProbing) opened.send(_answerFrom(opened));
  }

  void _onDatagram(_Link link, Datagram datagram) {
    final message = MdnsMessage.tryParse(datagram.data);
    if (message == null) return;
    if (message.isResponse) {
      _checkForRival(link, message);
    } else if (!_isProbing) {
      for (final question in message.questions) {
        if (question.name == _host) {
          _answer(link, question, message.id, datagram);
        }
      }
    }
  }

  void _checkForRival(_Link link, MdnsMessage message) {
    for (final (:name, :address, :ttl) in message.addresses) {
      // Our own answers come back too, also by way of some routers.
      if (name != _host || ttl == 0 || _isOurs(address)) continue;
      if (_isProbing) {
        _isTaken = true;
        return;
      }
      // Two networks joined, or both started at once. Both devices see this,
      // so the rule has to give each the opposite answer.
      if (_isHigher(address, link.address.rawAddress)) {
        _onLost?.call(isTaken: true);
        return;
      }
      link.send(_answerFrom(link));
    }
  }

  void _answer(_Link link, MdnsQuestion question, int id, Datagram from) {
    // A plain DNS client asks from any other port, and only hears a reply that
    // is sent straight back to it.
    if (from.port != kMdnsPort) {
      link.send(
        mdnsAnswer(
          _host,
          link.address.rawAddress,
          questionType: question.type,
          replyTo: question,
          id: id,
        ),
        to: from,
      );
      return;
    }
    final answer = _answerFrom(link, questionType: question.type);
    if (question.wantsUnicast) link.send(answer, to: from);
    link.send(answer);
  }

  void _announce({int ttl = kMdnsTtl}) {
    for (final link in List.of(_links)) {
      link.send(_answerFrom(link, ttl: ttl));
    }
  }

  /// Each network hears the address that works there.
  Uint8List _answerFrom(
    _Link link, {
    int questionType = 1,
    int ttl = kMdnsTtl,
  }) => mdnsAnswer(
    _host,
    link.address.rawAddress,
    questionType: questionType,
    ttl: ttl,
  );

  bool _isOurs(List<int> address) =>
      _addresses.any((ours) => ours.address == address.join('.'));

  static bool _isHigher(List<int> a, List<int> b) {
    for (var i = 0; i < 4; i++) {
      if (a[i] != b[i]) return a[i] > b[i];
    }
    return false;
  }

  Future<void> _setMulticastLock(bool isHeld) async {
    if (!Platform.isAndroid) return;
    try {
      await _lock.invokeMethod<void>(isHeld ? 'acquire' : 'release');
    } catch (e) {
      debugPrint('Local name: multicast lock: $e');
    }
  }
}

/// Multicast on one network.
class _Link {
  _Link._(this.address, this._socket);

  static final InternetAddress _group = InternetAddress('224.0.0.251');

  /// `IP_MULTICAST_ALL` on Linux and Android. While it is on, a socket also
  /// hears the networks that other sockets have joined.
  static const int _optionMulticastAll = 49;

  final InternetAddress address;
  final RawDatagramSocket _socket;
  bool _isClosed = false;

  static Future<_Link> open(LanAddress on) async {
    final address = InternetAddress(on.address);
    final interface = (await NetworkInterface.list(
      type: InternetAddressType.IPv4,
    )).firstWhere((i) => i.index == on.interface);
    final socket = await RawDatagramSocket.bind(
      // Bound to the group, this hears only multicast on Linux and Android, so
      // it can't take replies meant for the system or the Cast SDK, which
      // share the port. Windows can't bind to a group.
      Platform.isWindows ? InternetAddress.anyIPv4 : _group,
      kMdnsPort,
      reuseAddress: true,
      ttl: 255,
    );
    try {
      if (Platform.isAndroid || Platform.isLinux) {
        socket.setRawOption(
          RawSocketOption.fromInt(
            RawSocketOption.levelIPv4,
            _optionMulticastAll,
            0,
          ),
        );
      }
      socket
        ..setRawOption(
          RawSocketOption(
            RawSocketOption.levelIPv4,
            RawSocketOption.IPv4MulticastInterface,
            address.rawAddress,
          ),
        )
        ..joinMulticast(_group, interface);
    } catch (_) {
      socket.close();
      rethrow;
    }
    return _Link._(address, socket);
  }

  /// Dart closes the socket after any error, even one failed send, which is
  /// usual while a network comes or goes.
  void listen({
    required void Function(Datagram datagram) onDatagram,
    required void Function() onClosed,
  }) => _socket.listen(
    (event) {
      if (event != RawSocketEvent.read) return;
      for (var d = _socket.receive(); d != null; d = _socket.receive()) {
        onDatagram(d);
      }
    },
    onError: (Object e) => debugPrint('Local name: ${address.address}: $e'),
    onDone: () {
      _isClosed = true;
      onClosed();
    },
  );

  /// To everyone on the network, or straight back to whoever sent [to].
  void send(Uint8List message, {Datagram? to}) {
    if (_isClosed) return;
    try {
      _socket.send(message, to?.address ?? _group, to?.port ?? kMdnsPort);
    } catch (e) {
      debugPrint('Local name: could not send from ${address.address}: $e');
    }
  }

  void close() {
    _isClosed = true;
    _socket.close();
  }
}
