import 'package:flutter/material.dart';
import 'app_state.dart';
import 'painters.dart';
import 'theme.dart';
import 'uav_data.dart';
import 'widgets.dart';

/// Alt çubuktaki "İHA" öğesinin sürükleme verisi.
const String kDragUav = 'uav:new';

/// Alt çubuktaki "İKA" öğesinin sürükleme verisi (tek İKA vardır).
const String kDragIka = 'uav:ika';

/// İHA simgesi: haritadaki ve üst çubuktaki drone (quadcopter) çiziminin aynısı.
class DroneIcon extends StatelessWidget {
  const DroneIcon({super.key, this.size = 24, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: DroneIconPainter(color ?? C.green)));
}

/// İKA simgesi: tank (Material'da tank simgesi olmadığı için elle çizilir).
class TankIcon extends StatelessWidget {
  const TankIcon({super.key, this.size = 24, this.color});
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: size, height: size, child: CustomPaint(painter: _TankPainter(color ?? IconTheme.of(context).color ?? C.green)));
}

class _TankPainter extends CustomPainter {
  _TankPainter(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 24, s.height / 24);
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    // Palet (tırtıl) ve tekerlekler
    c.drawRRect(RRect.fromLTRBR(2, 15, 22, 21.5, const Radius.circular(3.2)), stroke);
    for (final x in [6.0, 10.0, 14.0, 18.0]) {
      c.drawCircle(Offset(x, 18.25), 1.3, fill);
    }
    // Gövde
    c.drawPath(
      Path()
        ..moveTo(3.5, 14.2)
        ..lineTo(5.5, 11.2)
        ..lineTo(19, 11.2)
        ..lineTo(20.5, 14.2)
        ..close(),
      fill,
    );
    // Kule ve namlu
    c.drawRRect(RRect.fromLTRBR(7.5, 6.8, 15, 11.2, const Radius.circular(2)), fill);
    c.drawRRect(RRect.fromLTRBR(14.5, 8.2, 23, 9.6, const Radius.circular(.7)), fill);
  }

  @override
  bool shouldRepaint(covariant _TankPainter old) => old.color != color;
}

/// Yuvadaki aracın verisi (İHA ya da İKA).
UavInfo slotInfo(StripSlot s) => s.isIka ? kIka : kStripUavs[s.uav];

/// Şeritteki dolu bir yuvanın sürükleme verisi ("uav:slot:2" gibi).
const String kDragUavSlot = 'uav:slot:';

/// Tüm sayfaların başlığı altındaki İHA şeridi.
/// Yuvalar başta boştur ("ARAÇ SÜRÜKLEYİN"). Ana Sayfa'nın alt çubuğundaki "İHA" buraya sürüklenince
/// hangi İHA olduğu ve rolü (Savaşan / Sürü) seçilir; "İKA" doğrudan yerleşir (tek İKA vardır).
/// Kartın üstüne gelince ayrıntılar görünür.
class UavStrip extends StatelessWidget {
  const UavStrip({super.key});

  static const double height = 58;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([linkLost, stripSlots]),
      builder: (context, _) => Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isLight ? L.strip : const Color(0xFF0C171A),
          border: Border(bottom: BorderSide(color: isLight ? L.line : const Color(0xFF1F3338))),
        ),
        child: Row(
          children: [
            for (int i = 0; i < kStripSlotCount; i++) ...[
              if (i > 0) gap(8),
              Expanded(child: _slot(context, i)),
            ],
          ],
        ),
      ),
    );
  }

  // ── Yuva işlemleri ──

  static void _set(int i, StripSlot? s) {
    final next = List<StripSlot?>.of(stripSlots.value);
    next[i] = s;
    stripSlots.value = next;
  }

  static void _swap(int from, int to) {
    final next = List<StripSlot?>.of(stripSlots.value);
    final t = next[to];
    next[to] = next[from];
    next[from] = t;
    stripSlots.value = next;
  }

  Future<void> _onDrop(BuildContext context, int slot, String data) async {
    if (data.startsWith(kDragUavSlot)) {
      final from = int.parse(data.substring(kDragUavSlot.length));
      if (from != slot) _swap(from, slot);
      return;
    }
    if (data == kDragIka) {
      // Tek İKA: başka bir yuvadaysa oradan alınıp buraya konur.
      final next = [for (final x in stripSlots.value) (x?.isIka ?? false) ? null : x];
      next[slot] = const StripSlot.ika();
      stripSlots.value = next;
      return;
    }
    final picked = await showDialog<StripSlot>(
      context: context,
      builder: (_) => _UavPickDialog(current: stripSlots.value[slot]),
    );
    if (picked == null) return;
    // Aynı İHA başka bir yuvadaysa oradan alınır (bir İHA şeritte yalnızca bir kez görünür).
    final next = List<StripSlot?>.of(stripSlots.value);
    for (int k = 0; k < next.length; k++) {
      if (k != slot && next[k]?.uav == picked.uav) next[k] = null;
    }
    next[slot] = picked;
    stripSlots.value = next;
  }

  // ── Çizim ──

  Widget _slot(BuildContext context, int i) {
    final s = stripSlots.value[i];
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) =>
          d.data == kDragUav ||
          (d.data == kDragIka && !ikaPlaced) ||
          (d.data.startsWith(kDragUavSlot) && d.data != '$kDragUavSlot$i'),
      onAcceptWithDetails: (d) => _onDrop(context, i, d.data),
      builder: (context, cand, _) {
        final hover = cand.isNotEmpty;
        if (s == null) return _empty(hover);
        final card = _card(i, s, hover);
        return Draggable<String>(
          data: '$kDragUavSlot$i',
          feedback: Material(color: Colors.transparent, child: SizedBox(width: 220, child: Opacity(opacity: .9, child: _card(i, s, false, floating: true)))),
          childWhenDragging: Opacity(opacity: .35, child: card),
          child: Tooltip(
            richMessage: _details(s),
            waitDuration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xF2101C1F), border: Border.all(color: const Color(0xFF3FD97F)), borderRadius: BorderRadius.circular(4)),
            child: MouseRegion(cursor: SystemMouseCursors.grab, child: card),
          ),
        );
      },
    );
  }

  Widget _empty(bool hover) => Container(
        height: height - 12,
        decoration: BoxDecoration(
          color: hover ? rgba(0x3FD97F, .12) : null,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: hover ? C.green : rgba(0x3FD97F, .3), width: hover ? 1.5 : 1),
        ),
        child: Center(
          child: Text('ARAÇ SÜRÜKLEYİN', style: ts(11, color: hover ? C.green : C.mut, w: FontWeight.w600, ls: 1)),
        ),
      );

  Widget _card(int i, StripSlot s, bool hover, {bool floating = false}) {
    final u = slotInfo(s);
    final roleColor = s.isIka ? C.amber : (s.role == UavRole.savasan ? C.red : C.blue);
    final roleText = s.isIka ? 'KARA ARACI' : s.role!.label;
    return Container(
      height: height - 12,
      padding: const EdgeInsets.only(left: 9, right: 2),
      decoration: BoxDecoration(
        color: isLight ? L.surface : const Color(0xFF1B3238),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: hover ? C.green : (u.bad ? C.red : rgba(0x3FD97F, .45)), width: hover ? 1.5 : 1),
      ),
      child: Row(children: [
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
            // 1. satır: ad · rol · canlı
            Row(children: [
              Text(u.name, style: ts(13.5, w: FontWeight.w700)),
              gap(7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: roleColor.withValues(alpha: .15), border: Border.all(color: roleColor), borderRadius: BorderRadius.circular(3)),
                child: Text(roleText, style: ts(9, color: roleColor, w: FontWeight.w700, ls: .6)),
              ),
              const Spacer(),
              Text(linkLost.value ? '◼ SON VERİ' : '● LIVE', style: ts(9.5, color: linkLost.value ? C.amber : C.green, w: FontWeight.w600, ls: .5)),
            ]),
            gap(3),
            // 2. satır: batarya · kalan süre · ARM · uçuş modu
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(children: [
                Icon(_batIcon(u.pct), size: 14, color: _batColor(u.pct)),
                Text('%${u.pct}', style: ts(11.5, color: _batColor(u.pct), w: FontWeight.w700)),
                Text('  ${u.bat.toStringAsFixed(1)}V · ~${u.remainMin} dk', style: ts(10.5, color: C.mut)),
                gap(8),
                Text(u.armed ? 'ARMED' : 'DISARMED', style: ts(10, color: u.armed ? C.red : C.mut, w: FontWeight.w700, ls: .4)),
                gap(6),
                Text(u.mode, style: ts(10, color: C.blue, w: FontWeight.w700, ls: .4)),
              ]),
            ),
          ]),
        ),
        if (!floating)
          Tooltip(
            message: 'Şeritten kaldır',
            child: InkWell(
              onTap: () => _set(i, null),
              child: Padding(padding: const EdgeInsets.all(4), child: Icon(Icons.close, size: 14, color: C.mut)),
            ),
          )
        else
          gap(8),
      ]),
    );
  }

  static IconData _batIcon(int p) => p >= 80
      ? Icons.battery_full
      : p >= 60
          ? Icons.battery_5_bar
          : p >= 40
              ? Icons.battery_4_bar
              : p >= 20
                  ? Icons.battery_2_bar
                  : Icons.battery_alert;

  static Color _batColor(int p) => p >= 50 ? C.green : (p >= 25 ? C.amber : C.red);

  /// Fareyle kartın üstüne gelince görünen ayrıntılar.
  InlineSpan _details(StripSlot s) {
    final u = slotInfo(s);
    TextSpan row(String k, String v, [Color? c]) => TextSpan(children: [
          TextSpan(text: '$k  ', style: ts(12, color: D.mut)),
          TextSpan(text: '$v\n', style: ts(12, color: c ?? D.text, w: FontWeight.w600)),
        ]);
    return TextSpan(children: [
      TextSpan(text: '${u.name}  ·  ${s.isIka ? 'KARA ARACI' : s.role!.label}\n', style: ts(13, color: D.green, w: FontWeight.w700, ls: .6)),
      row('Batarya kalan', '%${u.pct} · ${u.bat.toStringAsFixed(1)} V · ~${u.remainMin} dk', u.pct >= 50 ? D.green : (u.pct >= 25 ? D.amber : D.red)),
      if (!s.isIka) row('İrtifa (göreli)', '${u.alt.toStringAsFixed(1)} m'),
      row('İrtifa (deniz seviyesi)', '${u.amsl.toStringAsFixed(1)} m'),
      row('Yer hızı', '${u.speed.toStringAsFixed(1)} m/s'),
      if (!s.isIka) row('Hava hızı', '${u.airspeed.toStringAsFixed(1)} m/s'),
      row('Roll', '${u.roll.toStringAsFixed(1)}°'),
      row('Pitch', '${u.pitch.toStringAsFixed(1)}°'),
      row('Yaw', '${u.heading.toStringAsFixed(0)}°'),
      row('ARM', u.armed ? 'ARMED' : 'DISARMED', u.armed ? D.red : D.mut),
      row('Uçuş modu', u.mode, D.blue),
      row('Konum', u.posText),
      row('GPS', '${u.gps} uydu · HDOP ${u.hdop.toStringAsFixed(1)}'),
      if (u.tag != null) TextSpan(text: u.tag, style: ts(11.5, color: u.standby ? D.amber : D.red, w: FontWeight.w700)),
    ]);
  }
}

/// İHA bırakılınca açılan seçim penceresi: hangi İHA + Savaşan mı Sürü mü.
class _UavPickDialog extends StatefulWidget {
  const _UavPickDialog({this.current});
  final StripSlot? current;

  @override
  State<_UavPickDialog> createState() => _UavPickDialogState();
}

class _UavPickDialogState extends State<_UavPickDialog> {
  late int _uav = widget.current?.uav ?? _firstFree();

  int _firstFree() {
    final used = stripSlots.value.whereType<StripSlot>().map((s) => s.uav).toSet();
    for (int k = 0; k < kStripUavs.length; k++) {
      if (!used.contains(k)) return k;
    }
    return 0;
  }

  Widget _roleBtn(UavRole r, Color col, IconData icon, String sub) => Expanded(
        child: InkWell(
          onTap: () => Navigator.of(context).pop(StripSlot(_uav, r)),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(color: col.withValues(alpha: .12), border: Border.all(color: col), borderRadius: BorderRadius.circular(4)),
            child: Column(children: [
              Icon(icon, color: col, size: 26),
              gap(6),
              Text(r.label, style: ts(14, color: col, w: FontWeight.w700, ls: 1.2)),
              gap(2),
              Text(sub, style: ts(10.5, color: C.mut)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final used = stripSlots.value.whereType<StripSlot>().map((s) => s.uav).toSet();
    return Dialog(
      backgroundColor: C.panel,
      shape: RoundedRectangleBorder(side: BorderSide(color: C.green), borderRadius: BorderRadius.circular(6)),
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('İHA EKLE', style: ts(15, w: FontWeight.w700, ls: 1.2)),
            gap(14),
            Text('1. HANGİ İHA?', style: ts(10.5, color: C.label, w: FontWeight.w700, ls: 1)),
            gap(8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (int k = 0; k < kStripUavs.length; k++)
                ChoiceChip(
                  label: Text(kStripUavs[k].name + (used.contains(k) && k != widget.current?.uav ? ' (şeritte)' : '')),
                  selected: _uav == k,
                  onSelected: (_) => setState(() => _uav = k),
                ),
            ]),
            gap(18),
            Text('2. ROLÜ NE?', style: ts(10.5, color: C.label, w: FontWeight.w700, ls: 1)),
            gap(8),
            Row(children: [
              _roleBtn(UavRole.savasan, C.red, Icons.gps_fixed, 'Saldırı / müdahale'),
              gap(10),
              _roleBtn(UavRole.suru, C.blue, Icons.hub_outlined, 'Sürü formasyonunda'),
            ]),
            gap(10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Vazgeç', style: ts(12, color: C.mut))),
            ),
          ]),
        ),
      ),
    );
  }
}
