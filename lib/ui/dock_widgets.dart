import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app_state.dart';
import 'painters.dart';
import 'qr_card.dart';
import 'theme.dart';
import 'uav_data.dart';
import 'uav_strip.dart';
import 'widgets.dart';

// ───────────────────────── Ana Sayfa hücre widget'ları ─────────────────────────
// Alt çubuktan sürüklenen her öğenin hücre içindeki görünümü.
// İçerikler diğer sayfalardaki (Kontrol, Yarı Otonom, Kamera, Komut, Log) parçalardan uyarlanmıştır;
// değerler şimdilik örnek veridir.

/// Alt çubuktaki ada göre hücre içeriği; tanınmayan ad için null.
Widget? dockWidget(String name) => switch (name) {
      'HUD' => const DockHud(),
      'Formasyon' => const DockFormation(),
      'Komutlar' => const DockCommands(),
      'Joystick' => const DockJoystick(),
      'QR' => const DockQr(),
      'Durum' => const DockStatus(),
      'Uyarılar' => const DockAlerts(),
      'Zenoh Yolu' => const DockZenoh(),
      'Terminal' => const DockTerminal(),
      'Log Kayıtları' => const DockLogs(),
      'Sıkıştırma' => const DockCompression(),
      _ => null,
    };

String _sgn(double v, [int d = 1]) => '${v >= 0 ? '+' : '−'}${v.abs().toStringAsFixed(d)}';

String _hms() {
  final n = DateTime.now();
  String p(int v) => v.toString().padLeft(2, '0');
  return '${p(n.hour)}:${p(n.minute)}:${p(n.second)}';
}

/// İHA seçim sekmeleri (İHA-1 / İHA-2 / İHA-3).
Widget _uavTabs(int sel, ValueChanged<int> onSel, {bool all = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (int i = 0; i < kUavs.length; i++)
        Padding(
          padding: const EdgeInsets.only(left: 5),
          child: InkWell(
            onTap: () => onSel(i),
            child: Tag('İHA-${i + 1}', kind: i == sel ? TagKind.on : TagKind.normal, height: 22, fontSize: 10),
          ),
        ),
      if (all)
        Padding(
          padding: const EdgeInsets.only(left: 5),
          child: InkWell(
            onTap: () => onSel(-1),
            child: Tag('TÜMÜ', kind: sel == -1 ? TagKind.on : TagKind.normal, height: 22, fontSize: 10),
          ),
        ),
    ]);

/// Etiket + değer kutusu (HUD okumaları).
Widget _readout(String label, String value, {Color? color}) => Container(
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: isLight ? L.sf : const Color(0xFF0D1A1D),
        borderRadius: BorderRadius.circular(isLight ? 6 : 2),
        border: Border.all(color: isLight ? L.sfLine : C.cardLine),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: ts(9, color: C.label, w: FontWeight.w600, ls: 1.1)),
          Text(value, style: ts(14, color: color ?? C.text, w: FontWeight.w600)),
        ]),
      ),
    );

/// Açık temada da koyu kalan enstrüman kutusu.
Widget _darkBox(Widget child) => Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF0A1417),
        border: Border.all(color: D.termLine),
        borderRadius: BorderRadius.circular(3),
      ),
      child: KeepDark(child: child),
    );

// ───────────────────────── HUD ─────────────────────────

class DockHud extends StatefulWidget {
  const DockHud({super.key});
  @override
  State<DockHud> createState() => _DockHudState();
}

class _DockHudState extends State<DockHud> {
  int _sel = 0;

  @override
  Widget build(BuildContext context) {
    final u = kUavs[_sel];
    final reads = [
      _readout('YER HIZI', '${u.speed.toStringAsFixed(1)} m/s'),
      _readout('DİKEY HIZ', '${_sgn(u.vspeed)} m/s'),
      _readout('İRTİFA', '${u.alt.toStringAsFixed(1)} m'),
      _readout('BATARYA', '${u.pct}% · ${u.bat.toStringAsFixed(1)}V', color: u.pctColor),
      _readout('ROLL', '${_sgn(u.roll)}°'),
      _readout('PITCH', '${_sgn(u.pitch)}°'),
      _readout('YÖN', '${u.heading.toStringAsFixed(0)}°'),
      _readout('GPS / HDOP', '${u.gps} · ${u.hdop.toStringAsFixed(1)}'),
    ];
    Widget grid() => Column(children: [
          for (int r = 0; r < 4; r++) ...[
            if (r > 0) gap(5),
            Expanded(child: Row(children: [Expanded(child: reads[r * 2]), gap(5), Expanded(child: reads[r * 2 + 1])])),
          ],
        ]);
    final att = _darkBox(CustomPaint(painter: BigAttitudePainter(roll: u.roll, pitch: u.pitch, heading: u.heading)));
    return Panel(
      title: 'HUD',
      trailing: _uavTabs(_sel, (i) => setState(() => _sel = i)),
      child: LayoutBuilder(builder: (context, b) {
        if (b.maxWidth > b.maxHeight * 1.25) {
          return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(flex: 11, child: att),
            gap(8),
            Expanded(flex: 9, child: grid()),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(flex: 11, child: att),
          gap(8),
          Expanded(flex: 9, child: grid()),
        ]);
      }),
    );
  }
}

// ───────────────────────── Formasyon ─────────────────────────

class DockFormation extends StatefulWidget {
  const DockFormation({super.key});
  @override
  State<DockFormation> createState() => _DockFormationState();
}

class _DockFormationState extends State<DockFormation> {
  static const _names = ['OK BAŞI', 'V', 'ÇİZGİ'];
  int _form = 0;

  @override
  void initState() {
    super.initState();
    final f = kQrTasks.last.stepFor(teamId.value).frm;
    _form = f == 'ok' ? 0 : (f == 'v' ? 1 : 2);
  }

  Widget _tile(int i) {
    final on = _form == i;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _form = i),
        child: Container(
          margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: on ? lc(0xFF17402F) : lc(0xFF18292E),
            border: Border.all(color: on ? C.green : lc(0xFF33505A), width: on ? 1.5 : 1),
          ),
          padding: const EdgeInsets.all(6),
          child: Column(children: [
            Expanded(child: CustomPaint(size: Size.infinite, painter: FormationIconPainter(i, color: on ? C.green : C.text))),
            gap(3),
            FittedBox(fit: BoxFit.scaleDown, child: Text(_names[i], style: ts(11.5, color: on ? C.green : C.text, w: FontWeight.w600))),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = kQrTasks.last.stepFor(teamId.value);
    return Panel(
      title: 'FORMASYON',
      trailing: Tag('QR · ${st.frmName}', fontSize: 10, height: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(flex: 3, child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (int i = 0; i < 3; i++) _tile(i)])),
        gap(8),
        Expanded(
          flex: 2,
          child: ListenableBuilder(
            listenable: Listenable.merge([formDistance, takeoffAlt]),
            builder: (context, _) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: _readout('AJAN ARASI', '${formDistance.value.toStringAsFixed(0)} m')),
              gap(6),
              Expanded(child: _readout('İRTİFA', '${takeoffAlt.value.toStringAsFixed(0)} m')),
              gap(6),
              Expanded(child: _readout('MANEVRA P/R', '${st.pitch.toStringAsFixed(0)}° / ${st.roll.toStringAsFixed(0)}°')),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── Komutlar ─────────────────────────

class DockCommands extends StatefulWidget {
  const DockCommands({super.key});
  @override
  State<DockCommands> createState() => _DockCommandsState();
}

class _DockCommandsState extends State<DockCommands> {
  int _sel = -1; // -1 tümü
  String _last = 'Henüz komut gönderilmedi';

  void _send(String cmd) {
    final who = _sel == -1 ? 'TÜMÜ' : 'İHA-${_sel + 1}';
    setState(() => _last = '${_hms()} · $who → $cmd');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([komutLocked, missionStarted]),
      builder: (context, _) {
        final locked = komutLocked.value;
        Widget b(String l, BtnKind k, [VoidCallback? f]) => Expanded(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: MetalButton(l, kind: k, height: double.infinity, fontSize: 11.5, ls: 1, hPad: 4, onTap: locked ? null : (f ?? () => _send(l))),
              ),
            );
        final started = missionStarted.value;
        return Panel(
          title: 'KOMUTLAR',
          trailing: _uavTabs(_sel, (i) => setState(() => _sel = i), all: true),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [b('ARM', BtnKind.green), b('KALKIŞ', BtnKind.green), b('BEKLE', BtnKind.normal)])),
            Expanded(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [b('EVE DÖN', BtnKind.redTint), b('İNİŞ', BtnKind.redTint), b('DISARM', BtnKind.gray)])),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                b(started ? 'GÖREVİ DURDUR' : 'GÖREVİ BAŞLAT', started ? BtnKind.amber : BtnKind.accent, () {
                  missionStarted.value = !started;
                  _send(started ? 'görev durduruldu' : 'görev başlatıldı');
                }),
                b('ACİL DURDUR', BtnKind.danger),
              ]),
            ),
            gap(4),
            Text(locked ? 'Komutlar kilitli' : _last, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, color: locked ? C.amber : C.mut)),
          ]),
        );
      },
    );
  }
}

// ───────────────────────── Joystick ─────────────────────────

class DockJoystick extends StatefulWidget {
  const DockJoystick({super.key});
  @override
  State<DockJoystick> createState() => _DockJoystickState();
}

class _DockJoystickState extends State<DockJoystick> {
  // sol: throttle (y) / yaw (x) · sağ: pitch (y) / roll (x); -1..1
  final _v = [Offset.zero, Offset.zero];

  Widget _stick(int i, String title, String xName, String yName) {
    return Expanded(
      child: Column(children: [
        Text(title, style: ts(10, color: C.label, w: FontWeight.w600, ls: 1)),
        gap(4),
        Expanded(
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(builder: (context, b) {
                void upd(Offset p) {
                  var x = (p.dx / b.maxWidth - .5) / .3;
                  var y = (p.dy / b.maxHeight - .56) / .3;
                  final q = math.sqrt(x * x + y * y);
                  if (q > 1) {
                    x /= q;
                    y /= q;
                  }
                  setState(() => _v[i] = Offset(x, y));
                }

                return Listener(
                  onPointerDown: (e) => upd(e.localPosition),
                  onPointerMove: (e) => upd(e.localPosition),
                  onPointerUp: (_) => setState(() => _v[i] = Offset.zero),
                  onPointerCancel: (_) => setState(() => _v[i] = Offset.zero),
                  child: KeepDark(child: CustomPaint(painter: JoystickPainter(_v[i].dx * 34, _v[i].dy * 34))),
                );
              }),
            ),
          ),
        ),
        gap(4),
        Text('$xName ${_sgn(_v[i].dx, 2)}  ·  $yName ${_sgn(-_v[i].dy, 2)}', style: ts(10.5, color: C.mut)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'JOYSTICK',
      trailing: const Tag('SÜRÜ HAREKET MODU', fontSize: 10, height: 22),
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _stick(0, 'THROTTLE / YAW', 'YAW', 'THR'),
        gap(8),
        _stick(1, 'PITCH / ROLL', 'ROLL', 'PITCH'),
      ]),
    );
  }
}

// ───────────────────────── QR ─────────────────────────

class DockQr extends StatelessWidget {
  const DockQr({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: qrSeen,
      builder: (context, seen, _) => Panel(
        title: 'QR',
        trailing: Tag(seen ? 'QR-1 ÇÖZÜLDÜ' : 'QR ARANIYOR', kind: seen ? TagKind.on : TagKind.normal, fontSize: 10, height: 22),
        child: LayoutBuilder(builder: (context, b) {
          final cam = ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: KeepDark(child: CustomPaint(size: Size.infinite, painter: QrCameraPainter())),
          );
          final card = SingleChildScrollView(child: QrParsedCard(task: qrByNo(1)!));
          if (b.maxWidth > b.maxHeight * 1.6) {
            return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: cam), gap(8), Expanded(child: card)]);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(flex: 5, child: cam), gap(8), Expanded(flex: 4, child: card)]);
        }),
      ),
    );
  }
}

// ───────────────────────── Durum ─────────────────────────

class DockStatus extends StatefulWidget {
  const DockStatus({super.key});
  @override
  State<DockStatus> createState() => _DockStatusState();
}

class _DockStatusState extends State<DockStatus> {
  static const _phases = [
    'Kalkış',
    'QR\'a rotasyon',
    'QR-1 okundu',
    'Formasyon',
    'Manevra',
    'İrtifa',
    'Birey ekle/çıkar',
    'Sonraki QR',
    'QR=0 → Home',
    'Güvenli iniş',
    'Disarm',
  ];
  static const _demo = ['00:12:41', '00:13:05', '00:13:22', '00:13:56'];
  static const _snap = 3;

  int _phase = _snap;
  bool _running = false;
  final Map<int, String> _stamps = {};
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      if (missionStarted.value) {
        setState(() {
          if (!_running) {
            _running = true;
            _phase = 0;
            _stamps
              ..clear()
              ..[0] = _hms();
          } else {
            _phase = (_phase + 1) % _phases.length;
            if (_phase == 0) _stamps.clear();
            _stamps[_phase] = _hms();
          }
        });
      } else if (_running) {
        setState(() {
          _running = false;
          _phase = _snap;
          _stamps.clear();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _row(String mark, String time, String text, Color col, {bool bold = false}) => SizedBox(
        height: 24,
        child: Row(children: [
          SizedBox(width: 18, child: Text(mark, textAlign: TextAlign.center, style: ts(11, color: col))),
          gap(6),
          SizedBox(width: 58, child: Text(time, style: ts(11, color: C.label))),
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, color: col, w: bold ? FontWeight.w700 : FontWeight.w500))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (int i = 0; i < _phases.length; i++) {
      final time = _stamps[i] ?? (!_running && i < _demo.length ? _demo[i] : '');
      if (i == _phase) {
        rows.add(_row('●', time, _phases[i], C.green, bold: true));
      } else if (i < _phase) {
        rows.add(_row('✓', time, _phases[i], i == 2 ? C.blue : C.mut));
      } else {
        rows.add(_row('○', '', _phases[i], C.label));
      }
      if (i == 2 && _phase > 2) rows.add(_row('✓', _stamps[3] ?? '00:13:38', 'Kırmızı alan algılandı', C.red));
    }
    return Panel(
      title: 'DURUM',
      trailing: Tag(_running ? 'GÖREV SÜRÜYOR' : 'ANLIK GÖRÜNTÜ', kind: _running ? TagKind.on : TagKind.normal, fontSize: 10, height: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('AŞAMA', style: ts(10, color: C.label, w: FontWeight.w600, ls: 1)),
          gap(8),
          Expanded(child: Text(_phases[_phase], maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, color: C.green, w: FontWeight.w700))),
          Text('${_phase + 1} / ${_phases.length}', style: ts(11, color: C.mut)),
        ]),
        gap(6),
        ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(value: (_phase + 1) / _phases.length, minHeight: 4, color: C.green, backgroundColor: C.dark),
        ),
        gap(6),
        Expanded(child: ListView(children: rows)),
      ]),
    );
  }
}

// ───────────────────────── Uyarılar ─────────────────────────

class DockAlerts extends StatelessWidget {
  const DockAlerts({super.key});

  static const _items = [
    (2, '14:12:24', 'İHA-3', 'Batarya %64 · düşük seviyeye yaklaşıyor'),
    (2, '14:12:12', 'İHA-3', 'Formasyon sapması · 2.1 m'),
    (3, '14:12:05', 'İHA-3', 'QR okunamadı · kamera · 3 deneme'),
    (2, '14:12:01', 'İHA-3', 'Telemetri gecikmesi 240 ms'),
    (2, '14:12:02', 'İHA-1', 'Formasyon sapması · 1.4 m'),
    (1, '14:11:58', 'SİSTEM', 'Hız komutu alındı · 10.1 m/s'),
  ];

  Widget _row(int lv, String t, String who, String msg) {
    final col = lv == 3 ? C.red : (lv == 2 ? C.amber : C.blue);
    final icon = lv == 3 ? Icons.error_outline : (lv == 2 ? Icons.warning_amber_rounded : Icons.info_outline);
    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: col.withValues(alpha: .08),
        border: Border(left: BorderSide(color: col, width: 3)),
        borderRadius: BorderRadius.circular(2),
      ),
      child: Row(children: [
        Icon(icon, size: 16, color: col),
        gap(8),
        SizedBox(width: 56, child: Text(t, style: ts(11, color: C.label))),
        SizedBox(width: 54, child: Text(who, style: ts(11, color: col, w: FontWeight.w700))),
        Expanded(child: Text(msg, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: linkLost,
      builder: (context, lost, _) {
        final crit = _items.where((e) => e.$1 == 3).length + (lost ? 1 : 0);
        return Panel(
          title: 'UYARILAR',
          trailing: Tag('$crit KRİTİK · ${_items.where((e) => e.$1 == 2).length} UYARI', kind: crit > 0 ? TagKind.red : TagKind.normal, fontSize: 10, height: 22),
          child: ListView(children: [
            if (lost) _row(3, _hms(), 'YKİ', 'Bağlantı kesildi · otonom görev devam ediyor'),
            for (final e in _items) _row(e.$1, e.$2, e.$3, e.$4),
          ]),
        );
      },
    );
  }
}

// ───────────────────────── Zenoh Yolu ─────────────────────────

class DockZenoh extends StatelessWidget {
  const DockZenoh({super.key});

  Widget _node(String title, String sub, Color col, {IconData? icon, Widget? iconWidget}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: col.withValues(alpha: .08),
          border: Border.all(color: col.withValues(alpha: .6)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          iconWidget ?? Icon(icon, size: 16, color: col),
          gap(7),
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: ts(12, w: FontWeight.w700)),
            Text(sub, style: ts(10, color: C.mut)),
          ]),
        ]),
      );

  Widget _link(String label, bool ok) => SizedBox(
        height: 26,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 2, height: 26, color: ok ? C.green : C.red),
          gap(8),
          Text(label, style: ts(10.5, color: ok ? C.mut : C.red)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([linkLost, stripSlots]),
      builder: (context, _) {
        final lost = linkLost.value;
        final placed = stripSlots.value.whereType<StripSlot>().toList();
        return Panel(
          title: 'ZENOH YOLU',
          trailing: Tag(lost ? 'KESİK' : 'AKTİF', kind: lost ? TagKind.red : TagKind.on, fontSize: 10, height: 22),
          child: SingleChildScrollView(
            child: Column(children: [
              _node('YER İSTASYONU', 'SwarmGCS · bu bilgisayar', C.blue, icon: Icons.desktop_windows_outlined),
              _link('tcp/7447 · 12 ms', !lost),
              _node('ZENOH ROUTER', 'zenohd · yönlendirici', lost ? C.red : C.green, icon: Icons.hub_outlined),
              _link(lost ? 'bağlantı yok' : 'UDP · 4.8 Hz telemetri', !lost),
              if (placed.isEmpty)
                Text('Şeritte araç yok — üst şeride araç sürükleyin.', style: ts(11.5, color: C.mut))
              else
                Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
                  for (final s in placed)
                    _node(
                      slotInfo(s).name,
                      s.isIka ? 'swarm/ika/**' : 'swarm/uav${s.uav + 1}/**',
                      lost ? C.red : C.green,
                      iconWidget: s.isIka
                          ? TankIcon(size: 18, color: lost ? C.red : C.green)
                          : DroneIcon(size: 18, color: lost ? C.red : C.green),
                    ),
                ]),
              gap(10),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('KONULAR', style: ts(10, color: C.label, w: FontWeight.w600, ls: 1)),
              ),
              gap(4),
              for (final t in const [
                ('swarm/*/telemetry', 'konum · hız · batarya'),
                ('swarm/*/status', 'mod · arm · aşama'),
                ('swarm/*/cmd', 'YKİ → araç komutları'),
                ('swarm/qr', 'çözülen QR içeriği'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(children: [
                    SizedBox(width: 140, child: Text(t.$1, style: ts(11.5, color: C.green, w: FontWeight.w600))),
                    Expanded(child: Text(t.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, color: C.mut))),
                  ]),
                ),
            ]),
          ),
        );
      },
    );
  }
}

// ───────────────────────── Terminal ─────────────────────────

class DockTerminal extends StatefulWidget {
  const DockTerminal({super.key});
  @override
  State<DockTerminal> createState() => _DockTerminalState();
}

class _DockTerminalState extends State<DockTerminal> {
  final List<(String, Color)> _lines = [
    ('SwarmGCS komut terminali · yardım için "help"', D.mut),
    ('14:12:33 [İHA-1] > mode GUIDED', D.blue),
    ('14:12:33 [İHA-1] Mode GUIDED', D.green),
    ('14:12:34 [İHA-2] > arm throttle', D.blue),
    ('14:12:35 [İHA-2] ARMED · kalkış bekleniyor', D.green),
  ];
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  int _target = 0;

  @override
  void dispose() {
    _ctl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _run(String raw) {
    final cmd = raw.trim();
    if (cmd.isEmpty) return;
    final who = '[İHA-${_target + 1}]';
    final t = _hms();
    _lines.add(('$t $who > $cmd', D.blue));
    final p = cmd.toLowerCase().split(RegExp(r'\s+'));
    switch (p.first) {
      case 'help':
        _lines.add(('Komutlar: arm throttle · disarm · takeoff <m> · mode <MOD> · rtl · land · status · clear', D.mut));
      case 'clear':
        _lines.clear();
      case 'arm':
        _lines.add(('$t $who ARMED', D.green));
      case 'disarm':
        _lines.add(('$t $who DISARMED', D.amber));
      case 'takeoff':
        final m = p.length > 1 ? double.tryParse(p[1]) : null;
        _lines.add(m == null ? ('$t $who Hata: takeoff <irtifa m>', D.red) : ('$t $who Kalkış · hedef ${m.toStringAsFixed(0)} m', D.green));
      case 'mode':
        _lines.add(p.length > 1 ? ('$t $who Mode ${p[1].toUpperCase()}', D.green) : ('$t $who Hata: mode <MOD>', D.red));
      case 'rtl':
        _lines.add(('$t $who Eve dönüş başladı', D.amber));
      case 'land':
        _lines.add(('$t $who İniş başladı', D.amber));
      case 'status':
        final u = kUavs[_target];
        _lines.add(('$t $who alt ${u.alt.toStringAsFixed(1)} m · hız ${u.speed.toStringAsFixed(1)} m/s · bat %${u.pct}', D.text));
      default:
        _lines.add(('$t $who Bilinmeyen komut: ${p.first} · "help" yazın', D.red));
    }
    _ctl.clear();
    setState(() {});
    _focus.requestFocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      title: 'TERMİNAL',
      trailing: _uavTabs(_target, (i) => setState(() => _target = i)),
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
        decoration: BoxDecoration(color: D.term, border: Border.all(color: D.termLine), borderRadius: BorderRadius.circular(3)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              itemCount: _lines.length,
              itemBuilder: (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(_lines[i].$1, style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: _lines[i].$2)),
              ),
            ),
          ),
          Row(children: [
            Text('İHA-${_target + 1} \$ ', style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: D.green)),
            Expanded(
              child: TextField(
                controller: _ctl,
                focusNode: _focus,
                onSubmitted: _run,
                cursorColor: D.green,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5, color: D.text),
                decoration: const InputDecoration(isDense: true, border: InputBorder.none, hintText: 'komut yazın…', hintStyle: TextStyle(color: D.label, fontSize: 12)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ───────────────────────── Log Kayıtları ─────────────────────────

/// Bir log kaydı: (saat, kategori, seviye 0 bilgi · 1 başarılı · 2 uyarı · 3 hata, mesaj).
typedef _LogEv = (String, String, int, String);

/// Her İHA'nın kendi log listesi (Log sayfasındaki örnek kayıtlardan; formasyon adı takımın QR bloğundan).
List<List<_LogEv>> _uavLogs() {
  final q = kQrTasks.last;
  final st = q.stepFor(teamId.value);
  final nx = q.nextFor(teamId.value);
  final fn = st.frm == 'ok' ? 'Ok Başı' : (st.frm == 'v' ? 'V-Tipi' : 'Çizgi');
  final live = 'QR-$nx';
  return [
    [
      ('14:12:30', 'TELEMETRİ', 0, 'Telemetri aktif · 4.8 Hz · gecikme 84 ms'),
      ('14:12:22', 'FORMASYON', 1, 'Formasyon korundu ($fn) · hata 0.2 m'),
      ('14:12:14', 'QR', 2, '$live okunuyor · güven %64 · 2. deneme'),
      ('14:12:10', 'WAYPOINT', 1, 'WP-02 geçildi'),
      ('14:12:02', 'FORMASYON', 2, 'Formasyon sapması ($fn) · 1.4 m'),
      ('14:11:58', 'KOMUT', 0, 'Hız komutu alındı · 10.1 m/s'),
      ('14:11:52', 'GPS', 1, 'GPS fix 3D · 12 uydu · HDOP 1.0'),
      ('14:11:50', 'QR', 1, 'QR-1 çözüldü · $fn · güven %97'),
      ('14:11:48', 'BATARYA', 0, 'Batarya %88 · 15.8 V'),
      ('14:11:40', 'BAĞLANTI', 0, 'Zenoh bağlantısı kuruldu · 12 ms'),
      ('14:11:36', 'SİSTEM', 0, 'ARM edildi · GUIDED modu'),
      ('14:11:30', 'SİSTEM', 0, 'Ön uçuş kontrolleri tamam'),
    ],
    [
      ('14:12:30', 'TELEMETRİ', 0, 'Telemetri aktif · 4.8 Hz · gecikme 91 ms'),
      ('14:12:24', 'BATARYA', 0, 'Batarya %76 · 15.1 V'),
      ('14:12:22', 'FORMASYON', 1, 'Formasyon korundu ($fn) · hata 0.3 m'),
      ('14:12:15', 'GPS', 1, 'Uydu sayısı 11 · HDOP 1.1'),
      ('14:12:10', 'WAYPOINT', 1, 'WP-02 geçildi'),
      ('14:12:02', 'FORMASYON', 2, 'Formasyon sapması ($fn) · 1.1 m'),
      ('14:11:58', 'KOMUT', 0, 'Hız komutu alındı · 10.1 m/s'),
      ('14:11:47', 'TELEMETRİ', 0, 'Paket kaybı %0.4 · kabul edilebilir'),
      ('14:11:40', 'BAĞLANTI', 0, 'Zenoh bağlantısı kuruldu · 14 ms'),
      ('14:11:36', 'SİSTEM', 0, 'ARM edildi · GUIDED modu'),
      ('14:11:32', 'SİSTEM', 0, 'Pusula kalibrasyonu doğrulandı'),
      ('14:11:30', 'SİSTEM', 0, 'Ön uçuş kontrolleri tamam'),
    ],
    [
      ('14:12:30', 'DURUM', 2, 'Mavi alanda bekleniyor · kalan 12 s'),
      ('14:12:24', 'BATARYA', 2, 'Batarya %64 · 14.6 V · düşük seviyeye yaklaşıyor'),
      ('14:12:18', 'FORMASYON', 2, 'Sürüden ayrıldı · mavi alana yönleniyor'),
      ('14:12:16', 'KOMUT', 0, 'Ayrılma komutu alındı'),
      ('14:12:12', 'FORMASYON', 2, 'Formasyon sapması ($fn) · 2.1 m'),
      ('14:12:05', 'QR', 3, '$live okunamadı · İHA-3 kamerası · 3 deneme'),
      ('14:12:01', 'TELEMETRİ', 2, 'Telemetri gecikmesi 240 ms'),
      ('14:11:58', 'KOMUT', 0, 'Hız komutu alındı · 10.1 m/s'),
      ('14:11:52', 'GPS', 1, 'GPS fix 3D · 11 uydu · HDOP 1.1'),
      ('14:11:40', 'BAĞLANTI', 0, 'Zenoh bağlantısı kuruldu · 16 ms'),
      ('14:11:36', 'SİSTEM', 0, 'ARM edildi · GUIDED modu'),
      ('14:11:30', 'SİSTEM', 0, 'Ön uçuş kontrolleri tamam'),
    ],
  ];
}

class DockLogs extends StatefulWidget {
  const DockLogs({super.key});
  @override
  State<DockLogs> createState() => _DockLogsState();
}

class _DockLogsState extends State<DockLogs> {
  int _uav = 0; // 0..2 tek İHA · -1 hepsi (her İHA kendi sütununda)
  int _lv = -1; // -1 tümü · 0 bilgi · 1 başarılı · 2 uyarı · 3 hata

  static const _lvNames = ['BİLGİ', 'OK', 'UYARI', 'HATA'];

  Color _col(int lv) => switch (lv) { 1 => C.green, 2 => C.amber, 3 => C.red, _ => C.blue };

  Widget _chip(String t, bool on, VoidCallback f) => Padding(
        padding: const EdgeInsets.only(right: 4),
        child: InkWell(onTap: f, child: Tag(t, kind: on ? TagKind.on : TagKind.normal, height: 22, fontSize: 9.5)),
      );

  /// Tek İHA'nın log listesi.
  Widget _list(List<_LogEv> evs, {bool compact = false}) {
    final list = evs.where((e) => _lv == -1 || e.$3 == _lv).toList();
    if (list.isEmpty) {
      return Center(child: Text('Bu seviyede kayıt yok', style: ts(11.5, color: C.mut)));
    }
    return ListView.separated(
      itemCount: list.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: C.panelLine),
      itemBuilder: (context, i) {
        final e = list[i];
        final col = _col(e.$3);
        final time = SizedBox(width: 56, child: Text(e.$1, style: ts(11, color: C.label)));
        final cat = Text(e.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(10, color: col, w: FontWeight.w700, ls: .5));
        final msg = Text(e.$4, maxLines: compact ? 2 : 1, overflow: TextOverflow.ellipsis, style: ts(12));
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: compact ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
            Container(width: 3, height: compact ? 30 : 14, color: col),
            gap(7),
            if (compact)
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [time, Flexible(child: cat)]),
                  gap(2),
                  msg,
                ]),
              )
            else ...[
              time,
              SizedBox(width: 82, child: cat),
              Expanded(child: msg),
            ],
          ]),
        );
      },
    );
  }

  /// "Hepsi" görünümünde bir İHA'nın sütun başlığı.
  Widget _head(int i, List<_LogEv> evs) {
    final u = kUavs[i];
    final warn = evs.where((e) => e.$3 >= 2).length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
      decoration: BoxDecoration(color: C.dark, border: Border(bottom: BorderSide(color: C.green, width: 1.5))),
      child: Row(children: [
        DroneIcon(size: 15, color: C.green),
        gap(4),
        Expanded(child: Text(u.name, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: ts(12, w: FontWeight.w700))),
        if (warn > 0)
          Tooltip(
            message: '$warn uyarı',
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.warning_amber_rounded, size: 13, color: C.amber),
              Text('$warn', style: ts(11, color: C.amber, w: FontWeight.w700)),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final logs = _uavLogs();
    return Panel(
      title: 'LOG KAYITLARI',
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        for (int i = 0; i < kUavs.length; i++) _chip('İHA-${i + 1}', _uav == i, () => setState(() => _uav = i)),
        _chip('HEPSİ', _uav == -1, () => setState(() => _uav = -1)),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            Text('SEVİYE', style: ts(9.5, color: C.label, w: FontWeight.w600, ls: 1)),
            gap(8),
            _chip('TÜMÜ', _lv == -1, () => setState(() => _lv = -1)),
            for (int i = 0; i < 4; i++) _chip(_lvNames[i], _lv == i, () => setState(() => _lv = i)),
          ]),
        ),
        gap(6),
        Expanded(
          child: _uav >= 0
              ? _list(logs[_uav])
              : Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (int i = 0; i < logs.length; i++) ...[
                    if (i > 0) gap(8),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(border: Border.all(color: C.panelLine), borderRadius: BorderRadius.circular(3)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          _head(i, logs[i]),
                          Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: _list(logs[i], compact: true))),
                        ]),
                      ),
                    ),
                  ],
                ]),
        ),
      ]),
    );
  }
}

// ───────────────────────── Sıkıştırma ─────────────────────────

/// Kamera yayınlarının sıkıştırma biçimi (H.264 / H.265) ve her kameranın akış durumu.
/// Seçim, Kamera sayfası ve alt çubuktaki seçimle aynı değerdir ([videoCodec]).
class DockCompression extends StatelessWidget {
  const DockCompression({super.key});

  Widget _option(VideoCodec c, bool on) {
    final h264 = c == VideoCodec.h264;
    return Expanded(
      child: GestureDetector(
        onTap: () => videoCodec.value = c,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: on ? rgba(0x3FD97F, .14) : C.dark,
              border: Border.all(color: on ? C.green : C.panelLine, width: on ? 1.5 : 1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 16, color: on ? C.green : C.mut),
                gap(6),
                Text(c.label, style: ts(15, color: on ? C.green : C.text, w: FontWeight.w700)),
                gap(6),
                Text(h264 ? 'AVC' : 'HEVC', style: ts(10.5, color: C.mut, w: FontWeight.w600)),
              ]),
              gap(6),
              Text(h264 ? 'Yaygın, düşük işlem yükü' : 'Aynı kalitede ~%40 daha az bant', style: ts(11, color: C.mut)),
              gap(6),
              Wrap(spacing: 10, runSpacing: 2, children: [
                Text('Bit hızı ${c.bitrate}', style: ts(11, w: FontWeight.w600)),
                Text('Kodlama ${h264 ? '≈ 8 ms' : '≈ 14 ms'}', style: ts(11, w: FontWeight.w600)),
                Text('İşlemci ${h264 ? 'düşük' : 'orta'}', style: ts(11, w: FontWeight.w600)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoCodec>(
      valueListenable: videoCodec,
      builder: (context, codec, _) {
        // kamera: ad, durum, gecikme (İHA-3 sürüden ayrıldı → yayın yok)
        const cams = [('İHA-1', true, 84), ('İHA-2', true, 91), ('İHA-3', false, 240)];
        return Panel(
          title: 'SIKIŞTIRMA',
          trailing: Tag(codec.label, kind: TagKind.on, fontSize: 10, height: 22),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _option(VideoCodec.h264, codec == VideoCodec.h264),
                  gap(8),
                  _option(VideoCodec.h265, codec == VideoCodec.h265),
                ]),
              ),
              gap(10),
              Text('KAMERA AKIŞLARI', style: ts(10, color: C.label, w: FontWeight.w600, ls: 1)),
              gap(4),
              for (final (name, live, ms) in cams)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(color: C.panelLine))),
                  child: Row(children: [
                    Icon(Icons.videocam_outlined, size: 15, color: live ? C.green : C.red),
                    gap(6),
                    SizedBox(width: 52, child: Text(name, style: ts(12, w: FontWeight.w700))),
                    Expanded(
                      child: Text(
                        live ? '1280×720 · 30 FPS · ${codec.label} · ${codec.bitrate} · $ms ms' : 'yayın yok · sürüden ayrıldı',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ts(11.5, color: live ? C.text : C.red),
                      ),
                    ),
                  ]),
                ),
            ]),
          ),
        );
      },
    );
  }
}
