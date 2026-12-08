import 'dart:async';
import 'package:flutter/material.dart';
import '../app_state.dart';
import '../painters.dart';
import '../swarm_map.dart';
import '../theme.dart';
import '../uav_data.dart';
import '../widgets.dart';

/// ANA SAYFA – büyük etkileşimli sürü haritası + seçili İHA için detaylı HUD.
/// (İHA telemetri kutucukları tüm sayfalarda en üstte, bkz. UavStrip.)
class KontrolPage extends StatefulWidget {
  const KontrolPage({super.key});

  @override
  State<KontrolPage> createState() => _KontrolPageState();
}

class _KontrolPageState extends State<KontrolPage> {
  int _sel = 0;
  static const int _snapPhase = 3; // 'Formasyon' – QR-1 çözüldü, çözülen QR'ın görevleri sırayla yürütülüyor
  int _phase = _snapPhase; // görev akışı aşaması
  bool _running = false;
  bool _open = false; // durum kaydı açık mı
  final Map<int, String> _stamps = {}; // aşama → zaman damgası (görev çalışırken kaydedilir)
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted) return;
      if (missionStarted.value) {
        setState(() {
          if (!_running) {
            // görev yeni başladı: akış baştan (Kalkış) izlenir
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
      } else if (_running || _phase != _snapPhase) {
        setState(() {
          _running = false;
          _phase = _snapPhase;
          _stamps.clear();
        });
      }
    });
  }

  static String _hms() {
    final n = DateTime.now();
    String p(int v) => v.toString().padLeft(2, '0');
    return '${p(n.hour)}:${p(n.minute)}:${p(n.second)}';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Widget _ro(String label, String value, {Color? color}) => Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: isLight
            ? BoxDecoration(color: L.sf, borderRadius: BorderRadius.circular(6), border: Border.all(color: L.sfLine))
            : BoxDecoration(
                borderRadius: BorderRadius.circular(2),
                border: Border.all(color: C.cardLine),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF0B1417), Color(0xFF10201F)],
                ),
              ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: ts(9.5, color: C.label, w: FontWeight.w600, ls: 1.2)),
              gap(2),
              Text(value, style: ts(16, color: color ?? C.text, w: FontWeight.w600)),
            ],
          ),
        ),
      );

  Widget _tab(int i) {
    final on = i == _sel;
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: InkWell(
        onTap: () => setState(() => _sel = i),
        child: Tag('İHA-${i + 1}', kind: on ? TagKind.on : TagKind.normal, height: 26, fontSize: 11),
      ),
    );
  }

  void _fullHud() {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: lc(0xFF0E181B),
        insetPadding: const EdgeInsets.all(24),
        child: SizedBox(
          width: 900,
          height: 760,
          child: Stack(children: [
            Positioned.fill(child: Padding(padding: const EdgeInsets.all(10), child: _hud(full: true))),
            Positioned(
              right: 16,
              top: 14,
              child: InkWell(
                onTap: () => Navigator.of(ctx).pop(),
                child: Padding(padding: EdgeInsets.all(4), child: Icon(Icons.close, color: C.text, size: 22)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  /// Açık temada HUD, tuvaldeki gibi koyu bir enstrüman paneli olarak çizilir (göz yormaz, okunur kalır).
  Widget _hudBox(Widget child) => isLight
      ? Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: const Color(0xFF0A1417),
            border: Border.all(color: D.termLine),
            borderRadius: BorderRadius.circular(3),
          ),
          child: KeepDark(child: child),
        )
      : child;

  Widget _hud({bool full = false}) {
    final u = kUavs[_sel];
    return Panel(
      title: full ? 'HUD · ${u.name}' : 'HUD',
      trailing: full
          ? const SizedBox(width: 36)
          : Row(mainAxisSize: MainAxisSize.min, children: [
              for (int i = 0; i < kUavs.length; i++) _tab(i),
              gap(8),
              Tooltip(
                message: 'HUD\'u büyüt (tam ekran)',
                child: InkWell(
                  onTap: _fullHud,
                  child: Padding(padding: EdgeInsets.all(3), child: Icon(Icons.fullscreen, size: 22, color: C.text)),
                ),
              ),
            ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AspectRatio(
            aspectRatio: 440 / 404,
            child: _hudBox(CustomPaint(painter: BigAttitudePainter(roll: u.roll, pitch: u.pitch, heading: u.heading))),
          ),
          gap(8),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 10,
                  child: Column(
                    children: [
                      Expanded(child: Center(child: AspectRatio(aspectRatio: 1, child: KeepDark(child: CustomPaint(painter: CompassPainter(u.heading)))))),
                      gap(3),
                      Text('HDG · ${u.heading.toStringAsFixed(0)}°', style: ts(9.5, color: C.label, w: FontWeight.w600, ls: .8)),
                    ],
                  ),
                ),
                gap(8),
                Expanded(
                  flex: 11,
                  child: Column(
                    children: [
                      Expanded(
                        child: Row(children: [
                          Expanded(child: _ro('YER HIZI', '${u.speed.toStringAsFixed(1)} m/s')),
                          gap(6),
                          Expanded(child: _ro('DİKEY HIZ', '${u.vspeed >= 0 ? '+' : '−'}${u.vspeed.abs().toStringAsFixed(1)} m/s')),
                        ]),
                      ),
                      gap(6),
                      Expanded(
                        child: Row(children: [
                          Expanded(child: _ro('İRTİFA', '${u.alt.toStringAsFixed(1)} m')),
                          gap(6),
                          Expanded(child: _ro('BATARYA', '${u.pct}% · ${u.bat.toStringAsFixed(1)}V', color: u.pctColor)),
                        ]),
                      ),
                      gap(6),
                      Expanded(
                        child: Row(children: [
                          Expanded(child: _ro('ROLL', '${u.roll >= 0 ? '+' : '−'}${u.roll.abs().toStringAsFixed(1)}°')),
                          gap(6),
                          Expanded(child: _ro('PITCH', '${u.pitch >= 0 ? '+' : '−'}${u.pitch.abs().toStringAsFixed(1)}°')),
                        ]),
                      ),
                      gap(6),
                      Expanded(
                        child: Row(children: [
                          Expanded(child: _ro('GPS', '${u.gps} uydu')),
                          gap(6),
                          Expanded(child: _ro('HDOP', u.hdop.toStringAsFixed(1))),
                        ]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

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

  /// Görev çalışmıyorken (anlık görüntü) gösterilen örnek zaman damgaları.
  static const _demo = ['00:12:41', '00:13:05', '00:13:22', '00:13:56'];

  /// Haritanın köşesindeki küçük "Durum" kutucuğu; tıklanınca durum kaydı açılır.
  Widget _statusChip() => InkWell(
        onTap: () => setState(() => _open = !_open),
        child: Container(
          height: 28,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: rgba(0x0A1417, .88),
            border: Border.all(color: _open ? C.green : lc(0xFF3B5258)),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 7, height: 7, decoration: BoxDecoration(color: C.green, shape: BoxShape.circle)),
            gap(7),
            Text('DURUM', style: ts(10.5, color: C.mut, w: FontWeight.w600, ls: 1.1)),
            gap(7),
            Text(_phases[_phase], style: ts(11.5, w: FontWeight.w600)),
            gap(6),
            Icon(_open ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up, size: 14, color: C.mut),
          ]),
        ),
      );

  Widget _logRow(String mark, String time, String text, Color col, {bool bold = false}) => SizedBox(
        height: 25,
        child: Row(children: [
          SizedBox(width: 18, child: Text(mark, textAlign: TextAlign.center, style: ts(11, color: col))),
          gap(8),
          SizedBox(width: 58, child: Text(time, style: ts(11, color: C.label))),
          gap(4),
          Expanded(
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, color: col, w: bold ? FontWeight.w700 : FontWeight.w500)),
          ),
        ]),
      );

  /// Durum kaydı: kaydedilen durumlar zaman damgasıyla, sıradakiler soluk.
  Widget _statusLog() {
    final rows = <Widget>[];
    var recorded = 0;
    for (int i = 0; i < _phases.length; i++) {
      final done = i < _phase;
      final cur = i == _phase;
      final time = _stamps[i] ?? (i < _demo.length ? _demo[i] : '');
      if (cur) {
        recorded++;
        rows.add(_logRow('●', time, _phases[i], C.green, bold: true));
      } else if (done) {
        recorded++;
        rows.add(_logRow('✓', time, _phases[i], i == 2 ? C.blue : C.mut));
      } else {
        rows.add(_logRow('○', '', _phases[i], C.label));
      }
      if (i == 2 && _phase > 2) {
        recorded++;
        rows.add(_logRow('✓', _stamps[3] ?? '00:13:38', 'Kırmızı alan algılandı', C.red));
      }
    }
    return Container(
      width: 300,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: lc(0xFF101C1F),
        border: Border.all(color: lc(0xFF3B5258)),
        borderRadius: BorderRadius.circular(3),
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Text('DURUM KAYDI', style: ts(10.5, color: C.mut, w: FontWeight.w700, ls: 1.5)),
              const Spacer(),
              Text('$recorded kayıt', style: ts(11, color: C.label)),
            ]),
          ),
          Container(height: 1, color: lc(0xFF27393F)),
          gap(4),
          ...rows,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'SÜRÜ İHA // ANA SAYFA',
      simple: true,
      body: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 68,
              child: Panel(
                title: 'SÜRÜ KONUMU & HARİTA',
                trailing: const Tag('ETKİLEŞİMLİ · YAKINLAŞTIR / KAYDIR', fontSize: 11, height: 22),
                child: Plain(
                  child: Stack(children: [
                    Positioned.fill(
                      child: SwarmMap(
                        selected: _sel,
                        onSelect: (i) => setState(() => _sel = i),
                        qrRead: _phase >= 2,
                        zoneFound: _phase >= 3,
                      ),
                    ),
                    if (_open) Positioned(left: 12, bottom: 48, child: _statusLog()),
                    Positioned(left: 12, bottom: 12, child: _statusChip()),
                  ]),
                ),
              ),
            ),
            gap(8),
            Expanded(flex: 32, child: Plain(child: _hud())),
          ],
        ),
      ),
    );
  }
}
