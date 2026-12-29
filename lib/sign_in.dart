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
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _shown = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // One try at a time: the server blocks sign-in after five wrong ones.
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Type your email and password.');
      (_email.text.trim().isEmpty ? _emailFocus : _passwordFocus)
          .requestFocus();
      return;
    }
    setState(() {
      _busy = true;
      _shown = false;
      _error = null;
    });
    try {
      await widget.api.signIn(_email.text, _password.text);
    } on ApiError catch (error) {
      if (!mounted) return;
      // A wrong password is typed again from the start, not added to.
      if (error.status == 401) _password.clear();
      setState(() => _error = error.message);
      // Enter and the button both take the cursor out of the field.
      _passwordFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showOrHide() {
    setState(() => _shown = !_shown);
    _passwordFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final environment = widget.api.settings.environment;
    final ended = widget.api.session == Session.ended;
    final message = ended
        ? 'Your sign-in ended. Sign in again. What you typed is kept.'
        : widget.api.notice;
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: CircleAvatar(
                          radius: 28,
                          backgroundColor: colors.primaryContainer,
                          foregroundColor: colors.onPrimaryContainer,
                          child: const Icon(Icons.admin_panel_settings),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'IslamMob Admin',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Sign in to the $environment server',
                        textAlign: TextAlign.center,
                        style: environment == 'production'
                            ? TextStyle(
                                color: colors.error,
                                fontWeight: FontWeight.bold,
                              )
                            : TextStyle(color: colors.onSurfaceVariant),
                      ),
                      if (message != null) ...[
                        const SizedBox(height: 16),
                        InfoNote(message),
                      ],
                      const SizedBox(height: 24),
                      TextField(
                        key: const Key('email'),
                        controller: _email,
                        focusNode: _emailFocus,
                        autofocus: true,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.username],
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Email',
                          prefixIcon: Icon(Icons.mail_outline),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        key: const Key('password'),
                        controller: _password,
                        focusNode: _passwordFocus,
                        obscureText: !_shown,
                        enableSuggestions: false,
                        autocorrect: false,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            key: const Key('show-password'),
                            tooltip: _shown
                                ? 'Hide password'
                                : 'Show password',
                            onPressed: _showOrHide,
                            icon: Icon(
                              _shown
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                          ),
                        ),
                      ),
                      if (_error case final error?) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: colors.errorContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            error,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.onErrorContainer),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                        ),
                        onPressed: _busy ? null : _submit,
                        child: Text(_busy ? 'Signing in…' : 'Sign in'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
