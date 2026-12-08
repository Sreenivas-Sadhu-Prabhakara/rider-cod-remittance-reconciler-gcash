import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `lib/domain/` holds every reconciliation rule and must run without a
/// device, and nothing in the app may reach for the network.
void main() {
  test('no file in lib/domain imports Flutter or a plugin', () {
    const banned = [
      'package:flutter/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
      'package:image_picker/',
      'package:path_provider/',
    ];
    final offences = <String>[];
    for (final f in Directory('lib/domain').listSync().whereType<File>()) {
      for (final line in f.readAsLinesSync()) {
        final t = line.trim();
        if (!t.startsWith('import ') && !t.startsWith('export ')) continue;
        for (final b in banned) {
          if (t.contains(b)) offences.add('${f.path}: $t');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in lib makes a network call', () {
    const banned = [
      'package:http/',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
    ];
    final offences = <String>[];
    for (final e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final src = e.readAsStringSync();
      for (final b in banned) {
        if (src.contains(b)) offences.add('${e.path}: $b');
      }
    }
    expect(offences, isEmpty);
  });

  test('the Android app asks for no internet permission', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest.contains('android.permission.INTERNET'), isFalse);
  });
}
