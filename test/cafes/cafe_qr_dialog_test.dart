@Tags(['widget'])
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:how_many_mobile_meeple/cafes/cafe.dart';
import 'package:how_many_mobile_meeple/cafes/cafe_qr_dialog.dart';
import 'package:how_many_mobile_meeple/components/qr_code_image.dart';

import 'cafe_fixtures.dart';

final _cafe = parseCafes(jsonEncode({'cafes': cafeRecords})).first;

void main() {
  Future<void> open(WidgetTester tester, SaveFile save) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CafeQrDialog(cafe: _cafe, save: save),
        ),
      ),
    );
  }

  testWidgets('shows the code on a small phone', (tester) async {
    await open(tester, (_, _, {required mimeType}) async {});

    expect(tester.getSize(find.byType(QrCodeImage)).width, greaterThan(200));
    expect(find.text('Share link'), findsOneWidget);
  });

  testWidgets('saves an image big enough to print', (tester) async {
    late String name;
    late Uint8List bytes;
    await open(tester, (fileName, saved, {required mimeType}) async {
      name = fileName;
      bytes = saved;
    });

    await tester.runAsync(() async {
      await tester.tap(find.text('Save image'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final frame = await (await ui.instantiateImageCodec(bytes))
          .getNextFrame();
      expect(frame.image.width, greaterThanOrEqualTo(1000));
      expect(frame.image.width, frame.image.height);
    });
    expect(name, '${_cafe.id}-qr.png');
  });

  testWidgets('says so when the image cannot be saved', (tester) async {
    await open(
      tester,
      (_, _, {required mimeType}) => Future.error(Exception('full')),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Save image'));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(find.text("Couldn't save the image."), findsOneWidget);
  });
}
