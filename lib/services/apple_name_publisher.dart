import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import 'local_name_publisher.dart';

typedef _Ref = Pointer<Void>;
typedef _ReplyC = Void Function(_Ref, _Ref, Uint32, Int32, Pointer<Void>);

/// Publishes the name through the system's own Bonjour service (`dns_sd.h`).
///
/// iOS only lets an app use multicast itself with an entitlement that Apple
/// has to approve. Asking the system needs just the local network permission,
/// which Cast already asks for. Calling it from Dart keeps this the same on
/// iOS and macOS, with nothing to add to either Xcode project.
class AppleNamePublisher implements LocalNamePublisher {
  static const int _flagUnique = 0x20;
  static const int _errorNameConflict = -65548;
  static const int _typeA = 1;
  static const int _classIn = 1;
  static const int _ttl = 120;

  final _DnsSd _api = _DnsSd();
  void Function({required bool isTaken})? _onLost;

  _Ref? _connection;
  NativeCallable<_ReplyC>? _reply;

  /// Replies arrive in the queue of the connection they belong to.
  late final Pointer<Void> _queue = using(
    (arena) => _api.createQueue(
      'church_presenter.local_name'.toNativeUtf8(allocator: arena),
      nullptr,
    ),
  );

  @override
  set onLost(void Function({required bool isTaken})? callback) =>
      _onLost = callback;

  @override
  Future<bool> publish(String host, List<LanAddress> addresses) async {
    await stop();
    final result = Completer<bool>();
    late final NativeCallable<_ReplyC> reply;
    reply = NativeCallable<_ReplyC>.listener((
      _Ref _,
      _Ref _,
      int _,
      int error,
      Pointer<Void> _,
    ) {
      if (_reply != reply) return; // From a name that was replaced.
      final isTaken = error == _errorNameConflict;
      if (!result.isCompleted) {
        // Another network may still accept it after any other error.
        if (error == 0 || isTaken) result.complete(!isTaken);
      } else if (error != 0) {
        _onLost?.call(isTaken: isTaken);
      }
    });
    _reply = reply;

    using((arena) {
      final connection = arena<_Ref>();
      _check(_api.createConnection(connection));
      _connection = connection.value;
      _check(_api.setQueue(connection.value, _queue));

      final name = host.toNativeUtf8(allocator: arena);
      var error = 0;
      var registered = 0;
      for (final (:interface, :address) in addresses) {
        final data = arena<Uint8>(4)
          ..asTypedList(4).setAll(0, InternetAddress(address).rawAddress);
        error = _api.registerRecord(
          connection.value,
          arena<_Ref>(),
          _flagUnique,
          interface,
          name,
          _typeA,
          _classIn,
          4,
          data,
          _ttl,
          reply.nativeFunction,
          nullptr,
        );
        if (error == 0) registered++;
      }
      if (registered == 0) _check(error);
    });
    return result.future.timeout(const Duration(seconds: 8));
  }

  @override
  Future<void> stop() async {
    final connection = _connection;
    final reply = _reply;
    _connection = null;
    _reply = null;
    if (connection != null) {
      // In the queue, so that it can't run into a reply being delivered.
      _api.runInQueue(_queue, connection, _api.release);
    }
    reply?.close();
  }

  void _check(int error) {
    if (error != 0) throw StateError('Bonjour error $error');
  }
}

class _DnsSd {
  final DynamicLibrary _system = DynamicLibrary.process();

  late final createConnection = _system
      .lookupFunction<
        Int32 Function(Pointer<_Ref>),
        int Function(Pointer<_Ref>)
      >('DNSServiceCreateConnection');

  late final setQueue = _system
      .lookupFunction<
        Int32 Function(_Ref, Pointer<Void>),
        int Function(_Ref, Pointer<Void>)
      >('DNSServiceSetDispatchQueue');

  late final registerRecord = _system
      .lookupFunction<
        Int32 Function(
          _Ref,
          Pointer<_Ref>,
          Uint32,
          Uint32,
          Pointer<Utf8>,
          Uint16,
          Uint16,
          Uint16,
          Pointer<Uint8>,
          Uint32,
          Pointer<NativeFunction<_ReplyC>>,
          Pointer<Void>,
        ),
        int Function(
          _Ref,
          Pointer<_Ref>,
          int,
          int,
          Pointer<Utf8>,
          int,
          int,
          int,
          Pointer<Uint8>,
          int,
          Pointer<NativeFunction<_ReplyC>>,
          Pointer<Void>,
        )
      >('DNSServiceRegisterRecord');

  late final release = _system
      .lookup<NativeFunction<Void Function(Pointer<Void>)>>(
        'DNSServiceRefDeallocate',
      );

  late final createQueue = _system
      .lookupFunction<
        Pointer<Void> Function(Pointer<Utf8>, Pointer<Void>),
        Pointer<Void> Function(Pointer<Utf8>, Pointer<Void>)
      >('dispatch_queue_create');

  late final runInQueue = _system
      .lookupFunction<
        Void Function(
          Pointer<Void>,
          Pointer<Void>,
          Pointer<NativeFunction<Void Function(Pointer<Void>)>>,
        ),
        void Function(
          Pointer<Void>,
          Pointer<Void>,
          Pointer<NativeFunction<Void Function(Pointer<Void>)>>,
        )
      >('dispatch_sync_f');
}
