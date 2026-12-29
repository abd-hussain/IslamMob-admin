import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'fonts.dart';
import 'frame.dart';
import 'server_check.dart';
import 'settings.dart';
import 'sign_in.dart';
import 'start_gate.dart';
import 'transport.dart';
import 'transport_stub.dart'
    if (dart.library.js_interop) 'transport_web.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await loadPanelFonts(rootBundle);
  } catch (_) {
    // A font that cannot be read must not keep the panel from opening.
  }
  runApp(const AdminApp());
}

class AdminApp extends StatefulWidget {
  const AdminApp({
    super.key,
    this.settings = PanelSettings.fromBuild,
    this.release = kReleaseMode,
    this.send = sendRequest,
    this.sections = panelSections,
  });

  final PanelSettings settings;
  final bool release;
  final Send send;
  final List<PanelSection> sections;

  @override
  State<AdminApp> createState() => _AdminAppState();
}

class _AdminAppState extends State<AdminApp> {
  late final _problem = widget.settings.problem(release: widget.release);
  late final _server = ServerCheck(widget.settings, widget.send);
  late final _api = Api(
    settings: widget.settings,
    send: widget.send,
    server: _server,
  );

  @override
  void dispose() {
    _api.dispose();
    _server.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // The browser tab names the environment too.
      title: _problem == null
          ? '${widget.settings.environment.toUpperCase()} · IslamMob Admin'
          : 'IslamMob Admin',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamilyFallback: const [arabicFamily]),
      builder: (context, navigator) => StartGate(
        settings: widget.settings,
        problem: _problem,
        server: _server,
        child: SignInGate(api: _api, child: navigator!),
      ),
      home: PanelFrame(api: _api, sections: widget.sections),
    );
  }
}
