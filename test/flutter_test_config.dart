import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();

  final plex = FontLoader('Plex')
    ..addFont(_loadFont('assets/fonts/IBMPlexSansArabic-Regular.ttf'))
    ..addFont(_loadFont('assets/fonts/IBMPlexSansArabic-Medium.ttf'))
    ..addFont(_loadFont('assets/fonts/IBMPlexSansArabic-SemiBold.ttf'));
  await plex.load();

  final kalam = FontLoader('Kalam')
    ..addFont(_loadFont('assets/fonts/Kalam-Bold.ttf'));
  await kalam.load();

  await testMain();
}

Future<ByteData> _loadFont(String path) async {
  final file = File(path);
  if (file.existsSync()) {
    return ByteData.sublistView(file.readAsBytesSync());
  }
  return rootBundle.load(path);
}
