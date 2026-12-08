import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../painters.dart';
import '../theme.dart';
import '../widgets.dart';

/// OTONOM KONTROL – tek ekranda: İHA başına komut kartları (ARM / KALKIŞ / EVE DÖN / İNİŞ),
/// fotoğraf zeminli sürü haritası (radar, pusula, 10 m / 20 m halkaları), yandan (pitch) ve arkadan (roll) görünüm,
/// komut terminali ve joystick / manuel kumanda.
/// Not: şu an tamamı simülasyondur (gerçek kumanda / MAVLink bağlantısı yok).
class OtonomKontrolPage extends StatefulWidget {
  const OtonomKontrolPage({super.key});

  @override
  State<OtonomKontrolPage> createState() => _OtonomKontrolPageState();
}

enum _Phase { havada, kalkis, inis, yerde }

/// Kart üzerindeki İHA aşaması.
enum _UPh { yerde, arm, kalkis, ucus, rtl, inis }

enum _TK { sys, cmd, ok, warn, err }

class _TL {
  const _TL(this.time, this.who, this.k, this.text);
  final String time;
  final int who; // -1 sürü, 0..2 İHA
  final _TK k;
  final String text;
}

/// Tek İHA'nın kart durumu. [solo] true ise İHA sürüden bağımsız (kendi aşaması / irtifası) komut almıştır.
class _U {
  bool arm = true;
  String mode = 'GUIDED';
  bool solo = false;
  _UPh ph = _UPh.ucus;
  double alt = 20;
  double tz = 20;
  double t = 0;
}

/// Bir İHA'nın formasyon merkezine göre durumu: (r, f) yuva, (rr, ff, dz) eğimden sonra, (dx, dy) dünya ofseti (m).
class _G {
  const _G(this.r, this.f, this.rr, this.ff, this.dz, this.dx, this.dy);
  final double r, f, rr, ff, dz, dx, dy;
}

Paint _fp(Color c) => Paint()..color = c;
Paint _sp(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round;

void _dashLine(Canvas c, Offset a, Offset b, Paint p, double on, double off) {
  final d = b - a;
  final len = d.distance;
  if (len == 0) return;
  final u = d / len;
  for (double x = 0; x < len; x += on + off) {
    c.drawLine(a + u * x, a + u * math.min(x + on, len), p);
  }
}

void _dashCircle(Canvas c, Offset ctr, double r, Paint p) {
  const n = 48;
  const step = 2 * math.pi / n;
  for (int i = 0; i < n; i++) {
    c.drawArc(Rect.fromCircle(center: ctr, radius: r), i * step, step * .45, false, p);
  }
}

/// Koyu kenarlıklı (halo) metin: fotoğraf üzerinde okunur.
void _halo(Canvas c, String t, Offset at, {double size = 10, Color color = Colors.white, FontWeight w = FontWeight.w700, double ls = 0, bool left = false}) {
  final o = TextPainter(
    text: TextSpan(
      text: t,
      style: TextStyle(
        fontSize: size,
        fontWeight: w,
        letterSpacing: ls,
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.8
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xB3000000),
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final f = TextPainter(
    text: TextSpan(text: t, style: TextStyle(fontSize: size, fontWeight: w, letterSpacing: ls, color: color)),
    textDirection: TextDirection.ltr,
  )..layout();
  final off = Offset(left ? at.dx : at.dx - f.width / 2, at.dy - f.height / 2);
  o.paint(c, off);
  f.paint(c, off);
}

class _OtonomKontrolPageState extends State<OtonomKontrolPage> with SingleTickerProviderStateMixin {
  // Formasyon yuvaları (r = sağa, f = ileri; metre). Sıra: İHA-1, İHA-2, İHA-3.
  static const _fs = <List<List<double>>>[
    [[-8, -4.8], [0, 4.8], [8, -4.8]], // Ok Başı: lider önde, kanatlar geride
    [[-8, 4.8], [0, -4.8], [8, 4.8]], // V: kanatlar önde yanlarda, biri geride ortada
    [[-8, 0], [0, 0], [8, 0]], // Çizgi: yan yana
  ];
  static const _fn = ['Ok Başı', 'V', 'Çizgi'];
  static const _slotNames = [
    ['SOL ARKA', 'ÖN · LİDER', 'SAĞ ARKA'],
    ['SOL ÖN', 'ARKA', 'SAĞ ÖN'],
    ['SOL', 'ORTA', 'SAĞ'],
  ];
  static const _ks = [4.0, 5.5, 7.0, 10.0, 14.0]; // yakınlaştırma basamakları (px / m)
  static const _modes = ['GUIDED', 'LOITER', 'BRAKE', 'AUTO', 'RTL', 'LAND', 'STABILIZE'];

  int _tgt = -1; // komut hedefi: -1 sürü, 0..2 İHA
  int _rtab = 0; // sağ panel: 0 terminal, 1 joystick
  int _ki = 2; // yakınlaştırma
  int _mode = 0; // 0 Sürü Hareket Modu, 1 Manevra Modu
  int _form = 0; // 0 Ok Başı, 1 V, 2 Çizgi

  // kumanda çubukları (−1…+1)
  double _p = 0, _r = 0, _t = 0, _w = 0; // pitch, roll, throttle, yaw
  bool _dragL = false, _dragR = false;

  // sürü durumu
  double _cx = 18, _cy = 26, _z = 20, _zTarget = 20, _psi = 0, _th = 0, _ph = 0, _spd = 0, _dev = 0;
  bool _rtl = false;
  _Phase _phase = _Phase.havada;
  late List<List<double>> _sl;
  final List<Offset> _trail = [const Offset(18, 26)];
  double _trT = 0;

  String _toast = '';
  double _toastT = 0;

  final List<_U> _u = [_U(), _U(), _U()];
  final List<_TL> _lines = [];
  final _ctl = TextEditingController();
  final _focus = FocusNode();

  double _el = 0; // geçen süre (sn)
  ui.Image? _photo;

  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _sl = [for (final a in _fs[0]) [...a]];
    _lines.addAll(const [
      _TL('14:12:31', -1, _TK.sys, 'SwarmGCS komut terminali · MAVProxy tarzı · yardım için "help"'),
      _TL('14:12:33', -1, _TK.cmd, 'arm throttle'),
      _TL('14:12:33', 0, _TK.ok, 'ARMED'),
      _TL('14:12:34', 1, _TK.ok, 'ARMED'),
      _TL('14:12:34', 2, _TK.ok, 'ARMED'),
      _TL('14:12:36', -1, _TK.cmd, 'takeoff 20'),
      _TL('14:12:36', 0, _TK.ok, 'Takeoff to 20.0 m'),
      _TL('14:12:36', 1, _TK.ok, 'Takeoff to 20.0 m'),
      _TL('14:12:36', 2, _TK.ok, 'Takeoff to 20.0 m'),
      _TL('14:12:41', -1, _TK.ok, 'Reached target altitude'),
    ]);
    _loadPhoto();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ctl.dispose();
    _focus.dispose();
    _photo?.dispose();
    super.dispose();
  }

  void _loadPhoto() {
    final stream = const AssetImage('assets/map/harita_kare.jpg').resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener(
      (ImageInfo info, bool sync) {
        _photo = info.image.clone();
        stream.removeListener(l);
        if (mounted) setState(() {});
      },
      onError: (Object e, StackTrace? st) {
        stream.removeListener(l);
      },
    );
    stream.addListener(l);
  }

  // ───────────── zaman / log ─────────────

  String _clock() {
    final sec = 14 * 3600 + 12 * 60 + 52 + _el.floor();
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(sec ~/ 3600 % 24)}:${p(sec % 3600 ~/ 60)}:${p(sec % 60)}';
  }

  void _log(int who, _TK k, String text) {
    _lines.add(_TL(_clock(), who, k, text));
    if (_lines.length > 60) _lines.removeAt(0);
  }

  void _note(String t) {
    _toast = t;
    _toastT = 3;
  }

  // ───────────── simülasyon ─────────────

  void _tick(Duration el) {
    final dt = ((el - _last).inMicroseconds / 1e6).clamp(0.0, 0.05).toDouble();
    _last = el;
    _el += dt;
    _advance(dt);
    if (mounted) setState(() {});
  }

  void _advance(double dt) {
    // bırakılan çubuklar merkeze döner (yaylı kumanda)
    if (!_dragL) {
      final k = math.exp(-12 * dt);
      _t *= k;
      _w *= k;
      if (_t.abs() < .01) _t = 0;
      if (_w.abs() < .01) _w = 0;
    }
    if (!_dragR) {
      final k = math.exp(-12 * dt);
      _p *= k;
      _r *= k;
      if (_p.abs() < .01) _p = 0;
      if (_r.abs() < .01) _r = 0;
    }
    final air = _phase == _Phase.havada;
    const rad = math.pi / 180;
    double vx = 0, vy = 0, tp = 0, tr = 0;
    if (_phase == _Phase.kalkis) {
      _z += 4.2 * dt;
      if (_z >= _zTarget) {
        _z = _zTarget;
        _phase = _Phase.havada;
        _note('Sürü kalkışı tamamlandı · kumanda aktif');
        _log(-1, _TK.ok, 'Reached target altitude');
      }
    } else if (_phase == _Phase.inis) {
      _z -= 3.6 * dt;
      if (_z <= 0) {
        _z = 0;
        _phase = _Phase.yerde;
        _rtl = false;
        for (final u in _u) {
          if (!u.solo) {
            u.arm = false;
            u.mode = 'STABILIZE';
          }
        }
        _note('Sürü indi · motorlar durdu');
        _log(-1, _TK.ok, 'Landed · DISARMED');
      }
    } else if (air) {
      _z = (_z + _t * 4 * dt).clamp(3.0, 120.0).toDouble();
      _psi = (_psi + _w * 40 * dt + 360) % 360;
      if (_rtl) {
        final d = math.sqrt(_cx * _cx + _cy * _cy);
        if (d < 1.0) {
          _rtl = false;
          _phase = _Phase.inis;
          for (final u in _u) {
            if (!u.solo) u.mode = 'LAND';
          }
          _log(-1, _TK.warn, 'Home üzerinde · iniş başlıyor');
        } else {
          final step = math.min(d, 8 * dt);
          vx = -_cx / d * 8;
          vy = -_cy / d * 8;
          _cx -= _cx / d * step;
          _cy -= _cy / d * step;
        }
      } else if (_mode == 0) {
        final vf = _p * 8, vr = _r * 8;
        final s = math.sin(_psi * rad), c = math.cos(_psi * rad);
        vx = vr * c + vf * s;
        vy = -vr * s + vf * c;
        _cx += vx * dt;
        _cy += vy * dt;
      } else {
        tp = -_p * 25; // ileri çubuk = burun aşağı (negatif pitch)
        tr = _r * 25;
      }
    }
    // eğim (manevra): yumuşak takip
    final kk = 1 - math.exp(-6 * dt);
    _th += (tp - _th) * kk;
    _ph += (tr - _ph) * kk;
    if (_th.abs() < .02) _th = 0;
    if (_ph.abs() < .02) _ph = 0;
    final climb = _phase == _Phase.kalkis ? 4.2 : (_phase == _Phase.inis ? 3.6 : (air ? _t.abs() * 4 : 0.0));
    _spd = math.sqrt(vx * vx + vy * vy) + climb;
    // formasyon yuvaları hedefe akar
    double dev = 0;
    final tg = _fs[_form];
    final ks = 1 - math.exp(-2.4 * dt);
    for (int i = 0; i < 3; i++) {
      for (int j = 0; j < 2; j++) {
        final dd = tg[i][j] - _sl[i][j];
        _sl[i][j] += dd * ks;
        dev = math.max(dev, dd.abs());
      }
    }
    if (dev < .02) _sl = [for (final a in tg) [...a]];
    _dev = dev;
    // iz
    _trT += dt;
    if (_trT > .2) {
      _trT = 0;
      final cur = Offset(_cx, _cy);
      if ((_trail.last - cur).distance > .4) {
        _trail.add(cur);
        if (_trail.length > 90) _trail.removeAt(0);
      }
    }
    if (_toastT > 0) _toastT -= dt;
    // tek başına komut almış İHA'lar
    for (int i = 0; i < 3; i++) {
      final u = _u[i];
      if (!u.solo) continue;
      switch (u.ph) {
        case _UPh.kalkis:
          u.alt = math.min(u.tz, u.alt + 4.2 * dt);
          if (u.alt >= u.tz) {
            u.ph = _UPh.ucus;
            _log(i, _TK.ok, 'Reached target altitude');
          }
          break;
        case _UPh.rtl:
          u.t += dt;
          if (u.t > 5) {
            u.ph = _UPh.inis;
            u.mode = 'LAND';
            _log(i, _TK.warn, 'Home üzerinde · iniş başlıyor');
          }
          break;
        case _UPh.inis:
          u.alt = math.max(0, u.alt - 3.6 * dt);
          if (u.alt <= 0) {
            u.ph = _UPh.yerde;
            u.arm = false;
            u.mode = 'STABILIZE';
            _log(i, _TK.ok, 'Landed · DISARMED');
          }
          break;
        default:
          break;
      }
    }
  }

  List<_G> _geo() {
    const rad = math.pi / 180;
    final ps = math.sin(_psi * rad), pc = math.cos(_psi * rad);
    final th = _th * rad, ph = _ph * rad;
    return [
      for (final s in _sl)
        () {
          final r0 = s[0], f0 = s[1];
          final f1 = f0 * math.cos(th), z1 = f0 * math.sin(th); // pitch: yatay eksen etrafında eğim
          final r2 = r0 * math.cos(ph), z2 = z1 - r0 * math.sin(ph); // roll: ileri ekseni etrafında yatış
          final dx = r2 * pc + f1 * ps, dy = -r2 * ps + f1 * pc; // yaw: sürü yönüne göre dünya eksenleri
          return _G(r0, f0, r2, f1, z2, dx, dy);
        }(),
    ];
  }

  // ───────────── İHA durumu (kart) ─────────────

  _UPh _phOf(int i) {
    final u = _u[i];
    if (u.solo) return u.ph;
    switch (_phase) {
      case _Phase.kalkis:
        return _UPh.kalkis;
      case _Phase.inis:
        return _UPh.inis;
      case _Phase.yerde:
        return u.arm ? _UPh.arm : _UPh.yerde;
      case _Phase.havada:
        return _rtl ? _UPh.rtl : _UPh.ucus;
    }
  }

  bool _air(int i) {
    final p = _phOf(i);
    return p == _UPh.kalkis || p == _UPh.ucus || p == _UPh.rtl || p == _UPh.inis;
  }

  double _altOf(int i, List<_G> g) {
    final u = _u[i];
    if (u.solo) return u.alt;
    return _phase == _Phase.yerde ? 0.0 : _z + g[i].dz;
  }

  void _soloize(int i) {
    final u = _u[i];
    if (u.solo) return;
    u.alt = _altOf(i, _geo());
    u.ph = _phOf(i);
    u.solo = true;
  }

  // ───────────── sürü komutları ─────────────

  void _swarmTakeoff(double h) {
    for (final u in _u) {
      u.solo = false;
      u.arm = true;
      u.mode = 'GUIDED';
    }
    _rtl = false;
    if (_phase == _Phase.yerde || _phase == _Phase.inis) {
      _zTarget = h;
      _phase = _Phase.kalkis;
      _note('Sürü kalkışa geçti');
    } else {
      _note('Sürü zaten havada');
    }
  }

  void _swarmLand() {
    for (final u in _u) {
      u.solo = false;
      u.mode = 'LAND';
    }
    _rtl = false;
    if (_phase == _Phase.havada || _phase == _Phase.kalkis) {
      _phase = _Phase.inis;
      _note('Sürü iniş yapıyor');
    } else if (_phase == _Phase.yerde) {
      _note('Sürü zaten yerde');
    }
  }

  void _swarmRtl() {
    for (final u in _u) {
      u.solo = false;
      u.mode = 'RTL';
    }
    if (_phase == _Phase.havada) {
      _rtl = true;
      _note('Sürü eve dönüyor');
    }
  }

  void _setMode(int m) => setState(() {
        _mode = m;
        _note(m == 0 ? 'Sürü Hareket Modu' : 'Manevra Modu · merkez sabit');
      });

  void _pickForm(int k) => setState(() {
        if (_phase != _Phase.havada) {
          _note('Formasyon değişimi için önce kalkış');
        } else if (_form != k) {
          _form = k;
          _note('Kumandadan formasyon: ${_fn[k]}');
        }
      });

  // ───────────── terminal komutları ─────────────

  List<int> _targets() => _tgt < 0 ? const [0, 1, 2] : [_tgt];

  void _run(List<int> ts, String raw) {
    final w = raw.trim().split(RegExp(r'\s+'));
    if (w.isEmpty || w.first.isEmpty) return;
    final c = w.first.toLowerCase();
    final a = w.sublist(1);
    final all = ts.length == 3;
    switch (c) {
      case 'help':
        _log(-1, _TK.sys, 'arm throttle · disarm · mode <GUIDED|LOITER|BRAKE|AUTO|RTL|LAND|STABILIZE>');
        _log(-1, _TK.sys, 'takeoff <m> · rtl · land · brake · resume · clear');
        _log(-1, _TK.sys, 'hedef: uav1 … uav3 öneki ya da all (örn. "uav2 takeoff 20")');
        return;
      case 'clear':
        _lines.clear();
        return;
      case 'arm':
        for (final i in ts) {
          if (_air(i)) {
            _log(i, _TK.warn, 'Havada ARM komutu gereksiz');
          } else if (_u[i].arm) {
            _log(i, _TK.warn, 'Zaten ARM');
          } else {
            _u[i].arm = true;
            _log(i, _TK.ok, 'ARMED');
          }
        }
        return;
      case 'disarm':
        for (final i in ts) {
          if (_air(i)) {
            _log(i, _TK.err, 'DISARM reddedildi: araç havada');
          } else {
            _u[i].arm = false;
            _log(i, _TK.ok, 'DISARMED');
          }
        }
        return;
      case 'mode':
        final m = a.isEmpty ? '' : a[0].toUpperCase();
        if (!_modes.contains(m)) {
          _log(-1, _TK.err, 'Bilinmeyen mod: ${a.isEmpty ? '' : a[0]}');
          return;
        }
        if (m == 'RTL') return _run(ts, 'rtl');
        if (m == 'LAND') return _run(ts, 'land');
        if (m == 'BRAKE') return _run(ts, 'brake');
        for (final i in ts) {
          _u[i].mode = m;
          _log(i, m == 'LOITER' ? _TK.warn : _TK.ok, 'Mode $m');
        }
        return;
      case 'takeoff':
        final h = a.isEmpty ? null : double.tryParse(a[0]);
        if (h == null || h <= 0) {
          _log(-1, _TK.err, 'Kullanım: takeoff <irtifa_m>');
          return;
        }
        final okList = <int>[];
        for (final i in ts) {
          if (_air(i)) {
            _log(i, _TK.err, 'takeoff reddedildi: araç zaten havada');
          } else if (!_u[i].arm) {
            _log(i, _TK.err, 'takeoff reddedildi: önce "arm throttle"');
          } else {
            okList.add(i);
          }
        }
        if (okList.isEmpty) return;
        if (all && okList.length == 3) {
          _swarmTakeoff(h);
        } else {
          for (final i in okList) {
            final u = _u[i];
            u.solo = true;
            u.mode = 'GUIDED';
            u.ph = _UPh.kalkis;
            u.tz = h;
            u.alt = 0;
          }
        }
        for (final i in okList) {
          _log(i, _TK.ok, 'Takeoff to ${h.toStringAsFixed(1)} m');
        }
        return;
      case 'rtl':
        final inAir = <int>[];
        for (final i in ts) {
          if (_air(i)) {
            inAir.add(i);
          } else {
            _log(i, _TK.err, 'rtl reddedildi: araç yerde');
          }
        }
        if (inAir.isEmpty) return;
        if (all && inAir.length == 3) {
          _swarmRtl();
        } else {
          for (final i in inAir) {
            _soloize(i);
            _u[i].ph = _UPh.rtl;
            _u[i].mode = 'RTL';
            _u[i].t = 0;
          }
        }
        for (final i in inAir) {
          _log(i, _TK.warn, 'Mode RTL · eve dönüş');
        }
        return;
      case 'land':
        final inAir2 = <int>[];
        for (final i in ts) {
          if (_air(i)) {
            inAir2.add(i);
          } else {
            _log(i, _TK.err, 'land reddedildi: araç yerde');
          }
        }
        if (inAir2.isEmpty) return;
        if (all && inAir2.length == 3) {
          _swarmLand();
        } else {
          for (final i in inAir2) {
            _soloize(i);
            _u[i].ph = _UPh.inis;
            _u[i].mode = 'LAND';
          }
        }
        for (final i in inAir2) {
          _log(i, _TK.warn, 'Mode LAND · iniş');
        }
        return;
      case 'brake':
      case 'stop':
      case 'loiter':
        for (final i in ts) {
          if (!_air(i)) {
            _log(i, _TK.err, '$c reddedildi: araç yerde');
            continue;
          }
          _u[i].mode = c == 'loiter' ? 'LOITER' : 'BRAKE';
          if (_u[i].solo && _u[i].ph == _UPh.rtl) _u[i].ph = _UPh.ucus;
          _log(i, _TK.warn, 'Mode ${_u[i].mode} · araç durduruldu, konum tutuluyor');
        }
        if (all) _rtl = false;
        return;
      case 'resume':
      case 'continue':
        for (final i in ts) {
          if (!_air(i)) {
            _log(i, _TK.err, '$c reddedildi: araç yerde');
            continue;
          }
          _u[i].mode = 'GUIDED';
          _log(i, _TK.ok, 'Mode GUIDED · devam');
        }
        return;
      default:
        _log(-1, _TK.err, 'Bilinmeyen komut: $c · yardım için "help"');
    }
  }

  void _submit(String text) {
    var line = text.trim();
    _ctl.clear();
    _focus.requestFocus();
    if (line.isEmpty) return;
    var ts = _targets();
    final m = RegExp(r'^(uav([1-3])|all)\s+(.*)$', caseSensitive: false).firstMatch(line);
    if (m != null) {
      ts = m.group(2) == null ? const [0, 1, 2] : [int.parse(m.group(2)!) - 1];
      line = m.group(3)!;
    }
    setState(() {
      _lines.add(_TL(_clock(), ts.length == 3 ? -1 : ts.first, _TK.cmd, line));
      _run(ts, line);
    });
  }

  /// Kart düğmesi: yalnızca o İHA'ya uygulanır.
  void _cardCmd(int i, String cmd) {
    setState(() {
      _lines.add(_TL(_clock(), i, _TK.cmd, cmd));
      _run([i], cmd);
    });
  }

  void _cardTakeoff(int i) {
    setState(() {
      if (!_u[i].arm && !_air(i)) {
        _lines.add(_TL(_clock(), i, _TK.cmd, 'arm throttle'));
        _run([i], 'arm throttle');
      }
      _lines.add(_TL(_clock(), i, _TK.cmd, 'takeoff 20'));
      _run([i], 'takeoff 20');
    });
  }

  // ───────────── küçük bileşenler ─────────────

  Widget _chipBox(Widget c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xE00C171A),
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: const Color(0xFF3B5258)),
        ),
        child: c,
      );

  Widget _viewBox(Widget child) => Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0A1417),
          border: Border.all(color: const Color(0xFF1E3237)),
          borderRadius: BorderRadius.circular(3),
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(2), child: child),
      );

  Widget _vtag(String t) => Positioned(left: 10, top: 8, child: Text(t, style: ts(9.5, color: D.label, ls: 1.4)));

  Widget _kv(String k, String v) => Text.rich(TextSpan(children: [
        TextSpan(text: '$k ', style: ts(10, color: D.mut, ls: 1)),
        TextSpan(text: v, style: ts(11.5, color: D.text, w: FontWeight.w700)),
      ]));

  Widget _zoomBtn(String t, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xD90A1417),
            border: Border.all(color: const Color(0xFF3B5258)),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Text(t, style: ts(18, color: D.text)),
        ),
      );

  Widget _miniTag(String t, Color fg, Color bg, Color bd) => Container(
        height: 20,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 7),
        decoration: BoxDecoration(color: bg, border: Border.all(color: bd), borderRadius: BorderRadius.circular(2)),
        child: Text(t, maxLines: 1, style: ts(9.5, color: fg, ls: .6)),
      );

  // ───────────── sol panel: İHA komutları ─────────────

  Widget _tab(int k) {
    final on = _tgt == k;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(left: k < 0 ? 0 : 5),
        child: GestureDetector(
          onTap: () => setState(() => _tgt = k),
          child: Container(
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: on ? lc(0xFF14302A) : lc(0xFF16282D),
              border: Border.all(color: on ? lc(0xFF2E9060) : lc(0xFF2A4046)),
            ),
            child: Text(k < 0 ? 'SÜRÜ' : 'İHA-${k + 1}', style: ts(11, color: on ? lc(0xFF5BE0A0) : C.mut2, w: on ? FontWeight.w600 : FontWeight.w400, ls: .5)),
          ),
        ),
      ),
    );
  }

  static String _phName(_UPh p) {
    switch (p) {
      case _UPh.yerde:
        return 'YERDE';
      case _UPh.arm:
        return 'ARM';
      case _UPh.kalkis:
        return 'KALKIŞ';
      case _UPh.ucus:
        return 'UÇUŞ';
      case _UPh.rtl:
        return 'EVE DÖN';
      case _UPh.inis:
        return 'İNİŞ';
    }
  }

  Widget _card(int i, List<_G> g) {
    final u = _u[i];
    final ph = _phOf(i);
    final on = _tgt == i;
    final air = _air(i);
    // aşama etiketi renkleri
    Color pf = C.mut, pb = lc(0xFF101C1F), pd = lc(0xFF27393F);
    if (ph == _UPh.ucus) {
      pf = lc(0xFF5BE0A0);
      pb = lc(0xFF14302A);
      pd = C.green;
    } else if (ph == _UPh.arm || ph == _UPh.kalkis) {
      pf = C.amber;
      pb = lc(0xFF33270C);
      pd = lc(0xFF9A7220);
    } else if (ph == _UPh.rtl || ph == _UPh.inis) {
      pf = lc(0xFFFF8480);
      pb = lc(0xFF33161A);
      pd = lc(0xFF8A3438);
    }
    // mod etiketi renkleri
    Color mf = lc(0xFF7CC4F2), mb = lc(0xFF0F2A38), md = lc(0xFF2F6D8F);
    if (u.mode == 'LOITER' || u.mode == 'BRAKE') {
      mf = C.amber;
      mb = lc(0xFF33270C);
      md = lc(0xFF9A7220);
    } else if (u.mode == 'RTL' || u.mode == 'LAND') {
      mf = lc(0xFFFF8480);
      mb = lc(0xFF33161A);
      md = lc(0xFF8A3438);
    }
    final speed = u.solo ? ((ph == _UPh.ucus || ph == _UPh.rtl) ? 8.0 : 0.0) : _spd;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        color: lc(0xFF1B2E33),
        border: Border.all(color: on ? lc(0xFF2E9060) : lc(0xFF2F474D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: () => setState(() => _tgt = i),
            child: Row(children: [
              Text('İHA-${i + 1}', style: ts(15, w: FontWeight.w600, ls: .4)),
              gap(8),
              u.arm
                  ? _miniTag('ARMED', lc(0xFF5BE0A0), lc(0xFF14302A), lc(0xFF2E9060))
                  : _miniTag('DISARMED', C.mut2, lc(0xFF1E3237), lc(0xFF3A4F55)),
              gap(5),
              _miniTag(u.mode, mf, mb, md),
              const Spacer(),
              _miniTag(_phName(ph), pf, pb, pd),
            ]),
          ),
          gap(6),
          Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _tgt = i),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: Stack(fit: StackFit.expand, children: [
                  KeepDark(child: CustomPaint(painter: _CardScenePainter(alt: _altOf(i, g), speed: speed, ph: ph, armed: u.arm, air: air, t: _el, id: i))),
                  Positioned(
                    left: 8,
                    right: 8,
                    top: 6,
                    child: Text('${_slotNames[_form][i]} · ${u.solo ? 'tek başına' : 'sürüde'}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(9.5, color: const Color(0xFFB4C6CA), mono: true)),
                  ),
                ]),
              ),
            ),
          ),
          gap(6),
          SizedBox(
            height: 30,
            child: Row(children: [
              Expanded(child: MetalButton('ARM', kind: BtnKind.green, height: 30, fontSize: 10.5, ls: .6, hPad: 2, onTap: () => _cardCmd(i, 'arm throttle'))),
              gap(5),
              Expanded(child: MetalButton('KALKIŞ', kind: BtnKind.green, height: 30, fontSize: 10.5, ls: .6, hPad: 2, onTap: () => _cardTakeoff(i))),
              gap(5),
              Expanded(child: MetalButton('EVE DÖN', kind: BtnKind.redTint, height: 30, fontSize: 10.5, ls: .6, hPad: 2, onTap: () => _cardCmd(i, 'rtl'))),
              gap(5),
              Expanded(child: MetalButton('İNİŞ', kind: BtnKind.redTint, height: 30, fontSize: 10.5, ls: .6, hPad: 2, onTap: () => _cardCmd(i, 'land'))),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _left(List<_G> g) => Panel(
        title: 'İHA KOMUTLARI',
        trailing: Tag('HEDEF · ${_tgt < 0 ? 'SÜRÜ' : 'İHA-${_tgt + 1}'}', fontSize: 11, height: 22),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [_tab(-1), _tab(0), _tab(1), _tab(2)]),
            gap(8),
            for (int i = 0; i < 3; i++) ...[
              if (i > 0) gap(8),
              Expanded(child: _card(i, g)),
            ],
          ],
        ),
      );

  // ───────────── orta panel: sürü haritası ─────────────

  Widget _map(List<_G> g) {
    final hdg = (_psi.round() % 360).toString().padLeft(3, '0');
    final homeD = math.sqrt(_cx * _cx + _cy * _cy).round();
    final air = [for (int i = 0; i < 3; i++) _air(i)];
    final alts = [for (int i = 0; i < 3; i++) _altOf(i, g)];
    return _viewBox(Stack(fit: StackFit.expand, children: [
      KeepDark(
        child: CustomPaint(
          painter: _TopPainter(
            g: g,
            cx: _cx,
            cy: _cy,
            psi: _psi,
            w: _w,
            trail: List.of(_trail),
            ks: _ks[_ki],
            photo: _photo,
            t: _el,
            sel: _tgt,
            air: air,
            alts: alts,
          ),
        ),
      ),
      Positioned(
        left: 10,
        top: 10,
        child: _chipBox(Row(mainAxisSize: MainAxisSize.min, children: [
          _kv('YÖN', '$hdg°'),
          gap(14),
          _kv('HIZ', '${_spd.toStringAsFixed(1)} m/s'),
          gap(14),
          _kv('HOME', '$homeD m'),
          gap(14),
          _kv('HEDEF', '—'),
        ])),
      ),
      Positioned(
        left: 10,
        top: 50,
        child: Column(children: [
          _zoomBtn('+', () => setState(() => _ki = math.min(_ks.length - 1, _ki + 1))),
          gap(6),
          _zoomBtn('−', () => setState(() => _ki = math.max(0, _ki - 1))),
        ]),
      ),
      if (_phase == _Phase.yerde)
        Positioned.fill(
          child: Align(
            alignment: const Alignment(0, -.45),
            child: _chipBox(Text('SÜRÜ YERDE · KALKIŞ komutu bekleniyor', style: ts(13, color: D.amber, w: FontWeight.w700))),
          ),
        ),
      if (_toastT > 0) Positioned(left: 10, bottom: 10, child: _chipBox(Text(_toast, style: ts(12, color: D.green, w: FontWeight.w600)))),
    ]));
  }

  Widget _sideViews(List<_G> g) {
    final pitchTxt = 'PITCH ${_th >= 0 ? '+' : '−'}${_th.abs().toStringAsFixed(1)}°';
    final rollTxt = 'ROLL ${_ph >= 0 ? '+' : '−'}${_ph.abs().toStringAsFixed(1)}°';
    return Row(children: [
      Expanded(
        child: _viewBox(Stack(fit: StackFit.expand, children: [
          KeepDark(child: CustomPaint(painter: _SidePainter(g: g, z: _z, rot: -_th, rear: false))),
          _vtag('YANDAN · PITCH'),
          Positioned(right: 10, top: 7, child: Text(pitchTxt, style: ts(11.5, color: D.amber, w: FontWeight.w700, ls: .4))),
        ])),
      ),
      gap(8),
      Expanded(
        child: _viewBox(Stack(fit: StackFit.expand, children: [
          KeepDark(child: CustomPaint(painter: _SidePainter(g: g, z: _z, rot: _ph, rear: true))),
          _vtag('ARKADAN · ROLL'),
          Positioned(right: 10, top: 7, child: Text(rollTxt, style: ts(11.5, color: D.amber, w: FontWeight.w700, ls: .4))),
        ])),
      ),
    ]);
  }

  Widget _center(List<_G> g) => Panel(
        title: 'SÜRÜ HARİTASI',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 325, child: _map(g)),
            gap(8),
            Expanded(flex: 100, child: _sideViews(g)),
          ],
        ),
      );

  // ───────────── sağ panel: terminal / joystick ─────────────

  Widget _rtabBtn(int k, String t) {
    final on = _rtab == k;
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(left: k == 0 ? 0 : 5),
        child: GestureDetector(
          onTap: () => setState(() => _rtab = k),
          child: Container(
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: on ? lc(0xFF14302A) : lc(0xFF16282D),
              border: Border.all(color: on ? lc(0xFF2E9060) : lc(0xFF2A4046)),
            ),
            child: Text(t, style: ts(11, color: on ? lc(0xFF5BE0A0) : C.mut2, w: on ? FontWeight.w600 : FontWeight.w400, ls: .6)),
          ),
        ),
      ),
    );
  }

  Widget _lineW(_TL l) {
    final tm = ts(12.5, color: D.mut, mono: true);
    final who = l.who < 0 ? 'swarm' : 'uav${l.who + 1}';
    switch (l.k) {
      case _TK.sys:
        return Text('${l.time}  ${l.text}', style: tm);
      case _TK.cmd:
        return Text.rich(TextSpan(children: [
          TextSpan(text: '${l.time}  ', style: tm),
          TextSpan(text: '$who> ', style: ts(12.5, color: D.green, mono: true)),
          TextSpan(text: l.text, style: ts(12.5, color: D.text, mono: true)),
        ]));
      default:
        final col = l.k == _TK.ok ? D.green : (l.k == _TK.warn ? D.amber : D.red);
        return Text.rich(TextSpan(children: [
          TextSpan(text: '${l.time}  ', style: tm),
          TextSpan(text: '$who  ', style: ts(12.5, color: D.mut2, mono: true)),
          TextSpan(text: l.text, style: ts(12.5, color: col, mono: true)),
        ]));
    }
  }

  Widget _terminal() {
    final prompt = _tgt < 0 ? 'swarm>' : 'uav${_tgt + 1}>';
    return Container(
      decoration: BoxDecoration(
        color: D.term,
        border: Border.all(color: D.termLine),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final l in _lines) Padding(padding: const EdgeInsets.only(bottom: 2), child: _lineW(l)),
                ],
              ),
            ),
          ),
          Container(
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: D.termLine))),
            child: Row(children: [
              Text(prompt, style: ts(13, color: D.green, w: FontWeight.w700, mono: true)),
              gap(8),
              Expanded(
                child: TextField(
                  controller: _ctl,
                  focusNode: _focus,
                  onSubmitted: _submit,
                  cursorColor: D.green,
                  style: ts(13, color: D.text, mono: true),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: 'komut yazın…  ör. takeoff 20',
                    hintStyle: ts(13, color: D.mut, mono: true),
                  ),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _modeBtn(int m, String t) {
    final on = _mode == m;
    return Expanded(
      child: GestureDetector(
        onTap: () => _setMode(m),
        child: Container(
          height: 44,
          margin: EdgeInsets.only(left: m == 0 ? 0 : 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            color: on ? lc(0xFF17402F) : lc(0xFF18292E),
            border: Border.all(color: on ? C.green : lc(0xFF33505A)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(t, style: ts(11.5, color: on ? C.green : C.text, w: FontWeight.w700, ls: .8)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cmdBtn(String label, bool green, bool active, VoidCallback onTap) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            height: 38,
            margin: EdgeInsets.only(left: green ? 0 : 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              color: green ? lc(0xFF17402F) : lc(0xFF18292E),
              border: Border.all(color: active ? C.amber : (green ? C.green : lc(0xFF33505A)), width: active ? 2 : 1),
            ),
            child: Text(label, style: ts(12, color: green ? C.green : C.text, w: FontWeight.w700, ls: 1.2)),
          ),
        ),
      );

  Widget _formTile(int i) {
    final on = _form == i;
    return Expanded(
      child: GestureDetector(
        onTap: () => _pickForm(i),
        child: Container(
          height: 62,
          margin: EdgeInsets.only(left: i == 0 ? 0 : 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            color: on ? lc(0xFF17402F) : lc(0xFF18292E),
            border: Border.all(color: on ? C.green : lc(0xFF33505A), width: on ? 1.5 : 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(width: 90, height: 36, child: CustomPaint(painter: FormationIconPainter(i, color: on ? C.green : C.text))),
              gap(2),
              Text(_fn[i], style: ts(11.5, color: on ? C.green : C.text)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chan(String name, double v) {
    final pct = '${v >= 0 ? '+' : '−'}${(v.abs() * 100).round()} %';
    return SizedBox(
      height: 15,
      child: Row(children: [
        SizedBox(width: 62, child: Text(name, style: ts(10.5, color: C.label, w: FontWeight.w600, ls: .6))),
        Expanded(
          child: LayoutBuilder(builder: (context, b) {
            final mid = b.maxWidth / 2;
            final x = mid + v * mid;
            return SizedBox(
              height: 15,
              child: Stack(children: [
                Positioned(left: 0, right: 0, top: 4, height: 7, child: DecoratedBox(decoration: BoxDecoration(color: lc(0xFF0A1417), borderRadius: BorderRadius.circular(3)))),
                Positioned(left: math.min(mid, x), top: 4, width: (x - mid).abs(), height: 7, child: DecoratedBox(decoration: BoxDecoration(color: C.green, borderRadius: BorderRadius.circular(3)))),
                Positioned(left: mid - 1, top: 1, width: 2, height: 13, child: ColoredBox(color: C.mut)),
              ]),
            );
          }),
        ),
        gap(8),
        SizedBox(width: 44, child: Text(pct, textAlign: TextAlign.right, style: ts(11, w: FontWeight.w700))),
      ]),
    );
  }

  Tag _stateTag() {
    switch (_phase) {
      case _Phase.havada:
        return Tag(_rtl ? '↩ EVE DÖNÜŞ' : '● KUMANDA AKTİF · 3 İHA', kind: _rtl ? TagKind.amber : TagKind.normal, fontSize: 10, height: 22);
      case _Phase.kalkis:
        return const Tag('▲ KALKIŞ', kind: TagKind.amber, fontSize: 10, height: 22);
      case _Phase.inis:
        return const Tag('▼ İNİŞ', kind: TagKind.amber, fontSize: 10, height: 22);
      case _Phase.yerde:
        return const Tag('■ YERDE', kind: TagKind.amber, fontSize: 10, height: 22);
    }
  }

  Widget _joystick() {
    final m0 = _mode == 0;
    return Panel(
      title: 'KUMANDA · RC',
      trailing: _stateTag(),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              _modeBtn(0, 'SÜRÜ HAREKET MODU'),
              _modeBtn(1, 'MANEVRA MODU'),
            ]),
            gap(12),
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              Column(children: [
                _RcPad(
                  x: _w,
                  y: _t,
                  top: '▲ Yukarı',
                  bottom: '▼ Aşağı',
                  left: '↺ Sol',
                  right: 'Sağ ↻',
                  onMove: (x, y) {
                    _dragL = true;
                    _w = x;
                    _t = y;
                  },
                  onEnd: () => _dragL = false,
                ),
                gap(5),
                Text('THROTTLE · YAW', style: ts(10, color: C.label, ls: 1)),
              ]),
              Column(children: [
                _RcPad(
                  x: _r,
                  y: _p,
                  top: m0 ? '▲ İleri' : '▼ Aşağı eğ',
                  bottom: m0 ? '▼ Geri' : '▲ Yukarı eğ',
                  left: m0 ? '◀ Sol' : '◀ Yat',
                  right: m0 ? 'Sağ ▶' : 'Yat ▶',
                  onMove: (x, y) {
                    _dragR = true;
                    _r = x;
                    _p = y;
                  },
                  onEnd: () => _dragR = false,
                ),
                gap(5),
                Text('PITCH · ROLL', style: ts(10, color: C.label, ls: 1)),
              ]),
            ]),
            gap(10),
            _chan('PITCH', _p),
            gap(4),
            _chan('ROLL', _r),
            gap(4),
            _chan('THROTTLE', _t),
            gap(4),
            _chan('YAW', _w),
            gap(10),
            Row(children: [
              _cmdBtn('▲ KALKIŞ · sürü', true, _phase == _Phase.kalkis, () => setState(() => _swarmTakeoff(20))),
              _cmdBtn('▼ İNİŞ · sürü', false, _phase == _Phase.inis, () => setState(_swarmLand)),
            ]),
            gap(8),
            Text('FORMASYON · KUMANDADAN', style: ts(10, color: C.label, ls: 1.2)),
            gap(5),
            Row(children: [_formTile(0), _formTile(1), _formTile(2)]),
          ],
        ),
      ),
    );
  }

  Widget _right() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [_rtabBtn(0, 'KOMUT TERMİNALİ'), _rtabBtn(1, 'JOYSTICK / MANUEL')]),
          gap(8),
          Expanded(child: _rtab == 0 ? _terminal() : _joystick()),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final g = _geo();
    return PageFrame(
      title: 'SÜRÜ İHA // OTONOM KONTROL',
      statusRow: true,
      body: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 316, child: _left(g)),
            gap(8),
            Expanded(child: _center(g)),
            gap(8),
            SizedBox(width: 392, child: _right()),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── kumanda çubuğu ─────────────────────────

class _RcPad extends StatelessWidget {
  const _RcPad({
    required this.x,
    required this.y,
    required this.top,
    required this.bottom,
    required this.left,
    required this.right,
    required this.onMove,
    required this.onEnd,
  });
  final double x, y;
  final String top, bottom, left, right;
  final void Function(double x, double y) onMove;
  final VoidCallback onEnd;
  static const double size = 140;

  void _upd(Offset p) {
    var nx = ((p.dx / size) - .5) / .38;
    var ny = -((p.dy / size) - .5) / .38;
    final q = math.sqrt(nx * nx + ny * ny);
    if (q > 1) {
      nx /= q;
      ny /= q;
    }
    onMove(nx.clamp(-1.0, 1.0).toDouble(), ny.clamp(-1.0, 1.0).toDouble());
  }

  @override
  Widget build(BuildContext context) {
    Widget lb(String t) => Text(t, style: ts(8.5, color: C.label, ls: .5));
    return Listener(
      onPointerDown: (e) => _upd(e.localPosition),
      onPointerMove: (e) => _upd(e.localPosition),
      onPointerUp: (_) => onEnd(),
      onPointerCancel: (_) => onEnd(),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: lc(0xFF0C171A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: lc(0xFF2A4046)),
        ),
        child: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: _RcPadPainter(x, y))),
          Positioned(top: 3, left: 0, right: 0, child: Center(child: lb(top))),
          Positioned(bottom: 3, left: 0, right: 0, child: Center(child: lb(bottom))),
          Positioned(left: 5, top: size / 2 - 17, child: lb(left)),
          Positioned(right: 5, top: size / 2 - 17, child: lb(right)),
        ]),
      ),
    );
  }
}

class _RcPadPainter extends CustomPainter {
  _RcPadPainter(this.x, this.y);
  final double x, y;

  @override
  void paint(Canvas c, Size s) {
    final mid = Offset(s.width / 2, s.height / 2);
    final line = _sp(lc(0xFF2A4046), 1);
    c.drawLine(Offset(mid.dx, 14), Offset(mid.dx, s.height - 14), line);
    c.drawLine(Offset(14, mid.dy), Offset(s.width - 14, mid.dy), line);
    _dashCircle(c, mid, 44, _sp(lc(0xFF33505A), 1));
    final k = Offset(mid.dx + x * s.width * .38, mid.dy - y * s.height * .38);
    c.drawCircle(
      k,
      21,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-.3, -.4),
          colors: [lc(0xFF5BE0A0), lc(0xFF1F7A52)],
        ).createShader(Rect.fromCircle(center: k, radius: 21)),
    );
    c.drawCircle(k, 21, _sp(C.green, 2));
  }

  @override
  bool shouldRepaint(covariant _RcPadPainter o) => true;
}

// ───────────────────────── kart sahnesi (yandan görünüm) ─────────────────────────

class _CardScenePainter extends CustomPainter {
  _CardScenePainter({required this.alt, required this.speed, required this.ph, required this.armed, required this.air, required this.t, required this.id});
  final double alt, speed, t;
  final _UPh ph;
  final bool armed, air;
  final int id;

  @override
  void paint(Canvas c, Size z) {
    final w = z.width, h = z.height;
    final gy = h * .726; // zemin çizgisi (canvas ile aynı oran)
    c.drawRect(
      Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF16323F), Color(0xFF2B5560), Color(0xFF5E8A8C)],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );
    // bulutlar
    final cl = Paint()..color = const Color(0x12FFFFFF);
    for (int i = 0; i < 3; i++) {
      final x = ((i * w * .45 - t * 6) % (w + 120)) - 60;
      c.drawOval(Rect.fromCenter(center: Offset(x, h * (.25 + i * .08)), width: 90, height: 14), cl);
    }
    final moving = air && speed > .5;
    final sp = moving ? speed : 0.0;
    _mountains(c, w, gy, h * .22, t * sp * 3, const Color(0xFF28464C), 0.9);
    _mountains(c, w, gy, h * .14, t * sp * 7, const Color(0xFF1E3A3F), 1.7);
    // zemin + HOME pisti (canvas ile aynı oranlar)
    final u = h / 124;
    c.drawRect(
      Rect.fromLTWH(0, gy, w, h - gy),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1B2B2C), Color(0xFF0B1416)],
        ).createShader(Rect.fromLTWH(0, gy, w, h - gy)),
    );
    c.drawRect(Rect.fromLTWH(0, gy, w, 1), Paint()..color = const Color(0xFF3A5258));
    final fl = air ? (moving ? sp * 3 : 1.2) : 0.0;
    _gl(c, w, h * .847, 1.0, 26 * u, 40 * u, t * fl * 22 * u, const Color(0xFF2C4247));
    _gl(c, w, h * .903, 1.4, 14 * u, 30 * u, t * fl * 40 * u, const Color(0xFF2C4247));
    _gl(c, w, h * .960, 1.9, 8 * u, 22 * u, t * fl * 70 * u, const Color(0xFF2C4247));
    final padL = w * .06, padR = w * .54;
    final padT = gy + .8 * u, padH = 9 * u;
    c.drawRect(Rect.fromLTRB(padL, padT, padR, padT + padH), Paint()..color = const Color(0xFF242F32));
    c.drawRect(Rect.fromLTWH(padL, padT, padR - padL, math.max(1.0, .8 * u)), Paint()..color = const Color(0xFF4B6066));
    final dash = Paint()..color = const Color(0xB3D5DEE0);
    for (double x = padL + 6 * u; x < padR - 6 * u; x += 13 * u) {
      c.drawRect(Rect.fromLTRB(x, padT + 4.7 * u, math.min(x + 7 * u, padR - 6 * u), padT + 4.7 * u + math.max(1.0, u)), dash);
    }
    final mark = Paint()..color = const Color(0xCCD5DEE0);
    for (int i = 0; i < 4; i++) {
      c.drawRect(Rect.fromLTWH(padL + 3 * u, padT + (1.2 + i * 2) * u, 1.6 * u, 1.2 * u), mark);
    }
    final hp = TextPainter(
      text: const TextSpan(text: 'HOME', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFFA9BBC0), letterSpacing: 1.4)),
      textDirection: TextDirection.ltr,
    )..layout();
    hp.paint(c, Offset((padL + padR) / 2 - hp.width / 2, math.min(padT + padH + 2, h - hp.height - 2)));
    // çok rotorlu İHA
    final s0 = math.min(h * .32, 120) / 100;
    final yPlane = padT + .7 * u - 20 * s0 - (alt / 60).clamp(0.0, 1.0) * (gy - h * .28);
    final xPlane = w * (air ? .5 : .3);
    final shW = 52 * (1 - (alt / 120).clamp(0.0, .6));
    c.drawOval(Rect.fromCenter(center: Offset(xPlane, padT + padH * .45), width: shW, height: 6), Paint()..color = const Color(0x59000000));
    if (alt > 2) {
      c.drawLine(Offset(xPlane, yPlane + 10), Offset(xPlane, gy), Paint()..color = const Color(0x14FFFFFF));
    }
    double tilt = 0;
    if (ph == _UPh.kalkis) tilt = -12;
    if (ph == _UPh.inis) tilt = 7;
    if (ph == _UPh.rtl) tilt = -3;
    final bob = moving ? math.sin(t * 3 + id) * 1.5 : 0.0;
    c.save();
    c.translate(xPlane, yPlane + bob);
    c.rotate(tilt * math.pi / 180);
    if (moving) {
      final wl = Paint()
        ..color = const Color(0x2EFFFFFF)
        ..strokeWidth = 1;
      for (int i = 0; i < 3; i++) {
        final xx = -50 - ((t * 120 + i * 40) % 80);
        c.drawLine(Offset(xx, -6 + i * 6), Offset(xx - 24, -6 + i * 6), wl);
      }
    }
    _plane(c, math.min(h * .32, 120), armed && air);
    c.restore();
  }

  /// Yer çizgisi: kayan kesikli perspektif çizgisi.
  void _gl(Canvas c, double w, double y, double sw, double on, double gap, double off, Color col) {
    final p = Paint()
      ..color = col
      ..strokeWidth = sw;
    final per = on + gap;
    for (double x = -(off % per); x < w; x += per) {
      c.drawLine(Offset(x, y), Offset(math.min(x + on, w), y), p);
    }
  }

  void _mountains(Canvas c, double w, double gy, double mh, double scroll, Color col, double freq) {
    final p = Path()..moveTo(0, gy);
    for (double x = 0; x <= w + 8; x += 8) {
      final u = (x + scroll) * .012 * freq;
      p.lineTo(x, gy - mh * (.55 + .3 * math.sin(u) + .15 * math.sin(u * 2.3 + 1)));
    }
    p.lineTo(w, gy);
    p.close();
    c.drawPath(p, Paint()..color = col);
  }

  /// Çok rotorlu (quadcopter) İHA – yandan görünüm, genişlik ≈ len.
  void _plane(Canvas c, double len, bool spinning) {
    c.scale(len / 100);
    final body = Paint()..color = const Color(0xFFDCE4E6);
    final dark = Paint()..color = const Color(0xFF8CA0A5);
    final arm = Paint()
      ..color = const Color(0xFF6F8388)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    final leg = Paint()
      ..color = const Color(0xFF8CA0A5)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    c.drawLine(const Offset(-14, 8), const Offset(-20, 20), leg);
    c.drawLine(const Offset(14, 8), const Offset(20, 20), leg);
    c.drawLine(const Offset(-26, 20), const Offset(-14, 20), leg);
    c.drawLine(const Offset(14, 20), const Offset(26, 20), leg);
    c.drawLine(const Offset(-10, -2), const Offset(-42, -10), arm);
    c.drawLine(const Offset(10, -2), const Offset(42, -10), arm);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-16, -8, 32, 16), const Radius.circular(6)), body);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-9, 2, 18, 6), const Radius.circular(2)), dark);
    c.drawCircle(const Offset(10, -1), 3, Paint()..color = const Color(0xFF4DB2FF));
    final ang = spinning ? (DateTime.now().millisecondsSinceEpoch / 30) : 0.0;
    final pr = Paint()
      ..color = Color.fromRGBO(255, 255, 255, spinning ? .35 : .85)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    final ph2 = spinning ? 16 * math.sin(ang) : 16.0;
    for (final x in const [-42.0, 42.0]) {
      c.drawRect(Rect.fromLTWH(x - 3, -14, 6, 5), dark);
      c.drawLine(Offset(x - ph2, -16), Offset(x + ph2, -16), pr);
    }
  }

  @override
  bool shouldRepaint(covariant _CardScenePainter o) => true;
}

// ───────────────────────── görünümler ─────────────────────────

/// Üstten görünüm: kuzey yukarı, sürü merkezi ekranın ortasında (kamera sürüyü izler). Zemin: hava fotoğrafı (aynalı döşeme).
class _TopPainter extends CustomPainter {
  _TopPainter({
    required this.g,
    required this.cx,
    required this.cy,
    required this.psi,
    required this.w,
    required this.trail,
    required this.ks,
    required this.photo,
    required this.t,
    required this.sel,
    required this.air,
    required this.alts,
  });
  final List<_G> g;
  final double cx, cy, psi, w, ks, t;
  final List<Offset> trail;
  final ui.Image? photo;
  final int sel;
  final List<bool> air;
  final List<double> alts;

  static const _wps = [Offset(-20, 38), Offset(32, 54), Offset(46, 8)];
  static const _ranges = [20, 40, 80, 160, 320, 640, 1280];

  /// Zemin: kare hava fotoğrafı, merkezi HOME (0,0) olacak şekilde 682,67 m'lik döşemeler; komşu döşemeler aynalanır (canvas ile aynı).
  void _tiles(Canvas c, Size s, double k, Offset Function(double, double) sc) {
    final img = photo!;
    const tw = 682.6666; // bir döşemenin gerçek kenarı (m)
    final th = tw * img.height / img.width;
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    final minX = cx - (s.width / 2) / k, maxX = cx + (s.width / 2) / k;
    final minY = cy - (s.height / 2) / k, maxY = cy + (s.height / 2) / k;
    final i0 = ((minX + tw / 2) / tw).floor(), i1 = ((maxX + tw / 2) / tw).floor();
    final j0 = ((minY + th / 2) / th).floor(), j1 = ((maxY + th / 2) / th).floor();
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (int i = i0; i <= i1; i++) {
      for (int j = j0; j <= j1; j++) {
        final tl = sc((i - .5) * tw, (j + .5) * th);
        final r = Rect.fromLTWH(tl.dx - .5, tl.dy - .5, tw * k + 1, th * k + 1);
        c.save();
        c.translate(r.center.dx, r.center.dy);
        c.scale(i.isOdd ? -1.0 : 1.0, j.isOdd ? -1.0 : 1.0);
        c.drawImageRect(img, src, Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height), paint);
        c.restore();
      }
    }
  }

  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.clipRect(Offset.zero & s);
    final k = ks * math.min(s.width / 600, s.height / 490); // piksel / metre
    final o = Offset(s.width / 2, s.height / 2);
    Offset sc(double wx, double wy) => Offset(o.dx + (wx - cx) * k, o.dy - (wy - cy) * k);

    // zemin
    c.drawRect(Offset.zero & s, _fp(const Color(0xFF54623A)));
    if (photo != null) {
      _tiles(c, s, k, sc);
    } else {
      final grid = _sp(const Color(0x2E8BA0A5), 1);
      final step = 10 * k;
      for (double x = (o.dx - cx * k) % step; x < s.width; x += step) {
        c.drawLine(Offset(x, 0), Offset(x, s.height), grid);
      }
      for (double y = (o.dy + cy * k) % step; y < s.height; y += step) {
        c.drawLine(Offset(0, y), Offset(s.width, y), grid);
      }
    }
    c.drawRect(Offset.zero & s, _fp(const Color(0x14020A0A)));

    // mesafe halkaları
    final ring = _sp(const Color(0x80FFFFFF), 1.2);
    _dashCircle(c, o, 10 * k, ring);
    _dashCircle(c, o, 20 * k, ring);
    _halo(c, '10 m', Offset(o.dx + 4, o.dy - 10 * k - 6), size: 9.5, ls: 1, w: FontWeight.w600, left: true);
    _halo(c, '20 m', Offset(o.dx + 4, o.dy - 20 * k - 6), size: 9.5, ls: 1, w: FontWeight.w600, left: true);

    // yol noktaları
    for (int i = 0; i < _wps.length; i++) {
      final p = sc(_wps[i].dx, _wps[i].dy);
      c.drawCircle(p, 3, _fp(const Color(0xFF8BA0A5)));
      c.drawLine(p + const Offset(0, -4), p + const Offset(0, -10), _sp(const Color(0xFF3B5258), 1));
      final chip = Rect.fromCenter(center: p + const Offset(0, -19), width: 54, height: 18);
      c.drawRRect(RRect.fromRectAndRadius(chip, const Radius.circular(2)), _fp(const Color(0xFF1A2D32)));
      c.drawRRect(RRect.fromRectAndRadius(chip, const Radius.circular(2)), _sp(const Color(0xFF3B5258), 1));
      drawText(c, 'WP-0${i + 1}', chip.center, size: 10, color: const Color(0xFFC8D6D9), ls: 1);
    }

    // iz
    if (trail.length > 1) {
      final path = Path();
      for (int i = 0; i < trail.length; i++) {
        final p = sc(trail[i].dx, trail[i].dy);
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      path.lineTo(o.dx, o.dy);
      c.drawPath(path, _sp(const Color(0x66000000), 5)..strokeJoin = StrokeJoin.round);
      c.drawPath(path, _sp(const Color(0xE678CEFF), 2.2)..strokeJoin = StrokeJoin.round);
    }

    // HOME (görüş dışındaysa kenara yapışır)
    final h0 = sc(0, 0);
    final h = Offset(h0.dx.clamp(26.0, s.width - 26).toDouble(), h0.dy.clamp(26.0, s.height - 26).toDouble());
    final dm = Path()
      ..moveTo(h.dx, h.dy - 9)
      ..lineTo(h.dx + 9, h.dy)
      ..lineTo(h.dx, h.dy + 9)
      ..lineTo(h.dx - 9, h.dy)
      ..close();
    c.drawPath(dm, _fp(const Color(0x4D000000)));
    c.drawPath(dm, _sp(Colors.white, 1.8)..strokeJoin = StrokeJoin.round);
    _halo(c, 'HOME', Offset(h.dx, h.dy + 24), size: 9.5, ls: 1.2);

    // formasyon bağlantısı
    final pos = [for (final d in g) Offset(o.dx + d.dx * k, o.dy - d.dy * k)];
    final linkCase = _sp(const Color(0x59000000), 4.4);
    c.drawLine(pos[0], pos[1], linkCase);
    c.drawLine(pos[1], pos[2], linkCase);
    final link = _sp(const Color(0xF28CD6FF), 2);
    _dashLine(c, pos[0], pos[1], link, 7, 6);
    _dashLine(c, pos[1], pos[2], link, 7, 6);

    // yaw oku (merkez etrafında dönüş)
    final wa = w.abs();
    if (wa > .03) {
      final r = 12 * k;
      final al = math.min(1.0, wa * 2);
      final a = _sp(C.amber.withValues(alpha: al), 3);
      const s0 = -math.pi / 2 - 50 * math.pi / 180;
      c.drawArc(Rect.fromCircle(center: o, radius: r), s0, 100 * math.pi / 180, false, a);
      final cw = w > 0;
      final ang = cw ? s0 + 100 * math.pi / 180 : s0;
      final p = o + Offset(math.cos(ang), math.sin(ang)) * r;
      final dir = cw ? Offset(-math.sin(ang), math.cos(ang)) : Offset(math.sin(ang), -math.cos(ang));
      final rad = Offset(math.cos(ang), math.sin(ang));
      final head = Path()
        ..moveTo(p.dx + dir.dx * 9, p.dy + dir.dy * 9)
        ..lineTo(p.dx + rad.dx * 5, p.dy + rad.dy * 5)
        ..lineTo(p.dx - rad.dx * 5, p.dy - rad.dy * 5)
        ..close();
      c.drawPath(head, _fp(C.amber.withValues(alpha: al)));
    }

    // sürü yönü oku
    c.save();
    c.translate(o.dx, o.dy);
    c.rotate(psi * math.pi / 180);
    final hp = _sp(const Color(0xBFD6FFE2), 2);
    _dashLine(c, Offset(0, -13.1 * k), Offset(0, -17.4 * k), hp, 3, 4);
    c.drawLine(Offset(-6, -16.6 * k), Offset(0, -18 * k), hp);
    c.drawLine(Offset(6, -16.6 * k), Offset(0, -18 * k), hp);
    c.restore();

    // İHA'lar (koyu disk + ikon) ve etiketler
    final sz = 6.0 * k;
    final rr = sz * .62;
    for (int i = 0; i < 3; i++) {
      c.drawCircle(pos[i], rr, _fp(const Color(0x94050E0F)));
      c.drawCircle(pos[i], rr, _sp(const Color(0x99FFFFFF), 1));
      if (sel == i) _dashCircle(c, pos[i], rr + 6, _sp(const Color(0xFF4DB2FF), 2));
      drawPlane(c, pos[i], psi, sz, air[i] ? const Color(0xFF3FD97F) : const Color(0xFF8BA0A5));
    }
    for (int i = 0; i < 3; i++) {
      final lc0 = Offset(pos[i].dx, pos[i].dy - rr - 20);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: lc0, width: 56, height: 30), const Radius.circular(2)), _fp(const Color(0xE60A1A20)));
      drawText(c, 'İHA-${i + 1}', Offset(lc0.dx, lc0.dy - 6.5), size: 10.5, w: FontWeight.w700);
      drawText(c, '${alts[i].toStringAsFixed(1)} m', Offset(lc0.dx, lc0.dy + 7), size: 10, w: FontWeight.w600, color: const Color(0xFF3FE883));
    }

    // merkez işareti
    final mk = _sp(const Color(0xCCE8EEF0), 1.6);
    c.drawCircle(o, 8, mk);
    c.drawLine(o + const Offset(-13, 0), o + const Offset(13, 0), mk);
    c.drawLine(o + const Offset(0, -13), o + const Offset(0, 13), mk);

    // pusula + radar
    _compass(c, Offset(s.width - 30, 42));
    _radar(c, Offset(s.width - 66, 122));

    // ölçek çubuğu
    final sb = _sp(Colors.white, 1.6);
    final bx = s.width - 24 - 10 * k, by = s.height - 22;
    c.drawLine(Offset(bx, by), Offset(bx + 10 * k, by), sb);
    c.drawLine(Offset(bx, by - 5), Offset(bx, by + 5), sb);
    c.drawLine(Offset(bx + 10 * k, by - 5), Offset(bx + 10 * k, by + 5), sb);
    _halo(c, '10 m', Offset(bx + 5 * k, by - 12), size: 10);
    c.restore();
  }

  void _compass(Canvas c, Offset n) {
    c.drawCircle(n, 17, _fp(const Color(0xCC0A1A20)));
    c.drawCircle(n, 17, _sp(const Color(0xFF3B5258), 1));
    c.drawPath(
      Path()
        ..moveTo(n.dx, n.dy - 11)
        ..lineTo(n.dx + 5, n.dy + 5)
        ..lineTo(n.dx, n.dy + 2)
        ..lineTo(n.dx - 5, n.dy + 5)
        ..close(),
      _fp(const Color(0xFFE8EEF0)),
    );
    drawText(c, 'K', Offset(n.dx, n.dy - 25), size: 10, w: FontWeight.w700, color: const Color(0xFF9FB1B6));
  }

  /// HOME merkezli radar: kuzey yukarı; menzil en uzak havadaki İHA'ya göre seçilir; süpürme animasyonlu.
  void _radar(Canvas c, Offset o) {
    final pw = [for (final d in g) Offset(cx + d.dx, cy + d.dy)];
    double mx = 0;
    for (int i = 0; i < 3; i++) {
      if (air[i]) mx = math.max(mx, pw[i].distance);
    }
    int rng = 1280;
    for (final r in _ranges) {
      if (r * 0.9 >= mx) {
        rng = r;
        break;
      }
    }
    final kk = 48 / rng;

    c.drawCircle(o, 52, _fp(const Color(0xC70A1A20)));
    c.drawCircle(o, 52, _sp(const Color(0xFF3FD97F), 1.8));
    final grid = _sp(const Color(0xFF27424A), 1);
    c.drawCircle(o, 26, grid);
    c.drawCircle(o, 50, grid);
    c.drawLine(Offset(o.dx, o.dy - 50), Offset(o.dx, o.dy + 50), grid);
    c.drawLine(Offset(o.dx - 50, o.dy), Offset(o.dx + 50, o.dy), grid);

    // süpürme (5 sn / tur)
    c.save();
    c.clipPath(Path()..addOval(Rect.fromCircle(center: o, radius: 50)));
    c.translate(o.dx, o.dy);
    c.rotate(t * 2 * math.pi / 5);
    const slices = 14;
    const span = 50 * math.pi / 180;
    const sl = span / slices;
    for (int i = 0; i < slices; i++) {
      final a0 = -math.pi / 2 - span + i * sl;
      c.drawArc(Rect.fromCircle(center: Offset.zero, radius: 48), a0, sl + .01, true, _fp(Color.fromRGBO(63, 217, 127, .5 * (i + 1) / slices)));
    }
    c.drawLine(Offset.zero, const Offset(0, -50), _sp(const Color(0xCC3FD97F), 1.4));
    c.restore();

    // HOME işareti
    c.drawPath(
      Path()
        ..moveTo(o.dx, o.dy - 4)
        ..lineTo(o.dx + 4, o.dy)
        ..lineTo(o.dx, o.dy + 4)
        ..lineTo(o.dx - 4, o.dy)
        ..close(),
      _sp(Colors.white, 1.2),
    );
    _halo(c, 'K', Offset(o.dx, o.dy - 58), size: 9, color: const Color(0xFF9FB1B6));
    drawText(c, '$rng m', Offset(o.dx, o.dy + 41), size: 8.5, w: FontWeight.w700, color: const Color(0xFF3FD97F), ls: .8);

    // İHA'lar
    for (int i = 0; i < 3; i++) {
      final b = Offset(o.dx + (pw[i].dx * kk).clamp(-48.0, 48.0).toDouble(), o.dy - (pw[i].dy * kk).clamp(-48.0, 48.0).toDouble());
      if (sel == i) c.drawCircle(b, 6.5, _sp(const Color(0xFFF5B73D), 1.2));
      c.drawCircle(b, 3, _fp(air[i] ? const Color(0xFF3FD97F) : const Color(0xFF8BA0A5)));
      _halo(c, '${i + 1}', b + const Offset(5, -4), size: 8, left: true);
    }
  }

  @override
  bool shouldRepaint(covariant _TopPainter o) => true;
}

/// Yandan (pitch) ve arkadan (roll) görünüm: merkez irtifası kesikli çizgi, zemin yaklaşınca yükselir.
class _SidePainter extends CustomPainter {
  _SidePainter({required this.g, required this.z, required this.rot, required this.rear});
  final List<_G> g;
  final double z, rot;
  final bool rear;

  @override
  void paint(Canvas c, Size s) {
    final sc = math.max(s.width / 280, s.height / 150);
    c.save();
    c.translate(s.width / 2, s.height / 2);
    c.scale(sc);
    c.translate(-140, -75);

    final gy = (75 + z * 5).clamp(0.0, 400.0).toDouble();
    c.drawRect(Rect.fromLTWH(0, gy, 280, 260), _fp(const Color(0x593B5258)));
    c.drawLine(Offset(0, gy), Offset(280, gy), _sp(const Color(0xFF8BA0A5), 2));
    _dashLine(c, const Offset(0, 75), const Offset(280, 75), _sp(const Color(0xFF2A4046), 1), 4, 5);

    final pts = <Offset>[];
    for (final d in g) {
      pts.add(rear
          ? Offset(140 + d.rr * 10.5 + d.ff * 3, 75 - d.dz * 5 - d.ff * 1.4)
          : Offset(140 + d.ff * 14 + d.rr * 3, 75 - d.dz * 5 - d.rr * 1.4));
    }
    final sorted = [...pts]..sort((a, b) => a.dx.compareTo(b.dx));
    final link = _sp(const Color(0xBF4DB2FF), 1.6);
    _dashLine(c, sorted[0], sorted[1], link, 5, 4);
    _dashLine(c, sorted[1], sorted[2], link, 5, 4);

    for (int i = 0; i < 3; i++) {
      if (rear) {
        c.save();
        c.translate(pts[i].dx, pts[i].dy);
        c.rotate(rot * math.pi / 180);
        drawRearQuad(c, 0, 0, .85, 1, const Color(0xFF3FD97F));
        c.restore();
      } else {
        drawSideQuad(c, pts[i], .95, rot, const Color(0xFF3FD97F));
      }
      drawText(c, '${i + 1}', Offset(pts[i].dx, pts[i].dy - (rear ? 19 : 17)), size: 10, w: FontWeight.w700, color: const Color(0xFFE8EEF0));
    }
    if (!rear) {
      final a = _sp(const Color(0xFF9FB1B6), 1.4);
      c.drawLine(const Offset(14, 134), const Offset(40, 134), a);
      c.drawLine(const Offset(34, 129), const Offset(40, 134), a);
      c.drawLine(const Offset(34, 139), const Offset(40, 134), a);
      drawText(c, 'İLERİ', const Offset(46, 135), size: 9.5, color: const Color(0xFF9FB1B6), align: TextAlign.left, ls: 1);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _SidePainter o) => true;
}
