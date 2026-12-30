import 'dart:convert';
import 'dart:typed_data';

/// The little of multicast DNS (RFC 6762) needed to answer for one name:
/// reading questions and addresses, and writing a question or an answer.
/// `MdnsResponder` does the networking.
const int kMdnsPort = 5353;

/// How long displays may keep the address, in seconds.
const int kMdnsTtl = 120;

const int _typeA = 1;
const int _typeNsec = 47;
const int _typeAny = 255;
const int _classIn = 1;

/// Top bit of the class: "answer me directly" in a question, "forget the
/// address you had" in an answer.
const int _topBit = 0x8000;

typedef MdnsQuestion = ({String name, int type, bool wantsUnicast});
typedef MdnsAddress = ({String name, List<int> address, int ttl});

class MdnsMessage {
  const MdnsMessage({
    required this.id,
    required this.isResponse,
    required this.questions,
    required this.addresses,
  });

  final int id;
  final bool isResponse;
  final List<MdnsQuestion> questions;

  /// The IPv4 addresses in it, from every section.
  final List<MdnsAddress> addresses;

  /// Null if [data] is not a DNS message. Anyone on the network can send
  /// anything, so nothing in it is trusted.
  static MdnsMessage? tryParse(Uint8List data) {
    try {
      return _Reader(data).message();
    } on FormatException {
      return null;
    }
  }
}

/// Asks whether anyone has [host] already.
Uint8List mdnsQuery(String host) {
  final writer = _Writer()..header(questions: 1);
  writer
    ..name(host)
    ..uint16(_typeAny)
    ..uint16(_classIn);
  return writer.take();
}

/// Says that [host] is at [address].
///
/// A question about anything but the IPv4 address gets "there is only an IPv4
/// address". Without that answer, a browser asking for IPv6 as well waits
/// several seconds before it opens the page.
///
/// [replyTo] is a question from a plain DNS client, which wants its own
/// question and [id] back. A [ttl] of 0 takes the name back.
Uint8List mdnsAnswer(
  String host,
  List<int> address, {
  int questionType = _typeA,
  MdnsQuestion? replyTo,
  int id = 0,
  int ttl = kMdnsTtl,
}) {
  final isPlain = replyTo != null;
  final recordClass = isPlain ? _classIn : _classIn | _topBit;
  // Plain clients don't hear about changes, so they must ask again soon.
  final seconds = isPlain && ttl > 10 ? 10 : ttl;
  final writer = _Writer()
    ..header(
      id: id,
      flags: 0x8400, // An answer, from the one who decides.
      questions: isPlain ? 1 : 0,
      answers: 1,
      additional: 1,
    );
  if (replyTo != null) {
    writer
      ..name(replyTo.name)
      ..uint16(replyTo.type)
      ..uint16(_classIn);
  }

  void writeAddress() => writer
    ..name(host)
    ..uint16(_typeA)
    ..uint16(recordClass)
    ..uint32(seconds)
    ..uint16(4)
    ..bytes(address);

  void writeOnlyIpv4() {
    final data =
        (_Writer()
              ..name(host)
              // One byte of types, with only the bit for A set.
              ..bytes([0, 1, 0x40]))
            .take();
    writer
      ..name(host)
      ..uint16(_typeNsec)
      ..uint16(recordClass)
      ..uint32(seconds)
      ..uint16(data.length)
      ..bytes(data);
  }

  if (questionType == _typeA || questionType == _typeAny) {
    writeAddress();
    writeOnlyIpv4();
  } else {
    writeOnlyIpv4();
    writeAddress();
  }
  return writer.take();
}

class _Writer {
  final BytesBuilder _out = BytesBuilder();

  void bytes(List<int> value) => _out.add(value);

  void uint16(int value) => bytes([value >> 8 & 0xff, value & 0xff]);

  void uint32(int value) {
    uint16(value >> 16);
    uint16(value);
  }

  void header({
    int id = 0,
    int flags = 0,
    int questions = 0,
    int answers = 0,
    int additional = 0,
  }) {
    for (final value in [id, flags, questions, answers, 0, additional]) {
      uint16(value);
    }
  }

  void name(String value) {
    for (final label in value.split('.')) {
      final encoded = utf8.encode(label);
      _out
        ..addByte(encoded.length)
        ..add(encoded);
    }
    _out.addByte(0);
  }

  Uint8List take() => _out.takeBytes();
}

class _Reader {
  _Reader(this._data);

  final Uint8List _data;
  int _at = 0;

  int _byte([int? at]) {
    final index = at ?? _at++;
    if (index >= _data.length) throw const FormatException('Too short');
    return _data[index];
  }

  int _uint16() => _byte() << 8 | _byte();
  int _uint32() => _uint16() << 16 | _uint16();

  MdnsMessage message() {
    final id = _uint16();
    final flags = _uint16();
    final questionCount = _uint16();
    final recordCount = _uint16() + _uint16() + _uint16();

    final questions = <MdnsQuestion>[];
    for (var i = 0; i < questionCount; i++) {
      final name = _name();
      final type = _uint16();
      final wantsUnicast = _uint16() & _topBit != 0;
      questions.add((name: name, type: type, wantsUnicast: wantsUnicast));
    }

    final addresses = <MdnsAddress>[];
    for (var i = 0; i < recordCount; i++) {
      final name = _name();
      final type = _uint16();
      _uint16(); // The class.
      final ttl = _uint32();
      final length = _uint16();
      final end = _at + length;
      if (end > _data.length) throw const FormatException('Too short');
      if (type == _typeA && length == 4) {
        addresses.add((name: name, address: _data.sublist(_at, end), ttl: ttl));
      }
      _at = end;
    }
    return MdnsMessage(
      id: id,
      isResponse: flags & 0x8000 != 0,
      questions: questions,
      addresses: addresses,
    );
  }

  /// A name can end in a pointer to an earlier one. Each pointer has to go
  /// further back than the last, so a message can't send this in circles.
  String _name() {
    final labels = <String>[];
    var at = _at;
    var earliest = _at;
    var hasJumped = false;
    while (true) {
      final length = _byte(at);
      if (length >= 0xc0) {
        final target = (length & 0x3f) << 8 | _byte(at + 1);
        if (!hasJumped) _at = at + 2;
        if (target >= earliest) throw const FormatException('Bad pointer');
        hasJumped = true;
        earliest = at = target;
        continue;
      }
      if (length > 63) throw const FormatException('Bad name');
      at++;
      if (length == 0) break;
      if (at + length > _data.length) throw const FormatException('Too short');
      labels.add(
        utf8.decode(_data.sublist(at, at + length), allowMalformed: true),
      );
      at += length;
    }
    if (!hasJumped) _at = at;
    return labels.join('.').toLowerCase();
  }
}
