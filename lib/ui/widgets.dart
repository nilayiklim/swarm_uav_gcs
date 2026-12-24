import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'app_state.dart';
import 'painters.dart';
import 'theme.dart';
import 'uav_strip.dart';

// ───────────────────────── Panel ─────────────────────────

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 12, 14, 12),
    this.expand = true,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (title != null)
          PanelTitle(
            title!,
            trailing: trailing == null
                ? null
                : Padding(padding: EdgeInsets.only(right: PanelHeaderInset.of(context)), child: trailing),
          ),
        if (expand) Expanded(child: child) else child,
      ],
    );
    if (isLight) {
      // Açık tema: düz beyaz yüzey, ince çerçeve, yumuşak gölge; köşe işareti yok.
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: L.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: L.line),
          boxShadow: L.shadow,
        ),
        child: body,
      );
    }
    return CustomPaint(
      foregroundPainter: _BracketPainter(),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          border: Border.all(color: D.panelLine),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF183137), Color(0xFF132529), Color(0xFF12232A)],
            stops: [0, .06, 1],
          ),
          boxShadow: const [
            BoxShadow(color: Color(0x59000000), blurRadius: 22, offset: Offset(0, 8)),
          ],
        ),
        child: body,
      ),
    );
  }
}

/// Panel başlığının sağındaki öğeleri (trailing) bu kadar sola iter; Ana Sayfa düzen editöründe
/// hücrenin taşıma / kapatma düğmeleri başlık etiketlerinin üstüne binmesin diye kullanılır.
class PanelHeaderInset extends InheritedWidget {
  const PanelHeaderInset({super.key, required this.right, required super.child});
  final double right;

  static double of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PanelHeaderInset>()?.right ?? 0;

  @override
  bool updateShouldNotify(PanelHeaderInset old) => old.right != right;
}

class _BracketPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = C.green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    const l = 10.0;
    c.drawPath(Path()..moveTo(0, l)..lineTo(0, 0)..lineTo(l, 0), p);
    c.drawPath(
        Path()
          ..moveTo(s.width - l, s.height)
          ..lineTo(s.width, s.height)
          ..lineTo(s.width, s.height - l),
        p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PanelTitle extends StatelessWidget {
  const PanelTitle(this.text, {super.key, this.trailing, this.topGap = 0});
  final String text;
  final Widget? trailing;
  final double topGap;

  @override
  Widget build(BuildContext context) {
    final light = isLight;
    return Padding(
      padding: EdgeInsets.only(top: topGap, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, box) => Row(
            children: [
              Container(
                width: light ? 3 : 2,
                height: light ? 13 : 12,
                decoration: BoxDecoration(
                  color: light ? L.gr : D.green,
                  borderRadius: light ? BorderRadius.circular(2) : null,
                  boxShadow: light ? null : const [BoxShadow(color: Color(0x993FD97F), blurRadius: 8)],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ts(11.5,
                      color: light ? const Color(0xFF1C3A45) : const Color(0xFFB4C8CD),
                      w: light ? FontWeight.w700 : FontWeight.w600,
                      ls: light ? 2.2 : 2),
                ),
              ),
              // Dar alanda başlığın sağındaki öğeler taşmasın: sığmazsa küçültülür.
              if (trailing != null)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .75),
                  child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerRight, child: trailing),
                ),
            ],
          )),
          const SizedBox(height: 10),
          Container(
            height: 1,
            decoration: light
                ? const BoxDecoration(color: L.line2)
                : const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xB33FD97F), Color(0xFF2A4046), Color(0x332A4046)],
                      stops: [0, .22, 1],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Tag / Dot ─────────────────────────

enum TagKind { normal, on, amber, red }

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.kind = TagKind.normal, this.height = 24, this.fontSize = 11.5, this.ls = .8, this.centered = false, this.dark = false});
  final String text;
  final TagKind kind;
  final double height;
  final double fontSize;
  final double ls;
  final bool centered;

  /// true: açık temada bile koyu görünüm (terminal başlığı gibi koyu alanlarda).
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final light = isLight && !dark;
    Color border;
    Color fg;
    BoxDecoration deco;
    if (light) {
      Color bg;
      switch (kind) {
        case TagKind.on:
          bg = L.grBg;
          border = L.grLine;
          fg = L.grText;
          break;
        case TagKind.amber:
          bg = L.amBg;
          border = L.amLine;
          fg = L.amText;
          break;
        case TagKind.red:
          bg = L.redBg;
          border = L.redLine;
          fg = L.redText;
          break;
        case TagKind.normal:
          bg = const Color(0xFFE0E7EB);
          border = const Color(0xFFC3CCD2);
          fg = L.ink2;
          break;
      }
      deco = BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4), border: Border.all(color: border));
    } else {
      List<Color> grad;
      switch (kind) {
        case TagKind.on:
          border = const Color(0xFF2E9060);
          grad = const [Color(0xFF17402F), Color(0xFF102A20)];
          fg = D.green;
          break;
        case TagKind.amber:
          border = const Color(0xFF9A7220);
          grad = const [Color(0xFF3A2D10), Color(0xFF2A200B)];
          fg = D.amber;
          break;
        case TagKind.red:
          border = const Color(0xFFF0443E);
          grad = const [Color(0xFF3A1517), Color(0xFF2A1013)];
          fg = const Color(0xFFFF6B66);
          break;
        case TagKind.normal:
          border = const Color(0xFF33505A);
          grad = const [Color(0xFF223940), Color(0xFF18292E)];
          fg = const Color(0xFFDDE6E8);
          break;
      }
      deco = BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: border),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: grad),
      );
    }
    return Container(
      height: height,
      alignment: centered ? Alignment.center : null,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: deco,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [Text(text, maxLines: 1, style: ts(fontSize, color: fg, ls: ls))],
      ),
    );
  }
}

class Dot extends StatelessWidget {
  const Dot({super.key, this.color, this.size = 10, this.glow = true});
  final Color? color;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    final c = color ?? C.green;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c,
        shape: BoxShape.circle,
        boxShadow: glow && !isLight ? [BoxShadow(color: c, blurRadius: 6)] : null,
      ),
    );
  }
}

// ───────────────────────── Metal buton ─────────────────────────

enum BtnKind { normal, danger, dangerOutline, green, gray, redTint, accent, amber }

class MetalButton extends StatelessWidget {
  const MetalButton(
    this.label, {
    super.key,
    this.kind = BtnKind.normal,
    this.height = 48,
    this.fontSize = 12.5,
    this.ls = 1.6,
    this.hPad = 18,
    this.minWidth = 0,
    this.onTap,
  });

  final String label;
  final BtnKind kind;
  final double height;
  final double fontSize;
  final double ls;
  final double hPad;
  final double minWidth;
  final VoidCallback? onTap;

  /// Açık tema: düz yüzey + ince çerçeve; birincil düğme düz yeşil, tehlikeli düğme düz kırmızı.
  Widget _light() {
    Color bg = L.surface;
    Color border = L.btnLine;
    Color fg = const Color(0xFF1C3A45);
    List<BoxShadow> shadow = L.shadowSm;
    switch (kind) {
      case BtnKind.danger:
        bg = L.danger;
        border = L.dangerLine;
        fg = Colors.white;
        shadow = const [BoxShadow(color: Color(0x59D92D3A), blurRadius: 3, offset: Offset(0, 1))];
        break;
      case BtnKind.dangerOutline:
      case BtnKind.redTint:
        bg = L.redBg;
        border = const Color(0xFFEDA7A7);
        fg = L.redText;
        break;
      case BtnKind.green:
      case BtnKind.accent:
        bg = L.gr;
        border = L.grDark;
        fg = Colors.white;
        shadow = const [BoxShadow(color: Color(0x590B8A47), blurRadius: 3, offset: Offset(0, 1))];
        break;
      case BtnKind.gray:
        bg = const Color(0xFFE0E7EB);
        border = const Color(0xFFC3CCD2);
        fg = L.mu;
        break;
      case BtnKind.amber:
        bg = L.amBg;
        border = L.amLine;
        fg = L.amText;
        break;
      case BtnKind.normal:
        break;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap ?? () {},
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: height,
          constraints: BoxConstraints(minWidth: minWidth),
          padding: EdgeInsets.symmetric(horizontal: hPad),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border),
            boxShadow: shadow,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: ts(fontSize, color: fg, w: FontWeight.w600, ls: ls),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (isLight) return _light();
    List<Color> grad;
    Color border;
    Color fg = D.text;
    List<BoxShadow> shadow = const [BoxShadow(color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3))];
    switch (kind) {
      case BtnKind.danger:
        grad = const [Color(0xFFF24A56), Color(0xFFC8283A), Color(0xFF9E1B2B)];
        border = const Color(0xFFFF6B73);
        fg = Colors.white;
        shadow = [const BoxShadow(color: Color(0x66E5333F), blurRadius: 18), ...shadow];
        break;
      case BtnKind.dangerOutline:
        grad = const [Color(0xFF3A1519), Color(0xFF2A0F12), Color(0xFF2A0F12)];
        border = const Color(0xFFE5333F);
        fg = const Color(0xFFFF7A75);
        break;
      case BtnKind.green:
        grad = const [Color(0xFF17513A), Color(0xFF0F3A29), Color(0xFF0F3A29)];
        border = const Color(0xFF2E9060);
        fg = const Color(0xFF5BF0A0);
        break;
      case BtnKind.gray:
        grad = const [Color(0xFF1F3036), Color(0xFF1B2A2E), Color(0xFF1B2A2E)];
        border = const Color(0xFF2B4147);
        fg = const Color(0xFF6F8388);
        break;
      case BtnKind.redTint:
        grad = const [Color(0xFF4A1C21), Color(0xFF3A1519), Color(0xFF2E1115)];
        border = const Color(0xFF7A252B);
        fg = const Color(0xFFFF8480);
        break;
      case BtnKind.amber:
        grad = const [Color(0xFF3A2D10), Color(0xFF2E230C), Color(0xFF2A200B)];
        border = const Color(0xFF8A6A22);
        fg = D.amber;
        break;
      case BtnKind.accent:
        grad = const [Color(0xFF17402F), Color(0xFF102A20), Color(0xFF102A20)];
        border = D.green;
        fg = D.green;
        break;
      case BtnKind.normal:
        grad = const [Color(0xFF26424A), Color(0xFF182B31), Color(0xFF122126)];
        border = const Color(0xFF3A5961);
        break;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap ?? () {},
        borderRadius: BorderRadius.circular(2),
        child: Container(
          height: height,
          constraints: BoxConstraints(minWidth: minWidth),
          padding: EdgeInsets.symmetric(horizontal: hPad),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(2),
            border: Border.all(color: border),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: grad,
              stops: grad.length == 3 ? const [0, .55, 1] : null,
            ),
            boxShadow: shadow,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: ts(fontSize, color: fg, w: FontWeight.w600, ls: ls),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────── Slider (tasarım) ─────────────────────────

class FakeSlider extends StatelessWidget {
  const FakeSlider(this.value, {super.key});
  final double value;

  @override
  Widget build(BuildContext context) {
    final light = isLight;
    return SizedBox(
      height: 18,
      child: LayoutBuilder(builder: (context, box) {
        final x = box.maxWidth * value;
        if (light) {
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 7,
                child: Container(height: 4, decoration: BoxDecoration(color: const Color(0xFFC3CCD1), borderRadius: BorderRadius.circular(2))),
              ),
              Positioned(
                left: 0,
                top: 7,
                width: x,
                child: Container(height: 4, decoration: BoxDecoration(color: C.blue, borderRadius: BorderRadius.circular(2))),
              ),
              Positioned(
                left: x - 9,
                top: 0,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: L.surface,
                    border: Border.all(color: const Color(0xFF9FB4BD)),
                    boxShadow: const [BoxShadow(color: Color(0x4D12303A), blurRadius: 3, offset: Offset(0, 1))],
                  ),
                ),
              ),
            ],
          );
        }
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 7,
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [rgba(0x14242A), rgba(0x2A4047)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              top: 7,
              width: x,
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(2),
                  gradient: LinearGradient(colors: [lc(0xFF2E86C0), C.blue]),
                ),
              ),
            ),
            Positioned(
              left: x - 9,
              top: 0,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: rgba(0x0A1214)),
                  gradient: RadialGradient(
                    center: const Alignment(-.3, -.4),
                    radius: .9,
                    colors: [Colors.white, rgba(0xC5D3D7), rgba(0x7C9097)],
                    stops: const [0, .45, 1],
                  ),
                  boxShadow: [BoxShadow(color: rgba(0x000000, .6), blurRadius: 6, offset: const Offset(0, 2))],
                ),
              ),
            ),
          ],
        );
      }),
    );
  }
}

// ───────────────────────── Kart / giriş kutusu ─────────────────────────

class GCard extends StatelessWidget {
  const GCard({super.key, required this.child, this.padding = const EdgeInsets.all(10), this.bad = false, this.tint});
  final Widget child;
  final EdgeInsets padding;
  final bool bad;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    if (isLight) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: bad ? const Color(0xFFE0AAAA) : L.sfLine),
          color: bad ? const Color(0xFFE7E6E8) : (tint != null ? Color.alphaBlend(tint!, L.sf) : L.sf),
        ),
        child: child,
      );
    }
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(2),
        border: Border.all(color: bad ? const Color(0xFFF0443E) : const Color(0xFF33505A)),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: bad
              ? const [Color(0xFF3A1E24), Color(0xFF25161A)]
              : tint != null
                  ? [Color.alphaBlend(tint!, const Color(0xFF203A41)), const Color(0xFF18292E)]
                  : const [Color(0xFF203A41), Color(0xFF18292E)],
        ),
        boxShadow: [
          BoxShadow(
            color: bad ? const Color(0x2EF0443E) : const Color(0x40000000),
            blurRadius: bad ? 18 : 12,
            offset: bad ? Offset.zero : const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class FieldBox extends StatelessWidget {
  const FieldBox(this.value, {super.key, this.unit, this.height = 40, this.mono = false, this.fontSize = 15});
  final String value;
  final String? unit;
  final double height;
  final bool mono;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 12),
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
      child: Row(
        children: [
          Expanded(child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(fontSize, mono: mono, ls: .6))),
          if (unit != null) Text(unit!, style: ts(12, color: C.mut2)),
        ],
      ),
    );
  }
}

// ───────────────────────── Üst şerit ─────────────────────────

class TopBar extends StatelessWidget {
  const TopBar({super.key, required this.title, this.main = false});
  final String title;

  /// true: Ana Sayfa başlığı (yalnızca başlık · ZENOH · SAAT); false: diğer sayfaların tam başlığı.
  final bool main;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: isLight
          ? const BoxDecoration(
              color: L.surface,
              border: Border(bottom: BorderSide(color: L.line)),
              boxShadow: [BoxShadow(color: Color(0x0F12303A), blurRadius: 3, offset: Offset(0, 1))],
            )
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF132227), Color(0xFF0D181C)],
              ),
              border: Border(bottom: BorderSide(color: Color(0xFF243C42))),
              boxShadow: [BoxShadow(color: Color(0x383FD97F), offset: Offset(0, 1))],
            ),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(width: 24, height: 24, child: CustomPaint(painter: DroneIconPainter(C.disarm))),
                  const SizedBox(width: 8),
                  Text(title, style: ts(14.5, color: isLight ? L.ink : D.text, w: isLight ? FontWeight.w700 : FontWeight.w600, ls: isLight ? 1.6 : 1.3)),
                  const SizedBox(width: 10),
                  // Üst şeritte durum / takım ID / mod çipleri yok.
                  if (!main) ...[
                    const Tag('SİSTEM AKTİF', kind: TagKind.on, height: 26, fontSize: 10, ls: .8),
                    const SizedBox(width: 7),
                    const Tag('YER İSTASYONU: BAĞLI', kind: TagKind.on, height: 26, fontSize: 10, ls: .8),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          if (main) ...[
            Text('ZENOH: 12ms', style: ts(14, color: C.mut)),
            const SizedBox(width: 10),
            Text.rich(TextSpan(children: [
              TextSpan(text: 'SAAT: ', style: ts(14)),
              TextSpan(text: '00:14:22', style: ts(14, w: FontWeight.w700)),
            ])),
          ] else ...[
            Text.rich(TextSpan(children: [
              TextSpan(text: 'SAAT ', style: ts(14)),
              TextSpan(text: '00:24:12', style: ts(14, w: FontWeight.w700)),
            ])),
            const SizedBox(width: 10),
            const LiveBadge(),
            const SizedBox(width: 10),
            Text('BATTERY 10%', style: ts(13)),
          ],
          const SizedBox(width: 12),
          const ThemeToggle(),
          const SizedBox(width: 10),
          const CommButton(),
        ],
      ),
    );
  }
}

// ───────────────────────── Haberleşme ─────────────────────────

/// Haberleşmedeki sorunlar (boşsa durum iyi): YKİ bağlantısı koptu mu, şeritteki araçlardan
/// gecikmesi / paket kaybı / sinyali sınırı aşan var mı (bkz. [UavInfo.linkBad]).
List<String> commIssues() {
  if (linkLost.value) return const ['YKİ bağlantısı kesildi'];
  final out = <String>[];
  for (final s in stripSlots.value.whereType<StripSlot>()) {
    final u = slotInfo(s);
    if (!u.linkBad) continue;
    final why = [
      if (u.ping > 200) 'gecikme ${u.ping} ms',
      if (u.loss > 3) 'kayıp %${u.loss.toStringAsFixed(1)}',
      if (u.rssi < -85) 'sinyal ${u.rssi} dBm',
    ];
    out.add('${u.name}: ${why.join(', ')}');
  }
  return out;
}

/// Sağ üst köşedeki wifi simgesi: yeşil = haberleşme iyi, kırmızı = sorun var.
/// Tıklanınca haberleşme panelini açar.
class CommButton extends StatelessWidget {
  const CommButton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([linkLost, stripSlots]),
      builder: (context, _) {
        final issues = commIssues();
        final ok = issues.isEmpty;
        final col = ok ? C.green : C.red;
        return Tooltip(
          message: ok ? 'Haberleşme: durum iyi' : 'Haberleşme: SORUN VAR\n${issues.join('\n')}',
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: () => _open(context),
            child: Container(
              width: 34,
              height: 30,
              decoration: BoxDecoration(
                color: col.withValues(alpha: ok ? .12 : .22),
                border: Border.all(color: col.withValues(alpha: ok ? .55 : 1), width: ok ? 1 : 1.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Icon(linkLost.value ? Icons.wifi_off : Icons.wifi, size: 18, color: col),
            ),
          ),
        );
      },
    );
  }

  void _open(BuildContext context) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black26,
      builder: (_) => const Align(
        alignment: Alignment.topRight,
        child: Padding(padding: EdgeInsets.only(top: 58, right: 10), child: _CommPanel()),
      ),
    );
  }
}

class _CommPanel extends StatelessWidget {
  const _CommPanel();

  Widget _row(String name, String sub, bool ok, String rssi, String ping, String loss) {
    final c = ok ? null : C.red;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        Icon(ok ? Icons.circle : Icons.error, size: ok ? 9 : 13, color: ok ? C.green : C.red),
        gap(ok ? 8 : 4),
        SizedBox(
          width: 120,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: ts(12.5, color: c, w: FontWeight.w700)),
            Text(sub, style: ts(10.5, color: C.mut)),
          ]),
        ),
        SizedBox(width: 62, child: Text(rssi, style: ts(12, color: c), textAlign: TextAlign.right)),
        SizedBox(width: 56, child: Text(ping, style: ts(12, color: c), textAlign: TextAlign.right)),
        SizedBox(width: 52, child: Text(loss, style: ts(12, color: c), textAlign: TextAlign.right)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: ListenableBuilder(
        listenable: Listenable.merge([linkLost, stripSlots]),
        builder: (context, _) {
          final lost = linkLost.value;
          final issues = commIssues();
          final ok = issues.isEmpty;
          final placed = stripSlots.value.whereType<StripSlot>().toList();
          return Container(
            width: 380,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: C.panel,
              border: Border.all(color: ok ? C.panelLine : C.red),
              borderRadius: BorderRadius.circular(8),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(lost ? Icons.wifi_off : Icons.wifi, size: 18, color: ok ? C.green : C.red),
                gap(8),
                Text('HABERLEŞME', style: ts(13.5, w: FontWeight.w700, ls: 1.2)),
                const Spacer(),
                Text(ok ? '● DURUM İYİ' : '◼ SORUN VAR', style: ts(11, color: ok ? C.green : C.red, w: FontWeight.w700, ls: .6)),
              ]),
              if (!ok) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: C.red.withValues(alpha: .1),
                    border: Border(left: BorderSide(color: C.red, width: 3)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final t in issues) Text(t, style: ts(11.5, color: C.red, w: FontWeight.w600)),
                  ]),
                ),
              ],
              const SizedBox(height: 10),
              Row(children: [
                const SizedBox(width: 137),
                SizedBox(width: 62, child: Text('SİNYAL', style: ts(10, color: C.mut, ls: .6), textAlign: TextAlign.right)),
                SizedBox(width: 56, child: Text('GECİKME', style: ts(10, color: C.mut, ls: .6), textAlign: TextAlign.right)),
                SizedBox(width: 52, child: Text('KAYIP', style: ts(10, color: C.mut, ls: .6), textAlign: TextAlign.right)),
              ]),
              Divider(color: C.panelLine, height: 12),
              _row('Zenoh Router', 'yer istasyonu', !lost, '—', lost ? '—' : '12 ms', lost ? '—' : '%0.1'),
              _row('YKİ Bağlantısı', 'telemetri', !lost, lost ? '—' : '-58 dBm', lost ? '—' : '18 ms', lost ? '—' : '%0.4'),
              Divider(color: C.panelLine, height: 14),
              if (placed.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text('Şeritte araç yok — üst şeride araç sürükleyin.', style: ts(12, color: C.mut)),
                )
              else
                for (final s in placed)
                  () {
                    final u = slotInfo(s);
                    return _row(
                      u.name,
                      s.isIka ? 'kara aracı' : (s.role?.label ?? 'İHA'),
                      !lost && !u.linkBad,
                      lost ? '—' : '${u.rssi} dBm',
                      lost ? '—' : '${u.ping} ms',
                      lost ? '—' : '%${u.loss.toStringAsFixed(1)}',
                    );
                  }(),
            ]),
          );
        },
      ),
    );
  }
}

/// Yarışma modunda kilitli sayfa/bölüm için bilgi paneli.
class LockedNotice extends StatelessWidget {
  const LockedNotice({super.key, required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 640,
        padding: const EdgeInsets.all(28),
        decoration: isLight
            ? BoxDecoration(
                color: L.surface,
                border: Border.all(color: L.line),
                borderRadius: BorderRadius.circular(8),
                boxShadow: L.shadow,
              )
            : BoxDecoration(
                color: const Color(0xE60A1417),
                border: Border.all(color: const Color(0xFF3B5258)),
                borderRadius: BorderRadius.circular(3),
              ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 46, color: C.amber),
            gap(14),
            Text(title, style: ts(20, w: FontWeight.w700, ls: 1.6)),
            gap(14),
            for (final l in lines) ...[
              Text(l, textAlign: TextAlign.center, style: ts(14, color: C.mut)),
              gap(6),
            ],
          ],
        ),
      ),
    );
  }
}

/// YKİ bağlantısı koptuğunda gösterilen uyarı şeridi.
class LinkLostBanner extends StatelessWidget {
  const LinkLostBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: linkLost,
      builder: (context, lost, _) {
        if (!lost) return const SizedBox.shrink();
        return Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          color: lc(0xFF3A1519),
          child: Row(children: [
            Icon(Icons.wifi_off, size: 18, color: lc(0xFFFF7A75)),
            gap(10),
            Text('YKİ BAĞLANTISI KESİLDİ — OTONOM GÖREV DEVAM EDİYOR',
                style: ts(13, color: lc(0xFFFF7A75), w: FontWeight.w700, ls: 1)),
            gap(14),
            Text('Son veriler donduruldu · kumanda kopar ise ${failsafeSec.value.toStringAsFixed(0)} sn sonra failsafe: LAND',
                style: ts(12, color: C.mut)),
          ]),
        );
      },
    );
  }
}

/// Koyu / açık tema anahtarı: iki ikonlu bölünmüş düğme (ay · güneş).
class ThemeToggle extends StatelessWidget {
  const ThemeToggle({super.key});

  Widget _b(bool on, IconData icon, String tip, VoidCallback f, bool light) => Tooltip(
        message: tip,
        child: InkWell(
          onTap: f,
          child: Container(
            width: 30,
            height: 28,
            decoration: BoxDecoration(color: on ? (light ? L.ink : const Color(0xFF1F6B47)) : Colors.transparent),
            child: Icon(icon, size: 16, color: on ? Colors.white : (light ? L.mu : D.mut)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: lightMode,
      builder: (context, light, _) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(light ? 5 : 2),
          border: Border.all(color: light ? const Color(0xFFBAC5CA) : const Color(0xFF33505A)),
          color: light ? const Color(0xFFE0E7EB) : const Color(0xFF18292E),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(light ? 4 : 2),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _b(!light, Icons.dark_mode_outlined, 'Koyu tema', () => lightMode.value = false, light),
            _b(light, Icons.light_mode_outlined, 'Açık tema', () => lightMode.value = true, light),
          ]),
        ),
      ),
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(isLight ? 3 : 2),
          color: isLight ? const Color(0xFF2BC66B) : null,
          gradient: isLight
              ? null
              : const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFF3FE883), Color(0xFF22A857)],
                ),
          boxShadow: isLight ? null : const [BoxShadow(color: Color(0x663FD97F), blurRadius: 12)],
        ),
        child: Text('LIVE', style: ts(12, color: const Color(0xFF06210F), w: FontWeight.w800, ls: 1.4)),
      );
}

class StatusRow extends StatelessWidget {
  const StatusRow({super.key});

  Widget _item(String t) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Dot(size: 5),
          const SizedBox(width: 9),
          Text(t, style: ts(10.5, color: C.label, ls: 1.6)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: isLight
          ? const BoxDecoration(
              color: L.strip,
              border: Border(bottom: BorderSide(color: L.line)),
            )
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF0E1B1F), Color(0xFF0B1518)],
              ),
              border: Border(bottom: BorderSide(color: Color(0xFF1E3237))),
            ),
      child: Row(
        children: [
          _item('BAĞLANTI ETKİN'),
          const SizedBox(width: 22),
          _item('YER İSTASYONU ONLİNE'),
          const SizedBox(width: 22),
          _item('GPS FIX 3D'),
          const SizedBox(width: 22),
          _item('UÇUŞ SÜRESİ 03:12 / 10:00 (HAKEM BİLDİRDİ)'),
          const Spacer(),
          _item('CANLI/LIVE'),
        ],
      ),
    );
  }
}

// ───────────────────────── Yan çubuk ─────────────────────────

class SideBar extends StatelessWidget {
  const SideBar({super.key, required this.index, required this.onSelect});
  final int index;
  final ValueChanged<int> onSelect;

  static const labels = [
    'ANA\nSAYFA',
    'OTONOM\nKONTROL',
    'YARI\nOTONOM',
    'VERİLER',
    'PARAMETRE',
    'KAMERA',
    'KAYNAK',
    'LOG\nKAYITLARI',
    'KOMUT\nMERKEZİ',
  ];
  static const icons = <IconData>[
    Icons.dashboard,
    Icons.hub_outlined,
    Icons.sports_esports_outlined,
    Icons.bar_chart,
    Icons.tune,
    Icons.videocam,
    Icons.receipt_long_outlined,
    Icons.list_alt,
    Icons.terminal,
  ];

  @override
  Widget build(BuildContext context) {
    final light = isLight;
    // Yan çubuk açık temada da koyu lacivert kalır (marka çapası).
    return Container(
      width: 78,
      decoration: light
          ? const BoxDecoration(color: L.navy)
          : const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF0D181C), Color(0xFF070D0F)],
              ),
              border: Border(right: BorderSide(color: Color(0xFF1F3338))),
              boxShadow: [BoxShadow(color: Color(0x0F3FD97F), offset: Offset(1, 0))],
            ),
      child: SingleChildScrollView(
        child: Column(
          children: [
            const SizedBox(height: 14),
            for (int i = 0; i < labels.length; i++) _item(i, light),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _item(int i, bool light) {
    final on = i == index;
    final Color col = light
        ? (on ? Colors.white : const Color(0xFF9DB5BD))
        : (on ? const Color(0xFF4BE88D) : const Color(0xFF7D959B));
    return InkWell(
      onTap: () => onSelect(i),
      child: Container(
        width: 78,
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        decoration: on
            ? (light
                ? const BoxDecoration(color: Color(0x1AFFFFFF))
                : const BoxDecoration(gradient: LinearGradient(colors: [Color(0x2E3FD97F), Color(0x003FD97F)], stops: [0, .9])))
            : null,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            if (on)
              Positioned(
                left: -2,
                top: -4,
                bottom: -4,
                child: Container(
                  width: light ? 3 : 2,
                  decoration: BoxDecoration(
                    color: D.green,
                    boxShadow: light ? null : const [BoxShadow(color: D.green, blurRadius: 10)],
                  ),
                ),
              ),
            SizedBox(
              width: 74,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icons[i], color: col, size: 24),
                  const SizedBox(height: 5),
                  Text(labels[i], textAlign: TextAlign.center, style: ts(9.5, color: col, w: FontWeight.w600, ls: .5, h: 1.15)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Sayfa iskeleti ─────────────────────────

class GridBg extends StatelessWidget {
  const GridBg({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => isLight ? child : CustomPaint(painter: _GridPainter(), child: child);
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = rgba(0x3FD97F, .035)
      ..strokeWidth = 1;
    for (double x = 0; x < s.width; x += 40) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
    for (double y = 0; y < s.height; y += 40) {
      c.drawLine(Offset(0, y), Offset(s.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    required this.title,
    required this.body,
    this.battery = '10%',
    this.simple = false,
    this.statusRow = false,
    this.extra,
  });
  final String title;
  final Widget body;
  final String battery;

  /// true: Ana Sayfa başlığı.
  final bool simple;

  /// Başlık altında "BAĞLANTI ETKİN · YER İSTASYONU ONLİNE…" şeridi (Yarı Otonom).
  final bool statusRow;
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TopBar(title: title, main: simple),
        const UavStrip(),
        const LinkLostBanner(),
        if (statusRow) const StatusRow(),
        Expanded(child: GridBg(child: body)),
      ],
    );
  }
}

class ScaleToFit extends StatelessWidget {
  const ScaleToFit({super.key, required this.child, this.minWidth = 1202, this.minHeight = 880});
  final Widget child;
  final double minWidth;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = math.max(box.maxWidth, minWidth);
      final h = math.max(box.maxHeight, minHeight);
      if (w == box.maxWidth && h == box.maxHeight) return child;
      return FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.topLeft,
        child: SizedBox(width: w, height: h, child: child),
      );
    });
  }
}

/// Basit yardımcılar
Widget gap(double w, [double? h]) => SizedBox(width: w, height: h ?? w);

class LogLine extends StatelessWidget {
  const LogLine(this.text, {super.key, this.color, this.size = 13.5});
  final String text;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(size, color: color ?? C.text)),
      );
}
