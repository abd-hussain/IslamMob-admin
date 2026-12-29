import 'package:flutter/material.dart';

import 'api.dart';
import 'quran_parts.dart';
import 'states.dart';

/// For the title bar of every page a signed-in admin sees. Inside a
/// [LeaveGuard], it keeps the guard's rules: it asks before typed input is
/// dropped, and waits while the page saves.
class SignOutButton extends StatefulWidget {
  const SignOutButton(this.api, {super.key});

  final Api api;

  @override
  State<SignOutButton> createState() => _SignOutButtonState();
}

class _SignOutButtonState extends State<SignOutButton> {
  bool _leaving = false;

  LeaveGuard? get _guard =>
      context.findAncestorWidgetOfExactType<LeaveGuard>();

  Future<void> _signOut() async {
    setState(() => _leaving = true);
    final guard = _guard;
    final leave =
        guard == null ||
        !guard.dirty ||
        await askToConfirm(
          context,
          where: guard.where,
          lines: [
            guard.warning ??
                'Sign out without saving? What you typed here is lost.',
          ],
          yes: 'Sign out',
          no: 'Stay',
        );
    if (leave) await widget.api.signOut();
    if (mounted) setState(() => _leaving = false);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 12),
    child: TextButton.icon(
      onPressed: _leaving || (_guard?.busy ?? false) ? null : _signOut,
      icon: const Icon(Icons.logout),
      label: const Text('Sign out'),
    ),
  );
}

/// Shows [child] to a signed-in admin only. When a sign-in ends, [child] stays
/// as it was, out of sight, under the sign-in page. A sign-out removes it.
class SignInGate extends StatelessWidget {
  const SignInGate({super.key, required this.api, required this.child});

  final Api api;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: api,
      builder: (context, _) {
        final covered = api.session != Session.signedIn;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (api.session != Session.signedOut)
              KeyedSubtree(
                key: const ValueKey('pages'),
                child: Offstage(
                  offstage: covered,
                  child: ExcludeFocus(
                    excluding: covered,
                    child: SignIns(api.signIns, child: child),
                  ),
                ),
              ),
            if (covered)
              _OwnOverlay(key: const ValueKey('sign-in'), child: _SignIn(api)),
          ],
        );
      },
    );
  }
}

/// Text fields need an overlay, and this page is above the app's navigator.
class _OwnOverlay extends StatefulWidget {
  const _OwnOverlay({super.key, required this.child});

  final Widget child;

  @override
  State<_OwnOverlay> createState() => _OwnOverlayState();
}

class _OwnOverlayState extends State<_OwnOverlay> {
  late final OverlayEntry _entry = OverlayEntry(builder: (_) => widget.child);

  @override
  void dispose() {
    _entry
      ..remove()
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

class _SignIn extends StatefulWidget {
  const _SignIn(this.api);

  final Api api;

  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // One try at a time: the server blocks sign-in after five wrong ones.
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Type your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.api.signIn(_email.text, _password.text);
    } on ApiError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ended = widget.api.session == Session.ended;
    final message = ended
        ? 'Your sign-in ended. Sign in again. What you typed is kept.'
        : widget.api.notice;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'IslamMob Admin',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (message != null) ...[
                    const SizedBox(height: 16),
                    Text(message, textAlign: TextAlign.center),
                  ],
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('email'),
                    controller: _email,
                    autofocus: true,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.username],
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('password'),
                    controller: _password,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    autofillHints: const [AutofillHints.password],
                    onSubmitted: (_) => _submit(),
                    decoration: const InputDecoration(labelText: 'Password'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: Text(_busy ? 'Signing in…' : 'Sign in'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
