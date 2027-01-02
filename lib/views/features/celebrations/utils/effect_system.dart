import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../models/background_preset.dart';
import '../../../../models/celebration.dart';

/// Confetti, balloons, fireworks and the rest, for the preview in the app.
///
/// Displays draw the same effects in `assets/presenter/web/celebration.js`.
/// Change both together, or the preview will no longer match the display.
///
/// Positions are on a [kSlideSize] slide; [paint] scales them to any size.
class EffectSystem {
  EffectSystem({int? seed}) : _random = math.Random(seed);

  static const Map<SlideEffect, int> _perSlide = {
    SlideEffect.confetti: 110,
    SlideEffect.petals: 56,
    SlideEffect.balloons: 13,
    SlideEffect.snow: 130,
    SlideEffect.sparkles: 34,
  };

  static const Map<SlideEffect, int> _perBurst = {
    SlideEffect.confetti: 200,
    SlideEffect.balloons: 20,
    SlideEffect.fireworks: 7,
    SlideEffect.sparkles: 60,
  };

  /// Sparks from one rocket.
  static const int _sparks = 46;

  /// Tapping an effect over and over would pile up thousands of pieces.
  static const int _maxBursts = 3;

  final math.Random _random;
  SlideEffect _effect = SlideEffect.none;
  int _amount = 50;
  BackgroundPreset _layout = kPlainPreset;

  /// Pieces that belong to the slide.
  List<_Piece> _ambient = [];

  /// Pieces from a burst, and rockets.
  List<_Piece> _shots = [];
  double _nextRocket = 0;
  double _clock = 0;

  /// Whether anything moves. When false there is no need to keep painting.
  bool get isBusy =>
      _shots.isNotEmpty ||
      _effect != SlideEffect.none ||
      _layout.glows.isNotEmpty;

  @visibleForTesting
  int get burstPieceCount => _shots.length;

  void configure(CelebrationSlide slide) {
    if (slide.effect != _effect) _ambient = [];
    _effect = slide.effect;
    _amount = slide.amount;
    _layout = slide.layout;
  }

  /// Runs ahead a few seconds, so a slide doesn't open with an empty sky.
  void warmUp() {
    for (var i = 0; i < 150; i++) {
      step(0.05);
    }
  }

  void step(double dt) {
    _clock += dt;
    final wanted = ((_perSlide[_effect] ?? 0) * _amount / 50).round();
    if (_ambient.length > wanted) _ambient.length = wanted;
    while (_ambient.length < wanted) {
      _ambient.add(_makePiece(_effect));
    }

    if (_effect == SlideEffect.fireworks) {
      _nextRocket -= dt;
      if (_nextRocket <= 0) {
        _shots.add(_makeRocket());
        _nextRocket = _between(0.45, 1.2) * 50 / _amount;
      }
    }

    for (var i = 0; i < _ambient.length; i++) {
      if (!_ambient[i].move(dt)) _ambient[i] = _recycled(_effect);
    }
    final next = <_Piece>[];
    for (final piece in _shots) {
      if (piece.move(dt)) {
        next.add(piece);
      } else if (piece.kind == _Kind.rocket) {
        next.addAll(_explode(piece));
      }
    }
    _shots = next;
  }

  /// How many pieces a burst may add: fewer than usual, or none, while the
  /// bursts before it are still on screen. A rocket counts as all its sparks.
  int _burstSize(SlideEffect effect) {
    final usual = _perBurst[effect] ?? 0;
    final weight = effect == SlideEffect.fireworks ? _sparks : 1;
    var room = usual * weight * _maxBursts;
    for (final piece in _shots) {
      room -= switch ((effect, piece.kind)) {
        (SlideEffect.fireworks, _Kind.rocket) => _sparks,
        (SlideEffect.fireworks, _Kind.spark) ||
        (SlideEffect.confetti, _Kind.confetti) ||
        (SlideEffect.balloons, _Kind.balloon) ||
        (SlideEffect.sparkles, _Kind.sparkle) => 1,
        _ => 0,
      };
    }
    return (room ~/ weight).clamp(0, usual);
  }

  /// Fires [effect] once, on top of the slide's own effect.
  void fire(SlideEffect effect) {
    final count = _burstSize(effect);
    switch (effect) {
      case SlideEffect.confetti:
        for (var i = 0; i < count; i++) {
          final fromLeft = i.isEven;
          final angle = _between(0.85, 1.4);
          final speed = _between(560, 1250);
          _shots.add(
            _makePiece(effect)
              ..x = fromLeft ? -10 : 1290
              ..y = 730
              ..vx = math.cos(angle) * speed * (fromLeft ? 1 : -1)
              ..vy = -math.sin(angle) * speed
              ..maxFall = _between(130, 230),
          );
        }
      case SlideEffect.balloons:
        for (var i = 0; i < count; i++) {
          _shots.add(
            _makePiece(effect)
              ..y = _between(770, 1050)
              ..vy = _between(170, 270),
          );
        }
      case SlideEffect.fireworks:
        for (var i = 0; i < count; i++) {
          _shots.add(_makeRocket(delay: i * 0.28));
        }
      case SlideEffect.sparkles:
        for (var i = 0; i < count; i++) {
          _shots.add(_makePiece(effect)..age = -_between(0, 0.8));
        }
      case SlideEffect.snow || SlideEffect.petals || SlideEffect.none:
        break;
    }
  }

  // ----------------------------------------------------------------- pieces

  double _between(double from, double to) =>
      from + _random.nextDouble() * (to - from);

  Color _pickColor([int? firstOnly]) {
    final colors = _layout.palette;
    return colors[_random.nextInt(math.min(firstOnly ?? 99, colors.length))];
  }

  _Piece _makePiece(SlideEffect effect) {
    const turn = 2 * math.pi;
    switch (effect) {
      case SlideEffect.confetti || SlideEffect.none || SlideEffect.fireworks:
        return _Piece(_Kind.confetti, _pickColor())
          ..x = _between(0, 1280)
          ..y = _between(-760, -20)
          ..vx = _between(-25, 25)
          ..vy = _between(95, 190)
          ..w = _between(9, 17)
          ..h = _between(14, 26)
          ..angle = _between(0, turn)
          ..spin = _between(-2.5, 2.5)
          ..phase = _between(0, turn)
          ..rate = _between(3, 8);
      case SlideEffect.petals:
        return _Piece(_Kind.petal, _pickColor(3))
          ..x = _between(0, 1280)
          ..y = _between(-760, -20)
          ..vx = _between(10, 45)
          ..vy = _between(50, 105)
          ..w = _between(8, 13)
          ..h = _between(14, 22)
          ..angle = _between(0, turn)
          ..spin = _between(-1.4, 1.4)
          ..phase = _between(0, turn)
          ..rate = _between(1.5, 3);
      case SlideEffect.balloons:
        return _Piece(_Kind.balloon, _pickColor())
          ..x = _between(40, 1240)
          ..y = _between(780, 1660)
          ..vy = _between(75, 135)
          ..w = _between(34, 52)
          ..phase = _between(0, turn)
          ..rate = _between(0.7, 1.4);
      case SlideEffect.snow:
        return _Piece(
            _Kind.snow,
            Colors.white.withValues(alpha: _between(0.55, 0.95)),
          )
          ..x = _between(0, 1280)
          ..y = _between(-740, -10)
          ..vy = _between(45, 115)
          ..w = _between(2, 6.5)
          ..phase = _between(0, turn)
          ..rate = _between(0.5, 1.4);
      case SlideEffect.sparkles:
        return _Piece(_Kind.sparkle, _pickColor(2))
          ..x = _between(30, 1250)
          ..y = _between(20, 640)
          ..w = _between(9, 26)
          ..age = -_between(0, 2)
          ..life = _between(1.2, 2.6);
    }
  }

  /// A piece that has left the screen comes back at the edge it started from.
  _Piece _recycled(SlideEffect effect) {
    final piece = _makePiece(effect);
    switch (effect) {
      case SlideEffect.balloons:
        piece.y = 800;
      case SlideEffect.sparkles:
        piece.age = 0;
      default:
        piece.y = -30;
    }
    return piece;
  }

  _Piece _makeRocket({double delay = 0}) => _Piece(_Kind.rocket, _pickColor())
    ..x = _between(130, 1150)
    ..y = kSlideSize.height + delay * 560
    ..top = _between(90, 320);

  List<_Piece> _explode(_Piece rocket) => [
    for (var i = 0; i < _sparks; i++)
      () {
        final inner = i % 3 == 0;
        final angle = i / _sparks * 2 * math.pi;
        final speed = inner ? _between(70, 150) : _between(190, 260);
        return _Piece(_Kind.spark, inner ? Colors.white : rocket.color)
          ..x = rocket.x
          ..y = rocket.y
          ..vx = math.cos(angle) * speed
          ..vy = math.sin(angle) * speed
          ..life = _between(1.1, 1.8);
      }(),
  ];

  // ---------------------------------------------------------------- drawing

  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // Same crop as the scene behind it.
    final scale = math.max(
      size.width / kSlideSize.width,
      size.height / kSlideSize.height,
    );
    canvas.translate(
      (size.width - kSlideSize.width * scale) / 2,
      (size.height - kSlideSize.height * scale) / 2,
    );
    canvas.scale(scale);

    // Candle flames and the star shimmer.
    for (final (i, (x, y, radius)) in _layout.glows.indexed) {
      final pulse = math.sin(_clock * 5 + i * 1.9);
      canvas.drawCircle(
        Offset(x, y),
        radius * (1.12 + pulse * 0.08),
        Paint()
          ..color = const Color(
            0xFFFFE9A8,
          ).withValues(alpha: 0.12 + pulse * 0.07),
      );
    }
    for (final piece in _ambient) {
      piece.draw(canvas);
    }
    for (final piece in _shots) {
      piece.draw(canvas);
    }
    canvas.restore();
  }
}

enum _Kind { confetti, petal, balloon, snow, sparkle, rocket, spark }

class _Piece {
  _Piece(this.kind, this.color);

  final _Kind kind;
  final Color color;
  double x = 0, y = 0, vx = 0, vy = 0;
  double w = 0, h = 0;
  double angle = 0, spin = 0;
  double phase = 0, rate = 0;
  double age = 0, life = 0;

  /// Where a rocket bursts.
  double top = 0;

  /// Set on confetti fired from a cannon: it rises, then flutters down at
  /// this speed.
  double? maxFall;

  /// False once it has left the screen or burnt out.
  bool move(double dt) {
    switch (kind) {
      case _Kind.rocket:
        y -= 560 * dt;
        return y > top;
      case _Kind.spark:
        final drag = 1 - 1.5 * dt;
        vx *= drag;
        vy = vy * drag + 95 * dt;
        x += vx * dt;
        y += vy * dt;
        age += dt;
        return age < life;
      case _Kind.sparkle:
        age += dt;
        return age < life;
      case _Kind.balloon:
        phase += rate * dt;
        y -= vy * dt;
        x += math.sin(phase) * 16 * dt;
        return y > -170;
      case _Kind.snow:
        phase += rate * dt;
        y += vy * dt;
        x += math.sin(phase) * 18 * dt;
        return y < 735;
      case _Kind.confetti || _Kind.petal:
        phase += rate * dt;
        angle += spin * dt;
        final fall = maxFall;
        if (fall != null) {
          vx *= 1 - 1.1 * dt;
          vy = math.min(fall, vy + 780 * dt);
        }
        x += (vx + math.sin(phase) * 26) * dt;
        y += vy * dt;
        return y < 750;
    }
  }

  void draw(Canvas canvas) {
    final paint = Paint()..color = color;
    switch (kind) {
      case _Kind.snow:
        canvas.drawCircle(Offset(x, y), w, paint);
      case _Kind.rocket:
        if (y < kSlideSize.height) {
          canvas.drawRect(Rect.fromLTWH(x - 2, y, 4, 26), paint);
        }
      case _Kind.spark:
        final left = (1 - age / life).clamp(0.0, 1.0);
        canvas.drawLine(
          Offset(x, y),
          Offset(x - vx * 0.07, y - vy * 0.07),
          paint
            ..color = color.withValues(alpha: left)
            ..strokeWidth = 2 + left * 3
            ..strokeCap = StrokeCap.round,
        );
      case _Kind.sparkle:
        if (age < 0) return;
        final glow = math.sin(math.pi * age / life).clamp(0.0, 1.0);
        canvas.drawPath(
          _star(w * (0.6 + glow * 0.4)).shift(Offset(x, y)),
          paint..color = color.withValues(alpha: glow),
        );
      case _Kind.balloon:
        _drawBalloon(canvas, paint);
      case _Kind.petal:
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.scale(0.45 + math.cos(phase).abs() * 0.55, 1);
        canvas.drawPath(
          Path()
            ..moveTo(0, -h / 2)
            ..quadraticBezierTo(w, 0, 0, h / 2)
            ..quadraticBezierTo(-w, 0, 0, -h / 2),
          paint..color = color.withValues(alpha: 0.9),
        );
        canvas.restore();
      case _Kind.confetti:
        final turn = math.cos(phase);
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.scale(1, math.max(0.12, turn.abs()));
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: w, height: h),
          paint..color = color.withValues(alpha: turn < 0 ? 0.72 : 1),
        );
        canvas.restore();
    }
  }

  static Path _star(double r) {
    final pinch = r * 0.12;
    return Path()
      ..moveTo(0, -r)
      ..quadraticBezierTo(pinch, -pinch, r, 0)
      ..quadraticBezierTo(pinch, pinch, 0, r)
      ..quadraticBezierTo(-pinch, pinch, -r, 0)
      ..quadraticBezierTo(-pinch, -pinch, 0, -r);
  }

  void _drawBalloon(Canvas canvas, Paint paint) {
    final height = w * 1.22;
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(math.sin(phase) * 0.07);
    canvas.drawPath(
      Path()
        ..moveTo(0, height)
        ..quadraticBezierTo(-14, height + 40, 4, height + 92),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: w * 2, height: height * 2),
      paint,
    );
    canvas.drawPath(
      Path()
        ..moveTo(-7, height + 9)
        ..lineTo(7, height + 9)
        ..lineTo(0, height - 5)
        ..close(),
      paint,
    );
    canvas.translate(-w * 0.38, -height * 0.42);
    canvas.rotate(0.5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset.zero,
        width: w * 0.26,
        height: height * 0.48,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.5),
    );
    canvas.restore();
  }
}
