import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:apsara_wallet_mobile/shared/widgets/brand/khmer_artwork_surface.dart';

Future<void> precacheGoldenArtwork(
  WidgetTester tester,
  KhmerArtwork artwork,
) async {
  await tester.runAsync(() async {
    final context = tester.element(find.byType(MaterialApp));
    await precacheImage(AssetImage(artwork.asset), context);
  });
  await tester.pump();
}
