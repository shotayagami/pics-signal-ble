import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pics/domain/pics.dart';

Uint8List packet(int type, int id) {
  final data = Uint8List.fromList([
    0x58,
    1,
    type,
    id,
    0,
    0,
    0x12,
    0x34,
    0x56,
    0x78,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ]);
  if (type == 0) data.setRange(10, 24, 'UTMS_PICS0001\x00'.codeUnits);
  if (type == 1) {
    data.setRange(10, 24, [
      2,
      0x91,
      0x25,
      0x90,
      8,
      0x6c,
      0xd6,
      0xb6,
      0x22,
      4,
      0x82,
      0,
      0,
      1,
    ]);
  }
  if (type == 2) {
    data.setRange(10, 24, [
      0x63,
      0x51,
      0xff,
      0xff,
      0xff,
      0xff,
      8,
      0,
      0,
      0,
      0,
      0,
      0,
      0,
    ]);
  }
  return data;
}

void main() {
  final now = DateTime(2026, 11, 21, 23, 25);
  test('座標が一致する交差点名を取得する', () {
    final names = intersectionNames(
      'header\n北海道,札幌市,北５条通り札幌駅前交差点,よみ,所在地,43.066768,141.350582,,,\n',
    );
    expect(names['43.066768,141.350582'], '北５条通り札幌駅前交差点');
  });

  test('位置と信号状態を取り出す', () {
    final decoder = PicsDecoder();
    decoder.add(packet(1, 2), -70, now);
    final intersection = decoder.intersections['12345678']!;
    expect(intersection.latitude, 43.066768);
    expect(intersection.longitude, 141.350582);
    expect(intersection.signals, isNull);
    decoder.add(packet(2, 3), -71, now);
    expect(intersection.rssi, -71);
    expect(
      PicsIntersection.signalDescription(intersection.signals![0]),
      '青（残り値 7）',
    );
    expect(PicsIntersection.signalDescription(0x51), '赤（残り値 6）');
    expect(PicsIntersection.signalDescription(0xff), '不明');
  });

  test('別製品や不正な長さを無視する', () {
    final decoder = PicsDecoder();
    expect(decoder.add(Uint8List(3), -70, now), isFalse);
    expect(decoder.add(packet(1, 1)..[0] = 0, -70, now), isFalse);
    expect(decoder.add(packet(1, 1)..[2] = 3, -70, now), isFalse);
    expect(decoder.intersections, isEmpty);
  });

  test('受信中の交差点は GPS 優先・電波補助・ヒステリシスで選ぶ', () {
    PicsIntersection make(String id, int rssi, [double? lat, double? lon]) {
      return PicsIntersection(id)
        ..rssi = rssi
        ..latitude = lat
        ..longitude = lon;
    }

    final strong = make('A', -55);
    final weak = make('B', -80);
    // GPS なし：電波が明らかに強い方を選ぶ。
    expect(chooseIntersection([weak, strong]), 'A');
    // ヒステリシス：今 B を選んでいて、A が僅差（マージン内）なら B を維持。
    final near = make('A', -74);
    expect(chooseIntersection([near, weak], currentId: 'B'), 'B');
    // マージンを超えて強ければ切り替える。
    expect(chooseIntersection([strong, weak], currentId: 'B'), 'A');
    // 電波が拮抗するときは GPS で近い方を選ぶ（C が 0 m、D が約 111 m）。
    final c = make('C', -70, 34.600, 135.500);
    final d = make('D', -72, 34.601, 135.500);
    expect(chooseIntersection([d, c], hereLat: 34.600, hereLon: 135.500), 'C');
    // 距離の差が誤差を超えれば、電波が弱くても近い方を選び、今の選択からも切り替える。
    final farStrong = make('F', -55, 34.601, 135.500);
    final nearWeak = make('N', -85, 34.600, 135.500);
    expect(
      chooseIntersection(
        [farStrong, nearWeak],
        hereLat: 34.600,
        hereLon: 135.500,
        currentId: 'F',
      ),
      'N',
    );
    // 測位誤差が距離の差より大きいときは、電波で選ぶ。
    expect(
      chooseIntersection(
        [farStrong, nearWeak],
        hereLat: 34.600,
        hereLon: 135.500,
        hereAccuracy: 200,
      ),
      'F',
    );
  });

  test('電波強度は受信ごとに平均し、途切れたら測り直す', () {
    final now = DateTime(2026, 12, 1);
    final decoder = PicsDecoder();
    decoder.add(packet(1, 1), -60, now);
    decoder.add(packet(1, 1), -80, now.add(const Duration(seconds: 1)));
    final item = decoder.intersections.values.single;
    expect(item.rssi, -80);
    expect(item.rssiAverage, -65);
    decoder.add(packet(1, 1), -90, now.add(const Duration(seconds: 10)));
    expect(item.rssiAverage, -90);
  });
}
