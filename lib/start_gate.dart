import 'package:flutter/material.dart';

import 'settings.dart';

/// Shows [child] only when the settings are usable and the server says it is the
/// same environment. It sits above every page and dialog, and so does its bar.
class StartGate extends StatefulWidget {
  const StartGate({
    super.key,
    required this.settings,
    required this.release,
    required this.serverEnvironment,
    required this.child,
  });

  final PanelSettings settings;
  final bool release;
  final Future<String> Function(Uri health) serverEnvironment;
  final Widget child;

  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  late final String? _problem = widget.settings.problem(
    release: widget.release,
  );
  Future<String>? _server;

  @override
  void initState() {
    super.initState();
    if (_problem == null) _server = _ask();
  }

  Future<String> _ask() => Future.sync(
    () => widget.serverEnvironment(widget.settings.healthUrl),
  ).timeout(const Duration(seconds: 10));

  void _retry() => setState(() {
    _server = _ask();
  });

  @override
  Widget build(BuildContext context) {
    if (_problem != null) {
      return _Blocked('This panel is not set up.\n$_problem');
    }
    final environment = widget.settings.environment;
    return FutureBuilder<String>(
      future: _server,
      builder: (context, answer) {
        if (answer.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (answer.hasError) {
          return _Blocked(
            'Cannot confirm the $environment server. Check that it is running.',
            onRetry: _retry,
          );
        }
        if (answer.data != environment) {
          return _Blocked(
            'Wrong server. This panel is set to $environment, '
            'but the server says ${answer.data}.',
            onRetry: _retry,
          );
        }
        return Column(
          children: [
            _EnvironmentBar(environment),
            Expanded(child: widget.child),
          ],
        );
      },
    );
  }
}

class _EnvironmentBar extends StatelessWidget {
  const _EnvironmentBar(this.environment);

  final String environment;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: environment == 'production'
          ? Colors.red.shade800
          : Colors.teal.shade800,
      child: SizedBox(
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            environment.toUpperCase(),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

class _Blocked extends StatelessWidget {
  const _Blocked(this.message, {this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(message, textAlign: TextAlign.center),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
