import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/clock_logo.dart';
import '../../home/presentation/home_screen.dart';
import 'auth_controller.dart';

class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  static const String routePath = '/login';

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _signup = false;
  bool _obscure = true;
  String _role = 'regular';

  static const _demoAccounts = [
    ('Doctor', 'doctor@clockai.demo', Icons.medical_services_rounded),
    ('Patient', 'user@clockai.demo', Icons.person_rounded),
    ('Admin', 'admin@clockai.demo', Icons.admin_panel_settings_rounded),
  ];

  @override
  void initState() {
    super.initState();
    ref.listenManual(authControllerProvider, (previous, next) {
      next.whenOrNull(
        data: (user) {
          if (user != null && mounted) context.go(HomeScreen.routePath);
        },
        error: (error, _) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(extractApiError(error))));
        },
      );
    });
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final auth = ref.read(authControllerProvider.notifier);
    if (_signup) {
      await auth.signup(
        fullName: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        role: _role,
      );
    } else {
      await auth.login(email: _email.text.trim(), password: _password.text);
    }
  }

  void _useDemo(String email) {
    setState(() {
      _signup = false;
      _email.text = email;
      _password.text = 'Demo1234';
    });
    _submit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final loading = ref.watch(authControllerProvider).isLoading;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              children: [
                _Hero(compact: _signup),
                Transform.translate(
                  offset: const Offset(0, -28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        child: Card(
                          elevation: 6,
                          shadowColor: AppColors.navy.withValues(alpha: 0.18),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SegmentedButton<bool>(
                                    showSelectedIcon: false,
                                    segments: const [
                                      ButtonSegment(value: false, label: Text('Sign in')),
                                      ButtonSegment(value: true, label: Text('Create account')),
                                    ],
                                    selected: {_signup},
                                    onSelectionChanged: loading ? null : (v) => setState(() => _signup = v.first),
                                  ),
                                  const SizedBox(height: 20),
                                  AnimatedSize(
                                    duration: const Duration(milliseconds: 220),
                                    curve: Curves.easeOut,
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        if (_signup) ...[
                                          TextFormField(
                                            controller: _name,
                                            textInputAction: TextInputAction.next,
                                            decoration: const InputDecoration(
                                              labelText: 'Full name',
                                              prefixIcon: Icon(Icons.badge_outlined),
                                            ),
                                            validator: (v) => (v ?? '').trim().length < 2 ? 'Enter your full name' : null,
                                          ),
                                          const SizedBox(height: 12),
                                        ],
                                        TextFormField(
                                          controller: _email,
                                          keyboardType: TextInputType.emailAddress,
                                          textInputAction: TextInputAction.next,
                                          autofillHints: const [AutofillHints.email],
                                          decoration: const InputDecoration(
                                            labelText: 'Email',
                                            prefixIcon: Icon(Icons.alternate_email_rounded),
                                          ),
                                          validator: (v) => (v ?? '').contains('@') ? null : 'Enter a valid email',
                                        ),
                                        const SizedBox(height: 12),
                                        TextFormField(
                                          controller: _password,
                                          obscureText: _obscure,
                                          textInputAction: _signup ? TextInputAction.next : TextInputAction.done,
                                          onFieldSubmitted: (_) => _signup ? null : _submit(),
                                          decoration: InputDecoration(
                                            labelText: 'Password',
                                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                                            helperText: _signup ? '8+ characters, upper & lower case, one digit' : null,
                                            suffixIcon: IconButton(
                                              onPressed: () => setState(() => _obscure = !_obscure),
                                              icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                                            ),
                                          ),
                                          validator: _validatePassword,
                                        ),
                                        if (_signup) ...[
                                          const SizedBox(height: 12),
                                          TextFormField(
                                            controller: _confirm,
                                            obscureText: _obscure,
                                            decoration: const InputDecoration(
                                              labelText: 'Confirm password',
                                              prefixIcon: Icon(Icons.lock_reset_rounded),
                                            ),
                                            validator: (v) => v == _password.text ? null : 'Passwords do not match',
                                          ),
                                          const SizedBox(height: 18),
                                          Text('I am a…', style: theme.textTheme.titleSmall),
                                          const SizedBox(height: 10),
                                          SegmentedButton<String>(
                                            segments: const [
                                              ButtonSegment(value: 'regular', icon: Icon(Icons.person_rounded), label: Text('Patient')),
                                              ButtonSegment(value: 'doctor', icon: Icon(Icons.medical_services_rounded), label: Text('Doctor')),
                                              ButtonSegment(value: 'admin', icon: Icon(Icons.admin_panel_settings_rounded), label: Text('Admin')),
                                            ],
                                            selected: {_role},
                                            onSelectionChanged: loading ? null : (v) => setState(() => _role = v.first),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  FilledButton(
                                    onPressed: loading ? null : _submit,
                                    child: loading
                                        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
                                        : Text(_signup ? 'Create account' : 'Sign in'),
                                  ),
                                  if (AppConfig.demoMode && !_signup) ...[
                                    const SizedBox(height: 22),
                                    Row(children: [
                                      const Expanded(child: Divider()),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10),
                                        child: Text('Demo accounts', style: theme.textTheme.labelMedium),
                                      ),
                                      const Expanded(child: Divider()),
                                    ]),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (final (label, email, icon) in _demoAccounts)
                                          ActionChip(
                                            avatar: Icon(icon, size: 18),
                                            label: Text(label),
                                            onPressed: loading ? null : () => _useDemo(email),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Text(
                    'Research prototype · not a medical device',
                    style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String? _validatePassword(String? value) {
    final text = value ?? '';
    if (!_signup) return text.isEmpty ? 'Enter your password' : null;
    if (text.length < 8) return 'At least 8 characters';
    if (!text.contains(RegExp(r'[A-Z]')) || !text.contains(RegExp(r'[a-z]'))) return 'Use upper and lower case letters';
    if (!text.contains(RegExp(r'\d'))) return 'Include at least one digit';
    return null;
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: AppTheme.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(24, 28, 24, compact ? 52 : 64),
          child: Column(
            children: [
              const ClockAiWordmark(onDark: true, size: 44),
              const SizedBox(height: 18),
              Text(
                'Clock Drawing Test screening,\nscored and explained by AI.',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(color: Colors.white, height: 1.35),
              ),
              if (!compact) ...[
                const SizedBox(height: 18),
                const Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeroChip(icon: Icons.speed_rounded, label: 'Score 0–5 in seconds'),
                    _HeroChip(icon: Icons.insights_rounded, label: 'SHAP explanations'),
                    _HeroChip(icon: Icons.verified_user_rounded, label: 'Clinician review'),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroChip extends StatelessWidget {
  const _HeroChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: const Color(0xFF4FD1E5)),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Colors.white)),
      ]),
    );
  }
}
