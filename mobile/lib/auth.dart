import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import 'data/mobile_api.dart';
import 'widgets/app_feedback_snackbar.dart';

const _authBg = Color(0xFFF3F5FA);
const _authInk = Color(0xFF141824);
const _authMute = Color(0xFF5E6575);
const _authBorder = Color(0xFFD5DCE8);
const _authPrimary = Color(0xFF1E56D9);
const _authGradient = [
  Color(0xFF1D3EB6),
  Color(0xFF2B45C9),
  Color(0xFF1A56DB),
];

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
  bool _keepSignedIn = true;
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
        keepSignedIn: _keepSignedIn,
      );
      if (mounted) widget.onAuthenticated(student);
    } on MobileApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Could not connect. Check your internet connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openRegister() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => MobileRegisterScreen(
          api: widget.api,
          onAuthenticated: (student) {
            if (Navigator.of(routeContext).canPop()) {
              Navigator.of(routeContext).pop();
            }
            widget.onAuthenticated(student);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('mobile-sign-in-screen'),
        backgroundColor: _authBg,
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: SingleChildScrollView(
            padding: EdgeInsets.only(bottom: bottomInset + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AuthHeroHeader(
                  topInset: topInset,
                  title: 'Better skills,\nbrighter future',
                  subtitle:
                      'Write your daily entries, clock in, and keep your supervisors in the loop, all in one place.',
                  bottomExtra: 22,
                ),
                Transform.translate(
                  offset: const Offset(0, -18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(22, 24, 22, 22),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFE5E9F2)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x140B1C30),
                                blurRadius: 24,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: AutofillGroup(
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    'Sign in to your logbook',
                                    style: TextStyle(
                                      fontFamily: 'Jost',
                                      color: _authInk,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Sign in with your eLogBook account.',
                                    style: TextStyle(
                                      color: _authMute,
                                      fontSize: 13.5,
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                  const _AuthFieldLabel('Email address'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    key: const Key('email-field'),
                                    controller: _emailController,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    autofillHints: const [AutofillHints.email],
                                    autocorrect: false,
                                    decoration: _authInputDecoration(
                                      hintText: 'you@example.com',
                                      prefixIcon: Icons.email_outlined,
                                    ),
                                    validator: (value) {
                                      final v = value?.trim() ?? '';
                                      if (v.isEmpty) return 'Enter your email.';
                                      if (!v.contains('@') || !v.contains('.')) {
                                        return 'Enter a valid email address.';
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                  const _AuthFieldLabel('Password'),
                                  const SizedBox(height: 6),
                                  TextFormField(
                                    key: const Key('password-field'),
                                    controller: _passwordController,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [AutofillHints.password],
                                    onFieldSubmitted: (_) => _signIn(),
                                    decoration: _authInputDecoration(
                                      hintText: 'Enter your password',
                                      prefixIcon: Icons.lock_outline_rounded,
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                          size: 20,
                                          color: _authMute,
                                        ),
                                      ),
                                    ),
                                    validator: (value) =>
                                        value == null || value.isEmpty
                                        ? 'Enter your password.'
                                        : null,
                                  ),
                                  const SizedBox(height: 10),
                                  InkWell(
                                    onTap: _busy
                                        ? null
                                        : () => setState(
                                            () =>
                                                _keepSignedIn = !_keepSignedIn,
                                          ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: Checkbox(
                                              key: const Key(
                                                'keep-signed-in-checkbox',
                                              ),
                                              value: _keepSignedIn,
                                              onChanged: _busy
                                                  ? null
                                                  : (val) => setState(
                                                      () => _keepSignedIn =
                                                          val ?? true,
                                                    ),
                                              activeColor: _authPrimary,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          const Text(
                                            'Keep me signed in',
                                            style: TextStyle(
                                              color: _authInk,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (_error != null) ...[
                                    const SizedBox(height: 12),
                                    _AuthErrorBanner(message: _error!),
                                  ],
                                  const SizedBox(height: 18),
                                  FilledButton(
                                    key: const Key('sign-in'),
                                    onPressed: _busy ? null : _signIn,
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size.fromHeight(50),
                                      backgroundColor: _authPrimary,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      textStyle: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    child: _busy
                                        ? const SizedBox(
                                            height: 22,
                                            width: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Text('Sign in'),
                                  ),
                                  const SizedBox(height: 16),
                                  Wrap(
                                    alignment: WrapAlignment.center,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      const Text(
                                        'New to the platform? ',
                                        style: TextStyle(
                                          color: _authMute,
                                          fontSize: 13,
                                        ),
                                      ),
                                      GestureDetector(
                                        key: const Key('open-register-btn'),
                                        onTap: _busy ? null : _openRegister,
                                        child: const Padding(
                                          padding: EdgeInsets.symmetric(
                                            vertical: 4,
                                            horizontal: 2,
                                          ),
                                          child: Text(
                                            'Create an account',
                                            style: TextStyle(
                                              color: _authPrimary,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(
                    'Universiti Teknologi MARA · Smart eLogBook',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _authMute, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MobileRegisterScreen extends StatefulWidget {
  const MobileRegisterScreen({
    required this.api,
    required this.onAuthenticated,
    super.key,
  });

  final MobileApi api;
  final ValueChanged<JsonMap> onAuthenticated;

  @override
  State<MobileRegisterScreen> createState() => _MobileRegisterScreenState();
}

class _MobileRegisterScreenState extends State<MobileRegisterScreen> {
  final _step1FormKey = GlobalKey<FormState>();
  final _step2FormKey = GlobalKey<FormState>();
  final _scrollController = ScrollController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  final _matricController = TextEditingController();
  final _phoneController = TextEditingController();
  final _courseController = TextEditingController();
  final _companyNameController = TextEditingController();
  final _companyAddressController = TextEditingController();
  final _companyPhoneController = TextEditingController();
  final _companyEmailController = TextEditingController();
  final _svoNameController = TextEditingController();
  final _svoPositionController = TextEditingController();
  final _svoPhoneController = TextEditingController();
  final _svoEmailController = TextEditingController();
  final _internshipWeeksController = TextEditingController(text: '14');
  DateTime? _internshipStart = DateTime.now();
  final Set<int> _workingDays = {1, 2, 3, 4, 5};

  int _wizardStep = 1;
  bool _supervisorExpanded = true;
  bool _busy = false;
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _loadingLecturers = true;
  String? _lecturersError;
  List<JsonMap> _lecturers = const [];
  int? _selectedLecturerId;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [
      _nameController,
      _emailController,
      _passwordController,
      _confirmController,
      _matricController,
      _companyNameController,
      _companyAddressController,
      _companyPhoneController,
      _companyEmailController,
    ]) {
      c.addListener(_onFormChanged);
    }
    _loadLecturers();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _matricController.dispose();
    _phoneController.dispose();
    _courseController.dispose();
    _companyNameController.dispose();
    _companyAddressController.dispose();
    _companyPhoneController.dispose();
    _companyEmailController.dispose();
    _svoNameController.dispose();
    _svoPositionController.dispose();
    _svoPhoneController.dispose();
    _svoEmailController.dispose();
    _internshipWeeksController.dispose();
    super.dispose();
  }

  void _onFormChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadLecturers() async {
    setState(() {
      _loadingLecturers = true;
      _lecturersError = null;
    });
    try {
      final list = await widget.api.fetchLecturers();
      if (!mounted) return;
      setState(() {
        _lecturers = list;
        _loadingLecturers = false;
        if (_selectedLecturerId == null && list.length == 1) {
          _selectedLecturerId = (list.first['id'] as num?)?.toInt();
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingLecturers = false;
        _lecturersError = friendlyErrorMessage(
          error,
          fallback: 'Could not load lecturers. Tap Retry.',
        );
      });
    }
  }

  int get _passwordStrength {
    final p = _passwordController.text;
    if (p.isEmpty) return 0;
    var score = 0;
    if (p.length >= 6) score++;
    if (p.length >= 8) score++;
    if (RegExp(r'[A-Za-z]').hasMatch(p) && RegExp(r'[0-9]').hasMatch(p)) {
      score++;
    }
    if (p.length >= 10 || RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score++;
    return score.clamp(1, 4);
  }

  bool get _loginStepDone {
    final nameOk = _nameController.text.trim().isNotEmpty;
    final email = _emailController.text.trim();
    final emailOk = email.contains('@') && email.contains('.');
    final pass = _passwordController.text;
    final confirm = _confirmController.text;
    return nameOk && emailOk && pass.length >= 8 && pass == confirm;
  }

  bool get _detailsStepDone {
    final matricOk = _matricController.text.trim().isNotEmpty;
    final lecturerOk =
        _selectedLecturerId != null || _lecturers.isNotEmpty;
    return matricOk && lecturerOk;
  }

  bool get _placementStepDone {
    final companyEmail = _companyEmailController.text.trim();
    return _companyNameController.text.trim().isNotEmpty &&
        _companyAddressController.text.trim().isNotEmpty &&
        _companyPhoneController.text.trim().isNotEmpty &&
        companyEmail.contains('@') &&
        companyEmail.contains('.');
  }

  void _goToStep2() {
    if (!(_step1FormKey.currentState?.validate() ?? false)) return;
    if (_lecturers.isNotEmpty && _selectedLecturerId == null) {
      setState(() => _error = 'Please assign your faculty lecturer.');
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _error = null;
      _wizardStep = 2;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _backToStep1() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _error = null;
      _wizardStep = 1;
    });
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _pickInternshipStart() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showDatePicker(
      context: context,
      initialDate: _internshipStart ?? DateTime.now(),
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked != null && mounted) {
      setState(() => _internshipStart = picked);
    }
  }

  Future<void> _submit() async {
    if (!(_step2FormKey.currentState?.validate() ?? false)) return;
    if (_lecturers.isNotEmpty && _selectedLecturerId == null) {
      setState(() {
        _wizardStep = 1;
        _error = 'Please assign your faculty lecturer.';
      });
      return;
    }

    if (_internshipStart == null) {
      setState(() => _error = 'Please select your internship start date.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final parsedWeeks = int.tryParse(
        _internshipWeeksController.text.trim(),
      );
      final formattedStart = _internshipStart == null
          ? null
          : '${_internshipStart!.year.toString().padLeft(4, '0')}-'
              '${_internshipStart!.month.toString().padLeft(2, '0')}-'
              '${_internshipStart!.day.toString().padLeft(2, '0')}';
      final sortedDays = _workingDays.toList()..sort();

      final student = await widget.api.register(
        name: _nameController.text,
        email: _emailController.text,
        password: _passwordController.text,
        passwordConfirmation: _confirmController.text,
        matricNo: _matricController.text,
        phoneNo: _phoneController.text,
        course: _courseController.text,
        lecturerId: _selectedLecturerId,
        companyName: _companyNameController.text,
        organizationAddress: _companyAddressController.text,
        companyPhone: _companyPhoneController.text,
        companyEmail: _companyEmailController.text,
        companySupervisorName: _svoNameController.text,
        companySupervisorPosition: _svoPositionController.text,
        companySupervisorPhone: _svoPhoneController.text,
        companySupervisorEmail: _svoEmailController.text,
        internshipStart: formattedStart,
        internshipWeeks: parsedWeeks,
        workingDays: sortedDays,
      );
      if (!mounted) return;
      widget.onAuthenticated(student);
    } on MobileApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error =
              'Could not complete registration. Check your connection and try again.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final completedSteps =
        1 +
        (_loginStepDone ? 1 : 0) +
        (_detailsStepDone ? 1 : 0) +
        (_placementStepDone ? 1 : 0);
    final strength = _passwordStrength;
    final strengthColor = switch (strength) {
      0 => const Color(0xFFE5E9F2),
      1 => const Color(0xFFDC2626),
      2 => const Color(0xFFF59E0B),
      3 => const Color(0xFF2563EB),
      _ => const Color(0xFF059669),
    };

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        key: const Key('mobile-register-screen'),
        backgroundColor: _authBg,
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: SingleChildScrollView(
            controller: _scrollController,
            padding: EdgeInsets.only(bottom: bottomInset + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _AuthHeroHeader(
                  topInset: topInset,
                  title: 'Your internship\nstory starts here',
                  subtitle: null,
                  onBack: () => Navigator.of(context).pop(),
                  bottomExtra: 22,
                  footerWidget: _RegisterStepProgressCard(
                    loginDone: _loginStepDone,
                    detailsDone: _detailsStepDone,
                    placementDone: _placementStepDone,
                    completedSteps: completedSteps,
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -18),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 460),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: const Color(0xFFE5E9F2)),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x140B1C30),
                                blurRadius: 24,
                                offset: Offset(0, 10),
                              ),
                            ],
                          ),
                          child: AutofillGroup(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Text(
                                  'Create your account',
                                  style: TextStyle(
                                    fontFamily: 'Jost',
                                    color: _authInk,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Set up your UiTM E-Logbook access. It only takes a minute.',
                                  style: TextStyle(
                                    color: _authMute,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                if (_wizardStep == 1)
                                  Form(
                                    key: _step1FormKey,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        const _AuthFieldLabel('Registering as'),
                                        const SizedBox(height: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEEF2FF),
                                            borderRadius:
                                                BorderRadius.circular(14),
                                            border: Border.all(
                                              color: const Color(0xFF3B5BDB),
                                              width: 1.4,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 36,
                                                height: 36,
                                                decoration: BoxDecoration(
                                                  color:
                                                      const Color(0xFF2B45C9),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: const Icon(
                                                  Icons.school_rounded,
                                                  color: Colors.white,
                                                  size: 19,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              const Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      'Student',
                                                      style: TextStyle(
                                                        color: _authInk,
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                    ),
                                                    Text(
                                                      'Write entries and clock in',
                                                      style: TextStyle(
                                                        color: _authMute,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Container(
                                                width: 22,
                                                height: 22,
                                                decoration: const BoxDecoration(
                                                  color: _authPrimary,
                                                  shape: BoxShape.circle,
                                                ),
                                                child: const Icon(
                                                  Icons.check_rounded,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        const _AuthFieldLabel('Full name'),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key('register-name'),
                                          controller: _nameController,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          textInputAction: TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.name,
                                          ],
                                          decoration: _authInputDecoration(
                                            hintText: 'e.g. Nurul Izzah Azman',
                                            prefixIcon:
                                                Icons.person_outline_rounded,
                                          ),
                                          validator: (value) =>
                                              (value == null ||
                                                  value.trim().isEmpty)
                                              ? 'Enter your full name.'
                                              : null,
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel('Email address'),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key('register-email'),
                                          controller: _emailController,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          textInputAction: TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.email,
                                          ],
                                          autocorrect: false,
                                          decoration: _authInputDecoration(
                                            hintText: 'you@example.com',
                                            prefixIcon: Icons.email_outlined,
                                          ),
                                          validator: (value) {
                                            final v = value?.trim() ?? '';
                                            if (v.isEmpty) {
                                              return 'Enter your email.';
                                            }
                                            if (!v.contains('@') ||
                                                !v.contains('.')) {
                                              return 'Enter a valid email address.';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel('Password'),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key('register-password'),
                                          controller: _passwordController,
                                          obscureText: _obscurePassword,
                                          textInputAction: TextInputAction.next,
                                          autofillHints: const [
                                            AutofillHints.newPassword,
                                          ],
                                          decoration: _authInputDecoration(
                                            hintText: 'At least 8 characters',
                                            prefixIcon:
                                                Icons.lock_outline_rounded,
                                            suffixIcon: IconButton(
                                              onPressed: () => setState(
                                                () => _obscurePassword =
                                                    !_obscurePassword,
                                              ),
                                              icon: Icon(
                                                _obscurePassword
                                                    ? Icons.visibility_outlined
                                                    : Icons
                                                          .visibility_off_outlined,
                                                size: 20,
                                                color: _authMute,
                                              ),
                                            ),
                                          ),
                                          validator: (value) =>
                                              (value == null ||
                                                  value.length < 8)
                                              ? 'Use at least 8 characters.'
                                              : null,
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            for (var i = 1; i <= 4; i++) ...[
                                              if (i > 1)
                                                const SizedBox(width: 6),
                                              Expanded(
                                                child: AnimatedContainer(
                                                  duration: const Duration(
                                                    milliseconds: 220,
                                                  ),
                                                  height: 4,
                                                  decoration: BoxDecoration(
                                                    color: i <= strength
                                                        ? strengthColor
                                                        : const Color(
                                                            0xFFE5E9F2,
                                                          ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 5),
                                        const Text(
                                          'Use 8+ characters with a mix of letters and numbers',
                                          style: TextStyle(
                                            color: _authMute,
                                            fontSize: 11.5,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel(
                                          'Confirm password',
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key(
                                            'register-password-confirm',
                                          ),
                                          controller: _confirmController,
                                          obscureText: _obscureConfirm,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText: 'Repeat your password',
                                            prefixIcon:
                                                Icons.lock_outline_rounded,
                                            suffixIcon: IconButton(
                                              onPressed: () => setState(
                                                () => _obscureConfirm =
                                                    !_obscureConfirm,
                                              ),
                                              icon: Icon(
                                                _obscureConfirm
                                                    ? Icons.visibility_outlined
                                                    : Icons
                                                          .visibility_off_outlined,
                                                size: 20,
                                                color: _authMute,
                                              ),
                                            ),
                                          ),
                                          validator: (value) {
                                            if (value == null ||
                                                value.isEmpty) {
                                              return 'Confirm your password.';
                                            }
                                            if (value !=
                                                _passwordController.text) {
                                              return 'Passwords do not match.';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 18),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Divider(
                                                color: _authBorder.withValues(
                                                  alpha: 0.85,
                                                ),
                                              ),
                                            ),
                                            const Padding(
                                              padding: EdgeInsets.symmetric(
                                                horizontal: 10,
                                              ),
                                              child: Text(
                                                'Student details',
                                                style: TextStyle(
                                                  color: _authMute,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                            Expanded(
                                              child: Divider(
                                                color: _authBorder.withValues(
                                                  alpha: 0.85,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 14),
                                        const _AuthFieldLabel('Matric number'),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key('register-matric'),
                                          controller: _matricController,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText: 'e.g. 2025110501',
                                            prefixIcon: Icons.badge_outlined,
                                          ),
                                          validator: (value) =>
                                              (value == null ||
                                                  value.trim().isEmpty)
                                              ? 'Enter your matric number.'
                                              : null,
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel('Phone number'),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key('register-phone'),
                                          controller: _phoneController,
                                          keyboardType: TextInputType.phone,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText: 'e.g. 0123456789',
                                            prefixIcon: Icons.phone_outlined,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel('Course'),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key('register-course'),
                                          controller: _courseController,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText: 'e.g. Computer Science',
                                            prefixIcon: Icons.school_outlined,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel(
                                          'Assign lecturer',
                                        ),
                                        const SizedBox(height: 6),
                                        if (_loadingLecturers)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 14,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF7F7FA),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: _authBorder,
                                              ),
                                            ),
                                            child: const Row(
                                              children: [
                                                SizedBox(
                                                  width: 16,
                                                  height: 16,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                      ),
                                                ),
                                                SizedBox(width: 10),
                                                Text(
                                                  'Loading lecturers…',
                                                  style: TextStyle(
                                                    color: _authMute,
                                                    fontSize: 13.5,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          )
                                        else if (_lecturersError != null)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFFF7ED),
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                              border: Border.all(
                                                color: const Color(0xFFF5D3A8),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                const Expanded(
                                                  child: Text(
                                                    'Could not load lecturers.',
                                                    style: TextStyle(
                                                      color: Color(0xFF9E4700),
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                                TextButton(
                                                  onPressed: _loadLecturers,
                                                  child: const Text('Retry'),
                                                ),
                                              ],
                                            ),
                                          )
                                        else
                                          DropdownButtonFormField<int>(
                                            key: const Key('register-lecturer'),
                                            initialValue: _selectedLecturerId,
                                            isExpanded: true,
                                            decoration: _authInputDecoration(
                                              hintText: 'Select a lecturer',
                                              prefixIcon: Icons
                                                  .supervisor_account_outlined,
                                            ),
                                            items: [
                                              for (final lecturer in _lecturers)
                                                if (lecturer['id'] is num)
                                                  DropdownMenuItem<int>(
                                                    value:
                                                        (lecturer['id'] as num)
                                                            .toInt(),
                                                    child: Text(
                                                      (lecturer['faculty']
                                                                      as String?)
                                                                  ?.trim()
                                                                  .isNotEmpty ==
                                                              true
                                                          ? '${lecturer['name']} · ${lecturer['faculty']}'
                                                          : '${lecturer['name'] ?? 'Lecturer'}',
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                            ],
                                            onChanged: _busy
                                                ? null
                                                : (value) => setState(
                                                    () => _selectedLecturerId =
                                                        value,
                                                  ),
                                            validator: (value) =>
                                                _lecturers.isNotEmpty &&
                                                    value == null
                                                ? 'Select your faculty lecturer.'
                                                : null,
                                          ),
                                        if (_error != null) ...[
                                          const SizedBox(height: 14),
                                          _AuthErrorBanner(message: _error!),
                                        ],
                                        const SizedBox(height: 18),
                                        FilledButton.icon(
                                          key: const Key('register-next'),
                                          onPressed: _busy ? null : _goToStep2,
                                          icon: const Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 18,
                                          ),
                                          iconAlignment: IconAlignment.end,
                                          label: const Text('Next'),
                                          style: FilledButton.styleFrom(
                                            minimumSize:
                                                const Size.fromHeight(50),
                                            backgroundColor: _authPrimary,
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(14),
                                            ),
                                            textStyle: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Form(
                                    key: _step2FormKey,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 14,
                                            vertical: 10,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEEF4FF),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            border: Border.all(
                                              color: const Color(0xFFD6E4FF),
                                            ),
                                          ),
                                          child: const Row(
                                            children: [
                                              Icon(
                                                Icons.work_outline_rounded,
                                                size: 16,
                                                color: _authPrimary,
                                              ),
                                              SizedBox(width: 8),
                                              Expanded(
                                                child: Text(
                                                  'Step 2 of 2 · Internship workplace',
                                                  style: TextStyle(
                                                    color: _authPrimary,
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        const _AuthFieldLabel(
                                          'Organisation Name',
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key(
                                            'register-company-name',
                                          ),
                                          controller: _companyNameController,
                                          textCapitalization:
                                              TextCapitalization.words,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText:
                                                'e.g. Petronas Digital Sdn Bhd',
                                            prefixIcon:
                                                Icons.location_city_outlined,
                                          ),
                                          validator: (value) =>
                                              (value == null ||
                                                  value.trim().isEmpty)
                                              ? 'Enter your host company name.'
                                              : null,
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel(
                                          'Workplace address',
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key(
                                            'register-company-address',
                                          ),
                                          controller: _companyAddressController,
                                          maxLines: 2,
                                          textCapitalization:
                                              TextCapitalization.sentences,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText:
                                                'Street, building, postcode and city',
                                            prefixIcon:
                                                Icons.location_on_outlined,
                                          ),
                                          validator: (value) =>
                                              (value == null ||
                                                  value.trim().isEmpty)
                                              ? 'Enter the workplace address.'
                                              : null,
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel(
                                          'Office contact number',
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key(
                                            'register-company-phone',
                                          ),
                                          controller: _companyPhoneController,
                                          keyboardType: TextInputType.phone,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText: 'e.g. 03-xxxx xxxx',
                                            prefixIcon:
                                                Icons.phone_in_talk_outlined,
                                          ),
                                          validator: (value) =>
                                              (value == null ||
                                                  value.trim().isEmpty)
                                              ? 'Enter the office contact number.'
                                              : null,
                                        ),
                                        const SizedBox(height: 12),
                                        const _AuthFieldLabel(
                                          'Workplace email',
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          key: const Key(
                                            'register-company-email',
                                          ),
                                          controller: _companyEmailController,
                                          keyboardType:
                                              TextInputType.emailAddress,
                                          autocorrect: false,
                                          textInputAction: TextInputAction.next,
                                          decoration: _authInputDecoration(
                                            hintText: 'internship@company.my',
                                            prefixIcon:
                                                Icons.alternate_email_rounded,
                                          ),
                                          validator: (value) {
                                            final v = value?.trim() ?? '';
                                            if (v.isEmpty) {
                                              return 'Enter the workplace email.';
                                            }
                                            if (!v.contains('@') ||
                                                !v.contains('.')) {
                                              return 'Enter a valid email address.';
                                            }
                                            return null;
                                          },
                                        ),
                                        const SizedBox(height: 16),
                                        Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border: Border.all(
                                              color: _authBorder,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Container(
                                                    width: 30,
                                                    height: 30,
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xFFEFF6FF,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      border: Border.all(
                                                        color: const Color(
                                                          0xFFDBEAFE,
                                                        ),
                                                      ),
                                                    ),
                                                    child: const Icon(
                                                      Icons
                                                          .calendar_today_rounded,
                                                      size: 14,
                                                      color: _authPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  const Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          'Internship dates',
                                                          style: TextStyle(
                                                            color: _authInk,
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                        SizedBox(height: 2),
                                                        Text(
                                                          'Your weeks, reminders and weekly review notices are worked out from these.',
                                                          style: TextStyle(
                                                            color: _authMute,
                                                            fontSize: 11.5,
                                                            height: 1.35,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 14),
                                              Row(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Expanded(
                                                    flex: 3,
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        const _AuthFieldLabel(
                                                          'Internship start date',
                                                        ),
                                                        const SizedBox(
                                                          height: 6,
                                                        ),
                                                        InkWell(
                                                          key: const Key(
                                                            'register-internship-start',
                                                          ),
                                                          onTap: _busy
                                                              ? null
                                                              : _pickInternshipStart,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                12,
                                                              ),
                                                          child: Container(
                                                            height: 48,
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      12,
                                                                ),
                                                            decoration:
                                                                BoxDecoration(
                                                                  color: Colors
                                                                      .white,
                                                                  borderRadius:
                                                                      BorderRadius.circular(
                                                                        12,
                                                                      ),
                                                                  border: Border.all(
                                                                    color:
                                                                        _authBorder,
                                                                  ),
                                                                ),
                                                            child: Row(
                                                              children: [
                                                                Expanded(
                                                                  child: Text(
                                                                    _internshipStart ==
                                                                            null
                                                                        ? 'dd/mm/yyyy'
                                                                        : '${_internshipStart!.day.toString().padLeft(2, '0')}/${_internshipStart!.month.toString().padLeft(2, '0')}/${_internshipStart!.year}',
                                                                    maxLines: 1,
                                                                    overflow:
                                                                        TextOverflow
                                                                            .ellipsis,
                                                                    style: TextStyle(
                                                                      color:
                                                                          _internshipStart ==
                                                                              null
                                                                          ? _authMute
                                                                          : _authInk,
                                                                      fontSize:
                                                                          13.5,
                                                                    ),
                                                                  ),
                                                                ),
                                                                if (_internshipStart !=
                                                                    null)
                                                                  GestureDetector(
                                                                    onTap: () =>
                                                                        setState(
                                                                          () => _internshipStart = null,
                                                                        ),
                                                                    child: const Padding(
                                                                      padding: EdgeInsets.only(
                                                                        right:
                                                                            4,
                                                                      ),
                                                                      child: Icon(
                                                                        Icons
                                                                            .close_rounded,
                                                                        size:
                                                                            16,
                                                                        color:
                                                                            _authMute,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                const Icon(
                                                                  Icons
                                                                      .calendar_month_outlined,
                                                                  size: 18,
                                                                  color:
                                                                      _authMute,
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 10),
                                                  Expanded(
                                                    flex: 2,
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        const _AuthFieldLabel(
                                                          'Total weeks',
                                                        ),
                                                        const SizedBox(
                                                          height: 6,
                                                        ),
                                                        TextFormField(
                                                          key: const Key(
                                                            'register-internship-weeks',
                                                          ),
                                                          controller:
                                                              _internshipWeeksController,
                                                          keyboardType:
                                                              TextInputType
                                                                  .number,
                                                          textInputAction:
                                                              TextInputAction
                                                                  .next,
                                                          decoration:
                                                              _authInputDecoration(
                                                                hintText: '14',
                                                                prefixIcon: Icons
                                                                    .timelapse_rounded,
                                                              ),
                                                          validator: (value) {
                                                            final raw =
                                                                value?.trim() ??
                                                                '';
                                                            if (raw.isEmpty) {
                                                              return null;
                                                            }
                                                            final n =
                                                                int.tryParse(
                                                                  raw,
                                                                );
                                                            if (n == null ||
                                                                n < 1 ||
                                                                n > 52) {
                                                              return '1–52 weeks';
                                                            }
                                                            return null;
                                                          },
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 14),
                                              const _AuthFieldLabel(
                                                'Working days (none ticked means Mon to Fri)',
                                              ),
                                              const SizedBox(height: 8),
                                              Wrap(
                                                spacing: 8,
                                                runSpacing: 8,
                                                children: [
                                                  for (final entry in const [
                                                    (1, 'Mon'),
                                                    (2, 'Tue'),
                                                    (3, 'Wed'),
                                                    (4, 'Thu'),
                                                    (5, 'Fri'),
                                                    (6, 'Sat'),
                                                    (7, 'Sun'),
                                                  ])
                                                    Builder(
                                                      builder: (context) {
                                                        final dayNum = entry.$1;
                                                        final label = entry.$2;
                                                        final selected =
                                                            _workingDays
                                                                .contains(
                                                                  dayNum,
                                                                );
                                                        return Material(
                                                          color:
                                                              Colors.transparent,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                10,
                                                              ),
                                                          child: InkWell(
                                                            key: Key(
                                                              'register-day-$dayNum',
                                                            ),
                                                            onTap: _busy
                                                                ? null
                                                                : () => setState(() {
                                                                    if (selected) {
                                                                      _workingDays
                                                                          .remove(
                                                                            dayNum,
                                                                          );
                                                                    } else {
                                                                      _workingDays
                                                                          .add(
                                                                            dayNum,
                                                                          );
                                                                    }
                                                                  }),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  10,
                                                                ),
                                                            child: AnimatedContainer(
                                                              duration:
                                                                  const Duration(
                                                                    milliseconds:
                                                                        140,
                                                                  ),
                                                              constraints:
                                                                  const BoxConstraints(
                                                                    minWidth:
                                                                        48,
                                                                    minHeight:
                                                                        40,
                                                                  ),
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        11,
                                                                    vertical: 8,
                                                                  ),
                                                              decoration: BoxDecoration(
                                                                color: selected
                                                                    ? const Color(
                                                                        0xFFEFF6FF,
                                                                      )
                                                                    : Colors
                                                                          .white,
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      10,
                                                                    ),
                                                                border: Border.all(
                                                                  color: selected
                                                                      ? _authPrimary
                                                                      : _authBorder,
                                                                ),
                                                              ),
                                                              child: Text(
                                                                label,
                                                                textAlign:
                                                                    TextAlign
                                                                        .center,
                                                                style: TextStyle(
                                                                  color: selected
                                                                      ? _authPrimary
                                                                      : _authInk,
                                                                  fontSize: 13,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        );
                                                      },
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 16),
                                        Container(
                                          padding: const EdgeInsets.all(14),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF8FAFC),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            border: Border.all(
                                              color: _authBorder,
                                            ),
                                          ),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.stretch,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    width: 28,
                                                    height: 28,
                                                    decoration: BoxDecoration(
                                                      color: const Color(
                                                        0xFFDBEAFE,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                    ),
                                                    child: const Icon(
                                                      Icons.badge_outlined,
                                                      size: 15,
                                                      color: _authPrimary,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  const Expanded(
                                                    child: Wrap(
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      spacing: 6,
                                                      runSpacing: 4,
                                                      children: [
                                                        Text(
                                                          'Industry supervisor',
                                                          style: TextStyle(
                                                            color: _authInk,
                                                            fontSize: 13.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                          ),
                                                        ),
                                                        DecoratedBox(
                                                          decoration: BoxDecoration(
                                                            color: Color(
                                                              0xFFEFF6FF,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius.all(
                                                                  Radius.circular(
                                                                    999,
                                                                  ),
                                                                ),
                                                          ),
                                                          child: Padding(
                                                            padding:
                                                                EdgeInsets.symmetric(
                                                                  horizontal: 8,
                                                                  vertical: 2,
                                                                ),
                                                            child: Text(
                                                              'Optional',
                                                              style: TextStyle(
                                                                color:
                                                                    _authPrimary,
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  TextButton(
                                                    key: const Key(
                                                      'register-toggle-supervisor',
                                                    ),
                                                    onPressed: () => setState(
                                                      () =>
                                                          _supervisorExpanded =
                                                              !_supervisorExpanded,
                                                    ),
                                                    style: TextButton.styleFrom(
                                                      minimumSize: Size.zero,
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                      tapTargetSize:
                                                          MaterialTapTargetSize
                                                              .shrinkWrap,
                                                    ),
                                                    child: Text(
                                                      _supervisorExpanded
                                                          ? 'Hide'
                                                          : 'Add details',
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (_supervisorExpanded) ...[
                                                const SizedBox(height: 12),
                                                const _AuthFieldLabel(
                                                  "Supervisor's full name",
                                                ),
                                                const SizedBox(height: 6),
                                                TextFormField(
                                                  key: const Key(
                                                    'register-svo-name',
                                                  ),
                                                  controller:
                                                      _svoNameController,
                                                  textCapitalization:
                                                      TextCapitalization.words,
                                                  textInputAction:
                                                      TextInputAction.next,
                                                  decoration:
                                                      _authInputDecoration(
                                                        hintText:
                                                            'e.g. Encik Farid Hakim',
                                                        prefixIcon: Icons
                                                            .contact_mail_outlined,
                                                      ),
                                                ),
                                                const SizedBox(height: 10),
                                                const _AuthFieldLabel(
                                                  'Position',
                                                ),
                                                const SizedBox(height: 6),
                                                TextFormField(
                                                  key: const Key(
                                                    'register-svo-position',
                                                  ),
                                                  controller:
                                                      _svoPositionController,
                                                  textCapitalization:
                                                      TextCapitalization.words,
                                                  textInputAction:
                                                      TextInputAction.next,
                                                  decoration:
                                                      _authInputDecoration(
                                                        hintText:
                                                            'e.g. Tech Lead, Product Lead',
                                                        prefixIcon: Icons
                                                            .account_tree_outlined,
                                                      ),
                                                ),
                                                const SizedBox(height: 10),
                                                const _AuthFieldLabel(
                                                  'Direct mobile / ext.',
                                                ),
                                                const SizedBox(height: 6),
                                                TextFormField(
                                                  key: const Key(
                                                    'register-svo-phone',
                                                  ),
                                                  controller:
                                                      _svoPhoneController,
                                                  keyboardType:
                                                      TextInputType.phone,
                                                  textInputAction:
                                                      TextInputAction.next,
                                                  decoration:
                                                      _authInputDecoration(
                                                        hintText:
                                                            'e.g. 019-xxx xxxx',
                                                        prefixIcon: Icons
                                                            .smartphone_outlined,
                                                      ),
                                                ),
                                                const SizedBox(height: 10),
                                                const _AuthFieldLabel(
                                                  'Work email',
                                                ),
                                                const SizedBox(height: 6),
                                                TextFormField(
                                                  key: const Key(
                                                    'register-svo-email',
                                                  ),
                                                  controller:
                                                      _svoEmailController,
                                                  keyboardType: TextInputType
                                                      .emailAddress,
                                                  autocorrect: false,
                                                  textInputAction:
                                                      TextInputAction.done,
                                                  decoration:
                                                      _authInputDecoration(
                                                        hintText:
                                                            'work@company.my',
                                                        prefixIcon:
                                                            Icons.send_outlined,
                                                      ),
                                                  validator: (value) {
                                                    final v =
                                                        value?.trim() ?? '';
                                                    if (v.isEmpty) return null;
                                                    if (!v.contains('@') ||
                                                        !v.contains('.')) {
                                                      return 'Enter a valid email address.';
                                                    }
                                                    return null;
                                                  },
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (_error != null) ...[
                                          const SizedBox(height: 14),
                                          _AuthErrorBanner(message: _error!),
                                        ],
                                        const SizedBox(height: 18),
                                        Row(
                                          children: [
                                            OutlinedButton.icon(
                                              key: const Key('register-back'),
                                              onPressed: _busy
                                                  ? null
                                                  : _backToStep1,
                                              icon: const Icon(
                                                Icons.arrow_back_rounded,
                                                size: 16,
                                              ),
                                              label: const Text('Back'),
                                              style: OutlinedButton.styleFrom(
                                                minimumSize: const Size(0, 50),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                    ),
                                                foregroundColor: _authInk,
                                                side: const BorderSide(
                                                  color: _authBorder,
                                                ),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(14),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: FilledButton(
                                                key: const Key(
                                                  'register-submit',
                                                ),
                                                onPressed:
                                                    _busy ? null : _submit,
                                                style: FilledButton.styleFrom(
                                                  minimumSize: const Size(
                                                    0,
                                                    50,
                                                  ),
                                                  backgroundColor: _authPrimary,
                                                  foregroundColor: Colors.white,
                                                  elevation: 0,
                                                  shape: RoundedRectangleBorder(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          14,
                                                        ),
                                                  ),
                                                  textStyle: const TextStyle(
                                                    fontSize: 15,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                child: _busy
                                                    ? const SizedBox(
                                                        height: 22,
                                                        width: 22,
                                                        child: CircularProgressIndicator(
                                                          strokeWidth: 2.2,
                                                          color: Colors.white,
                                                        ),
                                                      )
                                                    : const Text(
                                                        'Create account',
                                                      ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                const SizedBox(height: 14),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  crossAxisAlignment:
                                      WrapCrossAlignment.center,
                                  children: [
                                    const Text(
                                      'Already registered? ',
                                      style: TextStyle(
                                        color: _authMute,
                                        fontSize: 13,
                                      ),
                                    ),
                                    GestureDetector(
                                      key: const Key('back-to-sign-in'),
                                      onTap: _busy
                                          ? null
                                          : () => Navigator.of(context).pop(),
                                      child: const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 4,
                                          horizontal: 2,
                                        ),
                                        child: Text(
                                          'Sign in',
                                          style: TextStyle(
                                            color: _authPrimary,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthHeroHeader extends StatelessWidget {
  const _AuthHeroHeader({
    required this.topInset,
    required this.title,
    required this.subtitle,
    this.onBack,
    this.footerWidget,
    this.bottomExtra = 20,
  });

  final double topInset;
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? footerWidget;
  final double bottomExtra;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: _authGradient,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x241D3EB6),
            blurRadius: 22,
            offset: Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned(
            right: -36,
            top: topInset - 10,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.08),
              ),
            ),
          ),
          Positioned(
            left: -44,
            bottom: -36,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.06),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(22, topInset + 18, 22, 24 + bottomExtra),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (onBack != null) ...[
                      Material(
                        color: Colors.white.withValues(alpha: 0.16),
                        shape: const CircleBorder(),
                        child: InkWell(
                          onTap: onBack,
                          customBorder: const CircleBorder(),
                          child: const SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.arrow_back_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Hero(
                      tag: 'elogbook_logo',
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: ShapeDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          shape: ContinuousRectangleBorder(
                            borderRadius: BorderRadius.circular(22),
                          ),
                        ),
                        child: const Icon(
                          Icons.auto_stories_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Smart eLogBook',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Universiti Teknologi MARA',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Color(0xFFDDE8FF),
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Jost',
                    color: Colors.white,
                    fontSize: 28,
                    height: 1.12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    subtitle!,
                    style: const TextStyle(
                      color: Color(0xFFE6EEFF),
                      fontSize: 13.5,
                      height: 1.45,
                    ),
                  ),
                ],
                if (footerWidget != null) ...[
                  const SizedBox(height: 16),
                  footerWidget!,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterStepProgressCard extends StatelessWidget {
  const _RegisterStepProgressCard({
    required this.loginDone,
    required this.detailsDone,
    required this.placementDone,
    required this.completedSteps,
  });

  final bool loginDone;
  final bool detailsDone;
  final bool placementDone;
  final int completedSteps;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _RegisterStepRow(
            number: 1,
            title: 'Student role ready',
            done: true,
          ),
          const SizedBox(height: 8),
          _RegisterStepRow(
            number: 2,
            title: 'Create your login',
            done: loginDone,
          ),
          const SizedBox(height: 8),
          _RegisterStepRow(
            number: 3,
            title: 'Add your details',
            done: detailsDone,
          ),
          const SizedBox(height: 8),
          _RegisterStepRow(
            number: 4,
            title: 'Internship workplace',
            done: placementDone,
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: completedSteps / 4,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF34D399),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '$completedSteps of 4 steps done',
            style: const TextStyle(
              color: Color(0xFFDDE8FF),
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterStepRow extends StatelessWidget {
  const _RegisterStepRow({
    required this.number,
    required this.title,
    required this.done,
  });

  final int number;
  final String title;
  final bool done;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: done
                ? const Color(0xFF34D399)
                : Colors.white.withValues(alpha: 0.12),
            shape: BoxShape.circle,
            border: Border.all(
              color: done
                  ? const Color(0xFF34D399)
                  : Colors.white.withValues(alpha: 0.45),
              width: 1.4,
            ),
          ),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
              : Text(
                  '$number',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            color: done ? Colors.white : const Color(0xFFE6EEFF),
            fontSize: 13,
            fontWeight: done ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _AuthFieldLabel extends StatelessWidget {
  const _AuthFieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      color: _authInk,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    ),
  );
}

class _AuthErrorBanner extends StatelessWidget {
  const _AuthErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFF3C4C4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: Color(0xFFBA1A1A),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFF93000A),
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

InputDecoration _authInputDecoration({
  required String hintText,
  required IconData prefixIcon,
  Widget? suffixIcon,
}) => InputDecoration(
  hintText: hintText,
  hintStyle: const TextStyle(color: Color(0xFF8E95A5), fontSize: 14),
  prefixIcon: Icon(prefixIcon, size: 20, color: _authMute),
  suffixIcon: suffixIcon,
  filled: true,
  fillColor: const Color(0xFFF7F8FC),
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _authBorder),
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _authBorder),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: _authPrimary, width: 1.6),
  ),
  errorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Color(0xFFBA1A1A)),
  ),
  focusedErrorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Color(0xFFBA1A1A), width: 1.5),
  ),
);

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
              Text(
                friendlyErrorMessage(
                  error,
                  fallback: 'Check your internet connection and try again.',
                ),
                textAlign: TextAlign.center,
              ),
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
