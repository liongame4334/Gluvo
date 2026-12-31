import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Ortak animasyonlar. "Hareketi Azalt" açıksa süre sıfırlanır.
Duration motion(BuildContext c, [int ms = 320]) =>
    MediaQuery.of(c).disableAnimations ? Duration.zero : Duration(milliseconds: ms);

/// Değer değişince yenisi alttan kayarak gelir. Ara sayılar üretmez:
/// ekranda hiçbir zaman ölçülmemiş bir şeker değeri görünmez.
class Swap extends StatelessWidget {
  final String id;
  final Widget child;
  const Swap(this.id, {super.key, required this.child});

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: motion(context, 260),
        switchInCurve: Curves.easeOutCubic,
        // Eski değer hemen kaybolur, iki sayı üst üste binmez.
        reverseDuration: Duration.zero,
        layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, if (current != null) current]),
        transitionBuilder: (w, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, .18), end: Offset.zero).animate(a),
              child: w),
        ),
        child: KeyedSubtree(key: ValueKey(id), child: child),
      );
}

/// [trigger] değişince girişi yeniden oynatır; alt ağacın durumu korunur.
/// wipe: soldan sağa açılır (grafik). Aksi halde hafifçe yükselerek belirir.
class Replay extends StatefulWidget {
  final Object trigger;
  final bool wipe;
  final Widget child;
  const Replay({super.key, required this.trigger, this.wipe = false, required this.child});

  @override
  State<Replay> createState() => _ReplayState();
}

class _ReplayState extends State<Replay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  void _play() {
    _c.duration = motion(context, widget.wipe ? 650 : 320);
    _c.forward(from: 0);
  }

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      _play();
    }
  }

  @override
  void didUpdateWidget(Replay old) {
    super.didUpdateWidget(old);
    if (old.trigger != widget.trigger) _play();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.wipe
      ? AnimatedBuilder(
          animation: _a,
          child: widget.child,
          builder: (_, child) => ClipRect(clipper: _Wipe(_a.value), child: child),
        )
      : FadeTransition(
          opacity: _a,
          child: SlideTransition(
              position: Tween(begin: const Offset(0, .025), end: Offset.zero).animate(_a),
              child: widget.child),
        );
}

class _Wipe extends CustomClipper<Rect> {
  final double t;
  _Wipe(this.t);
  @override
  Rect getClip(Size s) => Rect.fromLTWH(0, 0, s.width * t, s.height);
  @override
  bool shouldReclip(_Wipe old) => old.t != t;
}

/// Sensör bağlıyken yavaşça nefes alır.
class Pulse extends StatefulWidget {
  final bool active;
  final Widget child;
  const Pulse({super.key, required this.active, required this.child});
  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200), value: 1);

  void _sync() {
    if (widget.active && !MediaQuery.of(context).disableAnimations) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
      _c.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: Tween(begin: .35, end: 1.0).animate(_c), child: widget.child);
}

/// Alt sekme simgesi: seçilince sekmeye özgü kısa bir hareket yapar.
/// 0: istatistik zıplar, 1: grafik kayar, 2: sensör büyür, 3: çark döner.
class TabIcon extends StatefulWidget {
  final int index;
  final bool selected;
  final Widget child;
  const TabIcon(this.index, {super.key, required this.selected, required this.child});
  @override
  State<TabIcon> createState() => _TabIconState();
}

class _TabIconState extends State<TabIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this);
  bool _started = false;

  void _play() {
    _c.duration = motion(context, 500);
    _c.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started && widget.selected) _play();
    _started = true;
  }

  @override
  void didUpdateWidget(TabIcon old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _play();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (_, child) {
          final t = _c.value;
          final wave = math.sin(t * math.pi); // 0 → 1 → 0
          return switch (widget.index) {
            0 => Transform.translate(offset: Offset(0, -6 * wave), child: child),
            1 => Transform.translate(
                offset: Offset(5 * math.sin(t * 2 * math.pi), 0), child: child),
            2 => Transform.scale(scale: 1 + .3 * wave, child: child),
            _ => Transform.rotate(
                angle: Curves.easeInOut.transform(t) * math.pi, child: child),
          };
        },
      );
}
