import 'package:flutter/material.dart';

import 'server_check.dart';
import 'settings.dart';
import 'states.dart';

/// Shows [child] only when the settings are usable and the server says it is the
/// same environment. It sits above every page and dialog, and so does its bar.
class StartGate extends StatefulWidget {
  const StartGate({
    super.key,
    required this.settings,
    required this.problem,
    required this.server,
    required this.child,
  });

  final PanelSettings settings;

  /// Why the settings cannot be used. When set, nothing is asked or shown.
  final String? problem;

  final ServerCheck server;
  final Widget child;

  @override
  State<StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<StartGate> {
  /// Once [StartGate.child] was shown it is kept, hidden, while the server
  /// cannot be confirmed, so typed text is not lost.
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    if (widget.problem == null) widget.server.confirm(showLoading: true);
  }

  void _retry() => widget.server.confirm(showLoading: true);

  @override
  Widget build(BuildContext context) {
    final problem = widget.problem;
    if (problem != null) {
      return Scaffold(body: Notice('This panel is not set up.\n$problem'));
    }
    final environment = widget.settings.environment;
    return Column(
      children: [
        _EnvironmentBar(environment),
        Expanded(
          child: ListenableBuilder(
            listenable: widget.server,
            builder: (context, _) {
              final state = widget.server.state;
              final same = state == ServerState.same;
              _opened = _opened || same;
              return Stack(
                fit: StackFit.expand,
                children: [
                  if (_opened)
                    KeyedSubtree(
                      key: const ValueKey('panel'),
                      child: Offstage(
                        offstage: !same,
                        child: ExcludeFocus(
                          excluding: !same,
                          child: widget.child,
                        ),
                      ),
                    ),
                  if (!same)
                    KeyedSubtree(
                      key: const ValueKey('blocked'),
                      child: Scaffold(body: _blocked(state, environment)),
                    ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _blocked(ServerState state, String environment) {
    if (state == ServerState.checking) {
      return const Center(child: CircularProgressIndicator());
    }
    return Notice(
      state == ServerState.other
          ? 'Wrong server. This panel is set to $environment, '
                'but the server says ${widget.server.named}.'
          : 'Cannot confirm the $environment server. Check that it is running '
                'and allows this panel\'s address.',
      action: 'Retry',
      onAction: _retry,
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
