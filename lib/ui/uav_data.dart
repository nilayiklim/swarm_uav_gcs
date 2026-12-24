import 'package:flutter/material.dart';
import 'theme.dart';

/// Örnek (mock) İHA verisi. Canlı veri bağlanınca bu liste Zenoh'tan beslenecek.
class UavInfo {
  const UavInfo({
    required this.name,
    required this.pct,
    required this.bat,
    required this.alt,
    required this.speed,
    required this.vspeed,
    required this.heading,
    required this.roll,
    required this.pitch,
    this.gps = 11,
    this.hdop = 1.1,
    this.bad = false,
    this.tag,
    this.standby = false,
    this.airspeed = 0,
    this.armed = true,
    this.mode = 'GUIDED',
    this.lat = 40.1234567,
    this.lon = 32.5678901,
    this.homeAmsl = 938.4,
    this.remainMin = 0,
    this.rssi = -60,
    this.ping = 20,
    this.loss = 0.3,
  });

  final String name;
  final int pct;
  final double bat; // V
  final double alt; // m
  final double speed; // m/s
  final double vspeed; // m/s
  final double heading; // °
  final double roll; // °
  final double pitch; // °
  final int gps;
  final double hdop;
  final bool bad;
  final String? tag;
  final bool standby;

  final double airspeed; // m/s (hava hızı)
  final bool armed;
  final String mode; // uçuş modu (GUIDED, AUTO, RTL…)
  final double lat, lon; // konum (WGS84)
  final double homeAmsl; // kalkış noktasının deniz seviyesinden yüksekliği (m)
  final int remainMin; // tahmini kalan uçuş süresi (dk)
  final int rssi; // dBm
  final int ping; // ms
  final double loss; // paket kaybı %

  /// Deniz seviyesine göre irtifa (AMSL) = kalkış noktası + göreli irtifa.
  double get amsl => homeAmsl + alt;

  /// Haberleşmesi kötü mü (gecikme > 200 ms, kayıp > %3 ya da sinyal < -85 dBm).
  bool get linkBad => ping > 200 || loss > 3 || rssi < -85;

  /// Konum, tam hassasiyetle: "40.1234567° K, 32.5678901° D".
  String get posText => '${lat.abs().toStringAsFixed(7)}° ${lat >= 0 ? 'K' : 'G'}, ${lon.abs().toStringAsFixed(7)}° ${lon >= 0 ? 'D' : 'B'}';

  Color get pctColor => bad ? C.red : C.green;
}

const kUavs = [
  UavInfo(
    name: 'İHA-1', pct: 88, bat: 15.8, alt: 37.7, speed: 10.1, vspeed: 0.0, heading: 112, roll: -2.1, pitch: 1.4,
    airspeed: 11.4, mode: 'GUIDED', lat: 40.1234187, lon: 32.5676243, remainMin: 14, rssi: -58, ping: 18, loss: 0.4,
  ),
  UavInfo(
    name: 'İHA-2', pct: 76, bat: 15.1, alt: 37.5, speed: 10.1, vspeed: 0.1, heading: 108, roll: 1.3, pitch: 0.8,
    airspeed: 11.1, mode: 'GUIDED', lat: 40.1233512, lon: 32.5674978, remainMin: 12, rssi: -63, ping: 24, loss: 0.6,
  ),
  UavInfo(
    name: 'İHA-3',
    pct: 64,
    bat: 14.6,
    alt: 37.7,
    speed: 10.1,
    vspeed: -0.2,
    heading: 95,
    roll: -4.6,
    pitch: 2.2,
    airspeed: 10.8,
    mode: 'AUTO',
    lat: 40.1235126,
    lon: 32.5679034,
    remainMin: 9,
    rssi: -79,
    ping: 240,
    loss: 3.8,
    bad: true,
    tag: 'AYRILDI · KIRMIZI ALAN 12s',
  ),
];

/// Şeritte gösterilen yedek İHA (yalnızca bekleme durumunda, haritada yok).
const kStandbyUav = UavInfo(
  name: 'YEDEK İHA',
  pct: 100,
  bat: 16.4,
  alt: 0,
  speed: 0,
  vspeed: 0,
  heading: 0,
  roll: 0,
  pitch: 0,
  armed: false,
  mode: 'STABILIZE',
  lat: 40.1229874,
  lon: 32.5671520,
  remainMin: 22,
  rssi: -52,
  ping: 12,
  loss: 0.1,
  standby: true,
  tag: 'BEKLEMEDE',
);

/// Üst şerit listesi: aktif İHA'lar + yedek.
const List<UavInfo> kStripUavs = [...kUavs, kStandbyUav];


/// Tek İKA (insansız kara aracı) örnek verisi. Şeride yalnızca bir kez eklenebilir.
const kIka = UavInfo(
  name: 'İKA',
  pct: 92,
  bat: 24.6,
  alt: 0,
  speed: 2.4,
  vspeed: 0,
  heading: 64,
  roll: 0.4,
  pitch: -1.2,
  gps: 12,
  hdop: 0.9,
  mode: 'GUIDED',
  lat: 40.1231458,
  lon: 32.5672816,
  homeAmsl: 937.9,
  remainMin: 48,
  rssi: -66,
  ping: 31,
  loss: 0.8,
);
