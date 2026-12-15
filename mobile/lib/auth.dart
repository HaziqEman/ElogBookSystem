import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import 'data/mobile_api.dart';

class MobileAuthGate extends StatefulWidget {
  const MobileAuthGate({
    required this.api,
    required this.authenticatedBuilder,
    this.initialSession,
    super.key,
  });

  final MobileApi api;
  final Widget Function(JsonMap student, Future<void> Function() onSignOut)
  authenticatedBuilder;
  final MobileSessionRestore? initialSession;

  @override
  State<MobileAuthGate> createState() => _MobileAuthGateState();
}

class _MobileAuthGateState extends State<MobileAuthGate> {
  JsonMap? _student;
  Object? _restoreError;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final initialSession = widget.initialSession;
    if (initialSession == null) {
      _restoreSession();
    } else {
      _student = initialSession.student;
      _restoreError = initialSession.error;
      _loading = false;
    }
  }

  Future<void> _restoreSession() async {
    if (!_loading) {
      setState(() {
        _loading = true;
        _restoreError = null;
      });
    }

    try {
      final student = await widget.api.restoreSession();
      if (!mounted) return;
      setState(() {
        _student = student;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _restoreError = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const _ConnectionLoadingScreen();
    }

    if (_restoreError != null) {
      return _ConnectionErrorScreen(
        error: _restoreError!,
        onRetry: _restoreSession,
        onSignInInstead: () => setState(() {
          _student = null;
          _restoreError = null;
        }),
      );
    }

    final student = _student;
    if (student == null) {
      return MobileSignInScreen(
        api: widget.api,
        onAuthenticated: (profile) => setState(() => _student = profile),
      );
    }

    return widget.authenticatedBuilder(student, _signOut);
  }

  Future<void> _signOut() async {
    try {
      await widget.api.logout();
    } finally {
      if (mounted) setState(() => _student = null);
    }
  }
}

class MobileSessionRestore {
  const MobileSessionRestore({this.student, this.error});

  final JsonMap? student;
  final Object? error;
}

class MobileSignInScreen extends StatefulWidget {
  const MobileSignInScreen({
    required this.api,
    required this.onAuthenticated,
    super.key,
  });

  final MobileApi api;
  final ValueChanged<JsonMap> onAuthenticated;

  @override
  State<MobileSignInScreen> createState() => _MobileSignInScreenState();
}

class _MobileSignInScreenState extends State<MobileSignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final student = await widget.api.signIn(
        email: _emailController.text,
        password: _passwordController.text,
      );
      if (mounted) widget.onAuthenticated(student);
    } on MobileApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not connect. Check your internet connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('mobile-sign-in-screen'),
      backgroundColor: const Color(0xFFF2F2F7),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(24, 22, 24, 28),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF0058BC), Color(0xFF0070EB)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.vertical(
                        bottom: Radius.circular(22),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x220058BC),
                          blurRadius: 18,
                          offset: Offset(0, 7),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Hero(
                              tag: 'elogbook_logo',
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: ShapeDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  shape: ContinuousRectangleBorder(
                                    borderRadius: BorderRadius.circular(24),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.auto_stories_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            const Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Smart eLogBook',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Universiti Teknologi MARA',
                                  style: TextStyle(
                                    color: Color(0xFFEAF2FF),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 26),
                        const Text(
                          'Better skills,\nbrighter future',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.25,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Write your daily entries, clock in, and keep your supervisors in the loop, all in one place.',
                          style: TextStyle(
                            color: Color(0xFFEAF2FF),
                            fontSize: 14,
                            height: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 430),
                        child: Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0xFFC6C6C8)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x12000000),
                                blurRadius: 16,
                                offset: Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'Sign in to your logbook',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Sign in with your eLogBook account.',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 20),
                                TextFormField(
                                  key: const Key('email-field'),
                                  controller: _emailController,
                                  keyboardType: TextInputType.emailAddress,
                                  autocorrect: false,
                                  decoration: const InputDecoration(
                                    labelText: 'Email address',
                                    prefixIcon: Icon(Icons.email_outlined),
                                    fillColor: Color(0xFFF7F7FA),
                                  ),
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Enter your email.'
                                      : null,
                                ),
                                const SizedBox(height: 12),
                                TextFormField(
                                  key: const Key('password-field'),
                                  controller: _passwordController,
                                  obscureText: _obscurePassword,
                                  onFieldSubmitted: (_) => _signIn(),
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    prefixIcon: const Icon(
                                      Icons.lock_outline_rounded,
                                    ),
                                    fillColor: const Color(0xFFF7F7FA),
                                    suffixIcon: IconButton(
                                      onPressed: () => setState(
                                        () => _obscurePassword =
                                            !_obscurePassword,
                                      ),
                                      icon: Icon(
                                        _obscurePassword
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                  validator: (value) =>
                                      value == null || value.isEmpty
                                      ? 'Enter your password.'
                                      : null,
                                ),
                                if (_error != null) ...[
                                  const SizedBox(height: 12),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFDAD6),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      _error!,
                                      style: const TextStyle(
                                        color: Color(0xFF93000A),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 18),
                                FilledButton(
                                  key: const Key('sign-in'),
                                  onPressed: _busy ? null : _signIn,
                                  style: FilledButton.styleFrom(
                                    minimumSize: const Size.fromHeight(50),
                                    backgroundColor: const Color(0xFF0058BC),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: _busy
                                      ? const SizedBox(
                                          height: 22,
                                          width: 22,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text('Sign in'),
                                ),
                                const SizedBox(height: 12),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 20),
                    child: Text(
                      'UiTM E-Logbook · Student Portal',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Color(0xFF636366), fontSize: 12),
                    ),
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

class _ConnectionLoadingScreen extends StatelessWidget {
  const _ConnectionLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: SizedBox(
          width: 90,
          height: 90,
          child: Lottie.asset(
            'assets/animations/pulse.json',
            repeat: !MediaQuery.disableAnimationsOf(context),
          ),
        ),
      ),
    );
  }
}

class _ConnectionErrorScreen extends StatelessWidget {
  const _ConnectionErrorScreen({
    required this.error,
    required this.onRetry,
    required this.onSignInInstead,
  });

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onSignInInstead;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: Color(0xFFF0476B),
                size: 42,
              ),
              const SizedBox(height: 12),
              const Text(
                'Could not restore your session',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Text('$error', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: onRetry, child: const Text('Try again')),
              TextButton(
                onPressed: onSignInInstead,
                child: const Text('Sign in again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
