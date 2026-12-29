import 'package:flutter/material.dart';

import 'api.dart';

/// The direction of a text, by its first Arabic or Latin letter.
TextDirection directionOf(String text) {
  final first = RegExp(
    r'[A-Za-z\u0621-\u064A\u0671-\u06D3]',
  ).firstMatch(text)?.group(0);
  return first != null && first.codeUnitAt(0) > 0x7F
      ? TextDirection.rtl
      : TextDirection.ltr;
}

/// A message in the middle of the page, with an optional button.
class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.action, this.onAction});

  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              textDirection: directionOf(message),
            ),
            if (action != null) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Loads something and shows loading, empty, error with Retry, or the result.
class LoadView<T> extends StatefulWidget {
  const LoadView({
    super.key,
    required this.load,
    required this.builder,
    this.isEmpty,
    this.empty = 'Nothing here yet.',
  });

  final Future<T> Function() load;

  /// `reload` loads again, for example after a 409. The result is rebuilt from
  /// nothing, so keep typed text above this widget when it must stay.
  final Widget Function(BuildContext context, T data, VoidCallback reload)
  builder;

  final bool Function(T data)? isEmpty;
  final String empty;

  @override
  State<LoadView<T>> createState() => _LoadViewState<T>();
}

class _LoadViewState<T> extends State<LoadView<T>> {
  late Future<T> _data = Future.sync(widget.load);

  void _reload() => setState(() {
    _data = Future.sync(widget.load);
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _data,
      builder: (context, answer) {
        if (answer.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (answer.hasError) {
          // An ApiError says what happened. Anything else is an answer the
          // page did not expect, and its details mean nothing to the founder.
          final error = answer.error;
          return Notice(
            error is ApiError
                ? error.message
                : 'The panel cannot read the server\'s answer.',
            action: 'Retry',
            onAction: _reload,
          );
        }
        final data = answer.data as T;
        if (widget.isEmpty?.call(data) ?? false) {
          return Notice(widget.empty, action: 'Reload', onAction: _reload);
        }
        return widget.builder(context, data, _reload);
      },
    );
  }
}
