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

/// Something to know before using a page, set apart from what can be changed.
class InfoNote extends StatelessWidget {
  const InfoNote(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: colors.secondaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, color: colors.onSecondaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: colors.onSecondaryContainer),
            ),
          ),
        ],
      ),
    );
  }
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

/// Tells the pages how often the admin has signed in, so that one that could
/// not load because the sign-in had ended loads again by itself.
class SignIns extends InheritedWidget {
  const SignIns(this.count, {super.key, required super.child});

  final int count;

  @override
  bool updateShouldNotify(SignIns old) => count != old.count;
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
  late Future<T> _data = _load();
  int? _signIns;

  /// The last load failed because the sign-in had ended.
  bool _signedOut = false;

  Future<T> _load() async {
    _signedOut = false;
    try {
      return await widget.load();
    } on ApiError catch (error) {
      _signedOut = error.status == 401;
      rethrow;
    }
  }

  // The page listens only when it is drawn again, and a server that is off can
  // fail before that. `ignore` keeps that from counting as an error nobody
  // caught; the page still gets it.
  void _reload() => setState(() {
    _data = _load()..ignore();
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final signIns = context
        .dependOnInheritedWidgetOfExactType<SignIns>()
        ?.count;
    if (signIns != _signIns && _signedOut) _data = _load();
    _signIns = signIns;
  }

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
