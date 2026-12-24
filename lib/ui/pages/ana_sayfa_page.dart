import 'package:flutter/material.dart';
import '../app_state.dart';
import '../dock_widgets.dart';
import '../swarm_map.dart';
import '../theme.dart';
import '../uav_strip.dart';
import '../widgets.dart';

// ───────────────────────── Ana Sayfa düzen editörü ─────────────────────────
//
// CSS flex mantığı: ekran bir kutu ağacıdır. Her kutu ya bir hücre (yaprak),
// ya da iki parçaya bölünmüş bir kutudur.
//   • ROW bir hücreye bırakılırsa hücre iki SATIRA bölünür (üst / alt).
//   • COLUMN bırakılırsa iki SÜTUNA bölünür (sol / sağ).
//   • WİDGET bırakılırsa hücre o widget ile dolar.
//   • Dolu hücre, köşesindeki tutamaçtan başka hücreye sürüklenir (boşsa taşınır, doluysa yer değiştirir).
//   • İHA üstteki şeride sürüklenir (bkz. UavStrip).
// Boyutlandırma: bölme çizgileri yatay/dikey, hücrenin sağ-alt köşesi çapraz (ikisi birden).

/// Ağaç düğümü.
abstract class LNode {
  const LNode(this.id);
  final int id;
}

/// Bölünmemiş hücre. [widget] null ise boş hücre.
class LLeaf extends LNode {
  const LLeaf(super.id, [this.widget]);
  final String? widget;
}

/// İkiye bölünmüş kutu. [axis] = vertical → satırlar (üst/alt), horizontal → sütunlar (sol/sağ).
class LSplit extends LNode {
  const LSplit(super.id, this.axis, this.a, this.b, [this.ratio = .5]);
  final Axis axis;
  final LNode a;
  final LNode b;

  /// İlk parçanın payı (0..1).
  final double ratio;

  LSplit copyWith({LNode? a, LNode? b, double? ratio}) => LSplit(id, axis, a ?? this.a, b ?? this.b, ratio ?? this.ratio);
}

/// Sürükleme verileri.
const String kDragRow = 'yapi:row';
const String kDragColumn = 'yapi:column';
const String kWidgetPrefix = 'widget:';
const String kMovePrefix = 'move:';

/// Alt çubuktaki widget'lar, aranınca kolay bulunsun diye gruplu.
const List<(String, List<(String, IconData)>)> kWidgetGroups = [
  ('HARİTA & GÖRÜNÜM', [
    ('Harita', Icons.map_outlined),
    ('HUD', Icons.explore_outlined),
    ('Formasyon', Icons.change_history),
  ]),
  ('GÖREV & KONTROL', [
    ('Komutlar', Icons.touch_app_outlined),
    ('Joystick', Icons.sports_esports_outlined),
    ('QR', Icons.qr_code_2),
  ]),
  ('DURUM & BAĞLANTI', [
    ('Durum', Icons.monitor_heart_outlined),
    ('Uyarılar', Icons.warning_amber_rounded),
    ('Zenoh Yolu', Icons.alt_route),
  ]),
  ('KAYITLAR', [
    ('Terminal', Icons.terminal),
    ('Log Kayıtları', Icons.list_alt),
  ]),
];

class AnaSayfaPage extends StatefulWidget {
  const AnaSayfaPage({super.key});

  @override
  State<AnaSayfaPage> createState() => _AnaSayfaPageState();
}

class _AnaSayfaPageState extends State<AnaSayfaPage> {
  int _nextId = 1;
  late LNode _root = LLeaf(_newId());
  final List<LNode> _undo = [];
  final List<LNode> _redo = [];
  bool _locked = false;
  int _mapSel = 0;

  /// Büyütülmüş hücrenin id'si (null: normal düzen).
  int? _max;

  /// Hücre içeriklerinin anahtarları: büyütüp küçültünce widget durumu (terminal satırları vb.) korunur.
  final Map<int, GlobalKey> _keys = {};

  Widget _cellContent(LLeaf leaf) => KeyedSubtree(key: _keys.putIfAbsent(leaf.id, GlobalKey.new), child: _content(leaf.widget!));

  Widget _iconBtn(IconData icon, String tip, VoidCallback onTap, {Color? color}) => Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: const EdgeInsets.all(3), child: Icon(icon, size: 16, color: color ?? C.mut)),
        ),
      );

  /// Her bölmenin son çizimdeki boyutu (piksel), sürüklemeyi orana çevirmek için.
  final Map<int, double> _splitSize = {};

  int _newId() => _nextId++;

  // ── Ağaç işlemleri (her biri yeni ağaç döndürür, eski ağaç geri alma için saklanır) ──

  LNode _replace(LNode n, int id, LNode Function(LNode) f) {
    if (n.id == id) return f(n);
    if (n is LSplit) return n.copyWith(a: _replace(n.a, id, f), b: _replace(n.b, id, f));
    return n;
  }

  LNode _removeLeaf(LNode n, int id) {
    if (n is! LSplit) return n;
    if (n.a.id == id) return n.b;
    if (n.b.id == id) return n.a;
    return n.copyWith(a: _removeLeaf(n.a, id), b: _removeLeaf(n.b, id));
  }

  LNode? _find(LNode n, int id) {
    if (n.id == id) return n;
    if (n is LSplit) return _find(n.a, id) ?? _find(n.b, id);
    return null;
  }

  void _commit(LNode next) => setState(() {
        _undo.add(_root);
        _redo.clear();
        _root = next;
      });

  void _onDrop(LLeaf leaf, String data) {
    if (data == kDragRow || data == kDragColumn) {
      final axis = data == kDragRow ? Axis.vertical : Axis.horizontal;
      // Hücrenin içeriği ilk parçada kalır, ikinci parça boş hücre olur.
      _commit(_replace(_root, leaf.id, (old) => LSplit(_newId(), axis, old, LLeaf(_newId()))));
    } else if (data.startsWith(kWidgetPrefix)) {
      final name = data.substring(kWidgetPrefix.length);
      _commit(_replace(_root, leaf.id, (_) => LLeaf(leaf.id, name)));
    } else if (data.startsWith(kMovePrefix)) {
      final fromId = int.parse(data.substring(kMovePrefix.length));
      final from = _find(_root, fromId);
      if (from is! LLeaf || fromId == leaf.id) return;
      // Hedef boşsa taşınır, doluysa iki hücre yer değiştirir.
      var next = _replace(_root, leaf.id, (_) => LLeaf(leaf.id, from.widget));
      next = _replace(next, fromId, (_) => LLeaf(fromId, leaf.widget));
      _commit(next);
    }
  }

  void _close(LLeaf leaf) {
    if (leaf.id == _root.id) {
      if (leaf.widget != null) _commit(LLeaf(leaf.id));
      return;
    }
    // Dolu hücre önce boşaltılır; boş hücre kapanır (kardeşi yerini alır).
    _commit(leaf.widget != null ? _replace(_root, leaf.id, (_) => LLeaf(leaf.id)) : _removeLeaf(_root, leaf.id));
  }

  void _undoStep() {
    if (_undo.isEmpty) return;
    setState(() {
      _redo.add(_root);
      _root = _undo.removeLast();
    });
  }

  void _redoStep() {
    if (_redo.isEmpty) return;
    setState(() {
      _undo.add(_root);
      _root = _redo.removeLast();
    });
  }

  void _reset() {
    if (_root is LLeaf && (_root as LLeaf).widget == null) return;
    _commit(LLeaf(_newId()));
  }

  // ── Boyutlandırma ──

  /// Sayfa ekrana sığsın diye ölçeklenebilir (ScaleToFit); fare pikselini yerel piksele çevirmek için.
  double _scale = 1;

  void _resizeStart() {
    final rb = context.findRenderObject() as RenderBox?;
    if (rb != null && rb.hasSize) {
      final k = (rb.localToGlobal(const Offset(100, 0)).dx - rb.localToGlobal(Offset.zero).dx) / 100;
      _scale = k > 0 ? k : 1;
    }
    setState(() {
      _undo.add(_root);
      _redo.clear();
    });
  }

  /// [splitId] bölmesinin çizgisini [px] piksel kaydırır.
  void _resize(int? splitId, double px) {
    if (splitId == null) return;
    final s = _find(_root, splitId);
    final total = _splitSize[splitId];
    if (s is! LSplit || total == null || total <= 0) return;
    final r = (s.ratio + px / _scale / total).clamp(.08, .92).toDouble();
    _root = _replace(_root, splitId, (_) => s.copyWith(ratio: r));
  }

  // ── Çizim ──

  /// [left] / [top] / [right] / [bottom]: bu kutunun o kenarını oluşturan bölmenin id'si
  /// (köşelerden çapraz boyutlandırma için).
  Widget _node(LNode n, {int? left, int? top, int? right, int? bottom}) => n is LSplit
      ? _split(n, left: left, top: top, right: right, bottom: bottom)
      : _leaf(n as LLeaf, left: left, top: top, right: right, bottom: bottom);

  Widget _split(LSplit s, {int? left, int? top, int? right, int? bottom}) {
    const handle = 8.0;
    final rows = s.axis == Axis.vertical;
    return LayoutBuilder(builder: (context, box) {
      _splitSize[s.id] = (rows ? box.maxHeight : box.maxWidth) - handle;
      return Flex(
        direction: s.axis,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: (s.ratio * 1000).round(),
            child: _node(s.a, left: left, top: top, right: rows ? right : s.id, bottom: rows ? s.id : bottom),
          ),
          MouseRegion(
            cursor: _locked ? MouseCursor.defer : (rows ? SystemMouseCursors.resizeRow : SystemMouseCursors.resizeColumn),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: _locked ? null : (_) => _resizeStart(),
              onPanUpdate: _locked ? null : (d) => setState(() => _resize(s.id, rows ? d.delta.dy : d.delta.dx)),
              child: SizedBox(
                width: rows ? null : handle,
                height: rows ? handle : null,
                child: Center(
                  child: Container(
                    width: rows ? 40 : 2,
                    height: rows ? 2 : 40,
                    decoration: BoxDecoration(color: rgba(0x3FD97F, _locked ? .15 : .45), borderRadius: BorderRadius.circular(1)),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            flex: ((1 - s.ratio) * 1000).round(),
            child: _node(s.b, left: rows ? left : s.id, top: rows ? s.id : top, right: right, bottom: bottom),
          ),
        ],
      );
    });
  }

  Widget _leaf(LLeaf leaf, {int? left, int? top, int? right, int? bottom}) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => !_locked && !d.data.startsWith('uav:') && d.data != '$kMovePrefix${leaf.id}',
      onAcceptWithDetails: (d) => _onDrop(leaf, d.data),
      builder: (context, cand, _) {
        final hover = cand.isNotEmpty ? cand.first : null;
        return Container(
          decoration: BoxDecoration(
            color: C.panel.withValues(alpha: .55),
            border: Border.all(color: hover != null ? C.green : rgba(0x3FD97F, .35), width: hover != null ? 2 : 1),
          ),
          child: Stack(children: [
            Positioned.fill(
              child: leaf.widget == null
                  ? _empty()
                  : leaf.id == _max
                      ? const SizedBox.shrink() // içerik şu an büyütülmüş görünümde
                      : PanelHeaderInset(right: _locked ? 24 : 80, child: _cellContent(leaf)),
            ),
            if (hover != null) Positioned.fill(child: IgnorePointer(child: _preview(hover))),
            Positioned(
              right: _locked ? 4 : 18,
              top: 4,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (leaf.widget != null) _iconBtn(Icons.fullscreen, 'Büyüt', () => setState(() => _max = leaf.id), color: C.text),
                if (!_locked && leaf.widget != null) _moveHandle(leaf),
                if (!_locked && (leaf.widget != null || leaf.id != _root.id))
                  _iconBtn(Icons.close, leaf.widget != null ? 'Hücreyi boşalt' : 'Hücreyi kapat', () => _close(leaf)),
              ]),
            ),
            if (!_locked) ...[
              if (left != null || top != null) Positioned(left: 0, top: 0, child: _corner(left, top, Alignment.topLeft)),
              if (right != null || top != null) Positioned(right: 0, top: 0, child: _corner(right, top, Alignment.topRight)),
              if (left != null || bottom != null) Positioned(left: 0, bottom: 0, child: _corner(left, bottom, Alignment.bottomLeft)),
              if (right != null || bottom != null) Positioned(right: 0, bottom: 0, child: _corner(right, bottom, Alignment.bottomRight)),
            ],
          ]),
        );
      },
    );
  }

  /// Dolu hücreyi başka hücreye taşımak için tutamaç.
  Widget _moveHandle(LLeaf leaf) {
    final icon = Padding(padding: const EdgeInsets.all(3), child: Icon(Icons.open_with, size: 16, color: C.green));
    return Tooltip(
      message: 'Sürükleyip başka hücreye taşı',
      child: Draggable<String>(
        data: '$kMovePrefix${leaf.id}',
        feedback: Material(color: Colors.transparent, child: Opacity(opacity: .9, child: _chip(leaf.widget!, Icons.open_with))),
        child: MouseRegion(cursor: SystemMouseCursors.grab, child: icon),
      ),
    );
  }

  /// Sağ-alt köşe: sürükleyince sağ ve alt kenar birlikte kayar (çapraz boyutlandırma).
  /// Hücre köşesi: o köşeye değen yatay ve dikey bölme çizgilerini birlikte kaydırır (çapraz boyutlandırma).
  /// [h]: köşenin sol/sağ kenarındaki bölme, [v]: üst/alt kenarındaki bölme.
  Widget _corner(int? h, int? v, Alignment at) {
    final diag = (at == Alignment.topLeft || at == Alignment.bottomRight)
        ? SystemMouseCursors.resizeUpLeftDownRight
        : SystemMouseCursors.resizeUpRightDownLeft;
    final MouseCursor cursor = h != null && v != null ? diag : (h != null ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow);
    return Tooltip(
      message: 'Sürükleyerek boyutlandır',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => _resizeStart(),
          onPanUpdate: (d) => setState(() {
            _resize(h, d.delta.dx);
            _resize(v, d.delta.dy);
          }),
          child: SizedBox(width: 18, height: 18, child: CustomPaint(painter: _CornerPainter(C.green, at))),
        ),
      ),
    );
  }

  Widget _empty() => CustomPaint(
        painter: _CellGridPainter(rgba(0x3FD97F, .08)),
        child: Center(child: Icon(Icons.add, size: 30, color: C.green)),
      );

  /// Bırakmadan önce sonucun nasıl olacağını gösterir.
  Widget _preview(String data) {
    final tint = rgba(0x3FD97F, .10);
    final line = Container(color: C.green);
    if (data == kDragRow) {
      return Column(children: [
        Expanded(child: Container(color: tint)),
        SizedBox(height: 2, child: line),
        Expanded(child: Container(color: tint)),
      ]);
    }
    if (data == kDragColumn) {
      return Row(children: [
        Expanded(child: Container(color: tint)),
        SizedBox(width: 2, child: line),
        Expanded(child: Container(color: tint)),
      ]);
    }
    return Container(color: tint);
  }

  Widget _content(String name) {
    if (name == 'Harita') {
      return Panel(
        title: 'HARİTA',
        child: Plain(
          child: SwarmMap(selected: _mapSel, onSelect: (i) => setState(() => _mapSel = i), qrRead: false, zoneFound: false),
        ),
      );
    }
    return dockWidget(name) ??
        Panel(
          title: name.toUpperCase(),
          child: Center(child: Text('$name widget\'ı buraya gelecek', style: ts(12, color: C.mut))),
        );
  }

  // ── Alt araç çubuğu ──

  Widget _chip(String label, IconData icon, {Widget? iconWidget}) => Container(
        constraints: const BoxConstraints(minWidth: 48),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
        decoration: BoxDecoration(
          color: C.card,
          border: Border.all(color: rgba(0x3FD97F, .45)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          iconWidget ?? Icon(icon, size: 17, color: C.green),
          const SizedBox(height: 2),
          Text(label, style: ts(10, color: C.text, w: FontWeight.w600)),
        ]),
      );

  Widget _draggable(String data, String label, IconData icon,
      {String? tip, bool enabled = true, String? disabledTip, Widget? iconWidget}) {
    final chip = _chip(label, icon, iconWidget: iconWidget);
    if (_locked) return Opacity(opacity: .4, child: chip);
    if (!enabled) return Tooltip(message: disabledTip ?? '', child: Opacity(opacity: .35, child: chip));
    return Tooltip(
      message: tip ?? '$label: bir hücreye sürükle',
      waitDuration: const Duration(milliseconds: 500),
      child: Draggable<String>(
        data: data,
        feedback: Material(color: Colors.transparent, child: Opacity(opacity: .9, child: chip)),
        childWhenDragging: Opacity(opacity: .4, child: chip),
        child: MouseRegion(cursor: SystemMouseCursors.grab, child: chip),
      ),
    );
  }

  /// Başlıklı, çerçeveli öğe grubu.
  Widget _group(String title, List<Widget> items) => Container(
        margin: const EdgeInsets.only(right: 6),
        padding: const EdgeInsets.fromLTRB(5, 4, 5, 6),
        decoration: BoxDecoration(border: Border.all(color: C.panelLine), borderRadius: BorderRadius.circular(4)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: ts(9, color: C.label, w: FontWeight.w700, ls: 1)),
          const SizedBox(height: 4),
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (int k = 0; k < items.length; k++) ...[if (k > 0) const SizedBox(width: 3), items[k]],
          ]),
        ]),
      );

  /// Sıkıştırma seçimi (H.264 / H.265): tıklanınca seçilir.
  /// Tıklanınca o biçim seçilir; bir hücreye sürüklenince Sıkıştırma paneli açılır.
  Widget _codecChip(VideoCodec c, bool on) {
    final chip = _codecChipBody(c, on);
    if (_locked) return chip;
    return Draggable<String>(
      data: '${kWidgetPrefix}Sıkıştırma',
      feedback: Material(color: Colors.transparent, child: Opacity(opacity: .9, child: _chip('Sıkıştırma', Icons.video_settings_outlined))),
      childWhenDragging: Opacity(opacity: .4, child: chip),
      child: chip,
    );
  }

  Widget _codecChipBody(VideoCodec c, bool on) => Tooltip(
        message: c == VideoCodec.h264
            ? 'H.264 (AVC): yaygın, düşük işlem yükü · ${c.bitrate}\nTıkla: seç · Sürükle: hücreye Sıkıştırma paneli'
            : 'H.265 (HEVC): aynı kalitede ~%40 daha az bant genişliği · ${c.bitrate}\nTıkla: seç · Sürükle: hücreye Sıkıştırma paneli',
        child: InkWell(
          onTap: () => videoCodec.value = c,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            constraints: const BoxConstraints(minWidth: 48),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
            decoration: BoxDecoration(
              color: on ? rgba(0x3FD97F, .2) : C.card,
              border: Border.all(color: on ? C.green : C.panelLine, width: on ? 1.5 : 1),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, size: 17, color: on ? C.green : C.mut),
              const SizedBox(height: 2),
              Text(c.label, style: ts(10, color: on ? C.green : C.text, w: FontWeight.w700)),
            ]),
          ),
        ),
      );

  Widget _toolBtn(IconData icon, String tip, VoidCallback? onTap, {bool on = false}) => Tooltip(
        message: tip,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 18, color: onTap == null ? C.mut.withValues(alpha: .4) : (on ? C.amber : C.mut2)),
          ),
        ),
      );

  Widget _toolbar() => Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(color: C.panel, border: Border(top: BorderSide(color: C.panelLine))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _group('YAPI', [
                  _draggable(kDragRow, 'Row', Icons.table_rows_outlined, tip: 'Row: bırakılan hücreyi üst / alt ikiye böler'),
                  _draggable(kDragColumn, 'Column', Icons.view_column_outlined, tip: 'Column: bırakılan hücreyi sol / sağ ikiye böler'),
                ]),
                _group('ARAÇLAR', [
                  _draggable(kDragUav, 'İHA', Icons.flight, iconWidget: DroneIcon(size: 18, color: C.green), tip: 'İHA: üstteki şeride sürükle, sonra Savaşan / Sürü seç'),
                  ValueListenableBuilder<List<StripSlot?>>(
                    valueListenable: stripSlots,
                    builder: (context, _, _) => _draggable(
                      kDragIka,
                      'İKA',
                      Icons.local_shipping_outlined,
                      iconWidget: TankIcon(size: 18, color: C.green),
                      tip: 'İKA (kara aracı): üstteki şeride sürükle. Tek İKA vardır.',
                      enabled: !ikaPlaced,
                      disabledTip: 'İKA zaten şeritte (tek İKA var)',
                    ),
                  ),
                ]),
                for (final (title, items) in kWidgetGroups)
                  _group(title, [for (final (name, icon) in items) _draggable('$kWidgetPrefix$name', name, icon)]),
              ]),
            ),
          ),
          const SizedBox(width: 6),
          // Kamera yayınının sıkıştırması; Kamera sayfasındaki seçimle aynı değer (videoCodec).
          ValueListenableBuilder<VideoCodec>(
            valueListenable: videoCodec,
            builder: (context, codec, _) => _group('SIKIŞTIRMA', [
              for (final c in VideoCodec.values) _codecChip(c, codec == c),
            ]),
          ),
          _group('DÜZEN', [
            _toolBtn(Icons.undo, 'Geri al', _undo.isEmpty || _locked ? null : _undoStep),
            _toolBtn(Icons.redo, 'Yinele', _redo.isEmpty || _locked ? null : _redoStep),
            _toolBtn(Icons.restart_alt, 'Düzeni sıfırla', _locked ? null : _reset),
            _toolBtn(_locked ? Icons.lock : Icons.lock_open, _locked ? 'Kilidi aç' : 'Düzeni kilitle', () => setState(() => _locked = !_locked), on: _locked),
          ]),
        ]),
      );

  /// Düzen; bir hücre büyütülmüşse düzen gizlenir ama kurulu kalır (diğer hücrelerin durumu sıfırlanmaz).
  Widget _layout() {
    final max = _maxView();
    return Stack(fit: StackFit.expand, children: [
      Offstage(offstage: max != null, child: TickerMode(enabled: max == null, child: _node(_root))),
      ?max,
    ]);
  }

  /// Büyütülmüş hücre: düzenin tamamını kaplar; sağ üstteki düğmeyle küçülür.
  Widget? _maxView() {
    final n = _max == null ? null : _find(_root, _max!);
    if (n is! LLeaf || n.widget == null) {
      _max = null;
      return null;
    }
    return Container(
      decoration: BoxDecoration(color: C.panel.withValues(alpha: .55), border: Border.all(color: C.green)),
      child: Stack(children: [
        Positioned.fill(child: PanelHeaderInset(right: 24, child: _cellContent(n))),
        Positioned(right: 4, top: 4, child: _iconBtn(Icons.fullscreen_exit, 'Küçült', () => setState(() => _max = null), color: C.green)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageFrame(
      title: 'SÜRÜ İHA // ANA SAYFA',
      simple: true,
      body: Column(children: [
        Expanded(child: Padding(padding: const EdgeInsets.all(8), child: _layout())),
        _toolbar(),
      ]),
    );
  }
}

class _CellGridPainter extends CustomPainter {
  _CellGridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 48) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
    for (double y = 0; y < s.height; y += 48) {
      c.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant _CellGridPainter old) => old.color != color;
}

/// Sağ-alt köşedeki üçgen tutamaç.
class _CornerPainter extends CustomPainter {
  _CornerPainter(this.color, this.at);
  final Color color;
  final Alignment at;

  @override
  void paint(Canvas c, Size s) {
    // Köşeye dayalı küçük üçgen (yönü köşeye göre).
    final x = at.x > 0 ? s.width : 0.0;
    final y = at.y > 0 ? s.height : 0.0;
    final dx = at.x > 0 ? -(s.width - 4) : s.width - 4;
    final dy = at.y > 0 ? -(s.height - 4) : s.height - 4;
    final path = Path()
      ..moveTo(x, y)
      ..lineTo(x + dx, y)
      ..lineTo(x, y + dy)
      ..close();
    c.drawPath(path, Paint()..color = color.withValues(alpha: .75));
  }

  @override
  bool shouldRepaint(covariant _CornerPainter old) => old.color != color || old.at != at;
}
