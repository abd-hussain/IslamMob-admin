import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'server_environment_stub.dart'
    if (dart.library.js_interop) 'server_environment_web.dart';
import 'settings.dart';
import 'start_gate.dart';

void main() => runApp(const AdminApp());

class AdminApp extends StatelessWidget {
  const AdminApp({
    super.key,
    this.settings = PanelSettings.fromBuild,
    this.release = kReleaseMode,
    this.serverEnvironment = fetchServerEnvironment,
  });

  final PanelSettings settings;
  final bool release;
  final Future<String> Function(Uri health) serverEnvironment;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IslamMob Admin',
      builder: (context, child) => StartGate(
        settings: settings,
        release: release,
        serverEnvironment: serverEnvironment,
        child: child!,
      ),
      home: Scaffold(
        appBar: AppBar(title: const Text('IslamMob Admin')),
        body: const Center(child: Text('Sign-in is not built yet.')),
      ),
    );
  }
}
