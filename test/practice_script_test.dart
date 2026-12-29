/// `bash scripts.sh practice` must never reach the development data. The real
/// script runs here beside a stand-in backend, which writes down what it was
/// asked and with which settings. `curl` is a stand-in too: no server, no
/// network.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// curl's exit codes.
const nobodyListens = 7, answered = 0, noAnswerInTime = 28;

void main() {
  late Directory root;
  late String home, log, curlCodes;

  File file(String path, String content) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(content);

  setUp(() {
    root = Directory.systemTemp.createTempSync('practice');
    home = '${root.path}/home of me'; // with spaces, as a Mac allows
    Directory(home).createSync();
    log = '${root.path}/backend.log';
    curlCodes = '${root.path}/curl.codes';
    file('IslamMob-admin/scripts.sh', File('scripts.sh').readAsStringSync());
    file('IslamMob-backend/scripts.sh', r'''
echo "$1|$ISLAMMOB_ENVIRONMENT|$ISLAMMOB_DATABASE_URL|$ISLAMMOB_FILES_DIR|$ISLAMMOB_ADMIN_ORIGINS|$ISLAMMOB_PUBLIC_URL|$PORT" >> "$LOG"
[ "$1" != "$FAILS" ]
''');
    // Answers with the next code of the list, and keeps the last one.
    final curl = file('bin/curl', r'''
#!/bin/bash
echo "${@: -1}" >> "$CURL_CODES.asked"
code=$(head -n 1 "$CURL_CODES")
[ "$(wc -l < "$CURL_CODES")" -le 1 ] || { sed 1d "$CURL_CODES" > "$CURL_CODES.next"; mv "$CURL_CODES.next" "$CURL_CODES"; }
exit "$code"
''');
    Process.runSync('chmod', ['+x', curl.path]);
  });

  tearDown(() => root.deleteSync(recursive: true));

  Future<ProcessResult> practice({
    List<int> curl = const [nobodyListens],
    String fails = '',
  }) {
    File(curlCodes).writeAsStringSync(curl.map((code) => '$code\n').join());
    return Process.run(
      'bash',
      ['${root.path}/IslamMob-admin/scripts.sh', 'practice'],
      environment: {
        'HOME': home,
        'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
        'LOG': log,
        'CURL_CODES': curlCodes,
        'FAILS': fails,
        // Left over in the window from real work: none of it may get through.
        'ISLAMMOB_ENVIRONMENT': 'production',
        'ISLAMMOB_DATABASE_URL': 'postgresql://localhost/islammob_dev',
        'ISLAMMOB_FILES_DIR': '/real/files_dev',
        'ISLAMMOB_ADMIN_ORIGINS': 'https://panel.example',
        'ISLAMMOB_PUBLIC_URL': 'https://server.example',
        'PORT': '9999',
      },
    );
  }

  List<String> backendCalls() =>
      File(log).existsSync() ? File(log).readAsLinesSync() : [];

  String called(String command) =>
      '$command|development|sqlite:///$home/IslamMob-trial/trial_dev|'
      '$home/IslamMob-trial/files_dev|http://localhost:8100|'
      'http://localhost:8000|8000';

  test('makes the sign-in, then starts, both on practice data only', () async {
    final result = await practice();
    expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
    expect(backendCalls(), [called('create-admin'), called('start')]);
    expect(Directory('$home/IslamMob-trial').existsSync(), isTrue);
    expect(result.stdout, contains('PRACTICE server.'));
    // The same address the development panel talks to.
    expect(
      File('config/dev.json').readAsStringSync(),
      contains('"http://localhost:8000"'),
    );
    expect(File('$curlCodes.asked').readAsLinesSync(), [
      'http://localhost:8000/health',
      'http://localhost:8000/health',
    ]);
  });

  test('a second practice keeps the folder, for the ended sign-in', () async {
    await practice();
    final kept = File('$home/IslamMob-trial/trial_dev')
      ..writeAsStringSync('x');
    final result = await practice();
    expect(result.exitCode, 0);
    expect(kept.readAsStringSync(), 'x');
    expect(backendCalls(), hasLength(4));
  });

  for (final code in [answered, noAnswerInTime, 127]) {
    test('does nothing when port 8000 is not free (curl $code)', () async {
      final result = await practice(curl: [code]);
      expect(result.exitCode, 1);
      expect(result.stdout, contains('A server may already be running.'));
      expect(backendCalls(), isEmpty);
      expect(Directory('$home/IslamMob-trial').existsSync(), isFalse);
    });
  }

  test('does not start if a server appears while typing', () async {
    final result = await practice(curl: [nobodyListens, answered]);
    expect(result.exitCode, 1);
    expect(backendCalls(), [called('create-admin')]);
  });

  test('does not start when the sign-in was not made', () async {
    final result = await practice(fails: 'create-admin');
    expect(result.exitCode, isNot(0));
    expect(backendCalls(), [called('create-admin')]);
  });

  test('does nothing without the backend folder', () async {
    Directory('${root.path}/IslamMob-backend').deleteSync(recursive: true);
    final result = await practice();
    expect(result.exitCode, 1);
    expect(result.stdout, contains('Cannot find IslamMob-backend'));
    expect(Directory('$home/IslamMob-trial').existsSync(), isFalse);
  });
}
