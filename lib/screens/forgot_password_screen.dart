import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:klockerapp/supabase/repo/supabase_service.dart';

/// Forgot password, in three steps on one screen:
///
///  1. Email: Supabase emails a one-time code.
///  2. Code: the code is checked, and Supabase signs the user in for step 3.
///  3. New password: saved, then the user is signed out again.
///
/// Pops with the email address once the password has changed, so the
/// login screen can fill it in.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

enum _Step { email, code, password }

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  /// Supabase refuses a second code for the same address inside a minute.
  static const _resendWaitSeconds = 60;

  final _service = SupabaseService();

  final _emailForm = GlobalKey<FormState>();
  final _codeForm = GlobalKey<FormState>();
  final _passwordForm = GlobalKey<FormState>();

  late final _emailCont = TextEditingController(text: widget.initialEmail);
  final _codeCont = TextEditingController();
  final _newCont = TextEditingController();
  final _confirmCont = TextEditingController();

  _Step _step = _Step.email;
  bool _busy = false;
  bool _showPassword = false;
  bool _finished = false;
  String? _error;

  int _resendIn = 0;
  Timer? _resendTimer;

  String get _email => _emailCont.text.trim();

  @override
  void dispose() {
    _resendTimer?.cancel();
    // The code signs the user in. Leaving before a new password is saved
    // would leave that session open, so end it.
    if (_step == _Step.password && !_finished) {
      _service.endPasswordResetSession();
    }
    _emailCont.dispose();
    _codeCont.dispose();
    _newCont.dispose();
    _confirmCont.dispose();
    super.dispose();
  }

  // --- Actions ---------------------------------------------------------

  Future<void> _sendCode() async {
    if (!_emailForm.currentState!.validate()) return;
    final ok = await _run(_Step.email, () async {
      await _service.sendPasswordResetCode(_email);
    });
    if (!ok || !mounted) return;
    _codeCont.clear();
    _startResendTimer();
    setState(() => _step = _Step.code);
  }

  Future<void> _resendCode() async {
    final ok = await _run(_Step.email, () async {
      await _service.sendPasswordResetCode(_email);
    });
    if (!ok || !mounted) return;
    _startResendTimer();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text("We've sent a new code.")));
  }

  Future<void> _verifyCode() async {
    if (!_codeForm.currentState!.validate()) return;
    final ok = await _run(_Step.code, () async {
      await _service.verifyPasswordResetCode(
        email: _email,
        code: _codeCont.text,
      );
    });
    if (!ok || !mounted) return;
    setState(() => _step = _Step.password);
  }

  Future<void> _savePassword() async {
    if (!_passwordForm.currentState!.validate()) return;
    final ok = await _run(_Step.password, () async {
      await _service.setPasswordAfterReset(_newCont.text);
    });
    if (!ok || !mounted) return;
    _finished = true;
    Navigator.pop(context, _email);
  }

  void _useDifferentEmail() {
    _resendTimer?.cancel();
    setState(() {
      _resendIn = 0;
      _error = null;
      _step = _Step.email;
    });
  }

  void _startResendTimer() {
    _resendTimer?.cancel();
    setState(() => _resendIn = _resendWaitSeconds);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _resendIn--);
      if (_resendIn <= 0) t.cancel();
    });
  }

  /// Runs [action] with the busy spinner and turns failures into a
  /// message under the form. Returns true on success.
  Future<bool> _run(_Step step, Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      return true;
    } catch (e) {
      debugPrint('Password reset failed at the ${step.name} step: $e');
      if (mounted) setState(() => _error = _friendlyError(e, step));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _friendlyError(Object e, _Step step) {
    final raw = e.toString();
    if (raw.contains('SocketException') ||
        raw.contains('Failed host lookup') ||
        raw.contains('Failed to fetch')) {
      return 'No internet connection. Check your connection and try again.';
    }

    if (e is AuthException) {
      final code = e.code ?? '';
      final message = e.message.toLowerCase();
      if (e.statusCode == '429' ||
          code.contains('rate_limit') ||
          message.contains('security purposes')) {
        return 'Too many requests. Please wait a minute and try again.';
      }
      switch (step) {
        case _Step.email:
          if (code == 'email_address_invalid' || code == 'validation_failed') {
            return 'Check the email address and try again.';
          }
          return "We couldn't send the email just now. Please try again in a "
              'few minutes.';
        case _Step.code:
          return 'That code is wrong or has expired. Check the latest '
              'email, or send a new code.';
        case _Step.password:
          if (code == 'same_password' || message.contains('different')) {
            return "That's already your password. Choose a different one, "
                'or go back and sign in with it.';
          }
          if (code == 'weak_password') {
            return "That password doesn't meet the security rules. Try a "
                'longer one with letters, numbers and symbols.';
          }
          return "We couldn't save your new password. Please try again.";
      }
    }
    // Messages this app throws itself are already written for users.
    if (e is Exception && raw.startsWith('Exception: ')) {
      return raw.substring('Exception: '.length);
    }
    return 'Something went wrong. Please try again.';
  }

  // --- UI --------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final (icon, title, subtitle) = switch (_step) {
      _Step.email => (
        Icons.lock_reset_rounded,
        'Forgot your password?',
        "Enter the email you sign in with and we'll send you a code to "
            'reset your password.',
      ),
      _Step.code => (
        Icons.mark_email_unread_outlined,
        'Check your email',
        'If an account uses $_email, we have sent it a code. It can take '
            'a minute to arrive, so check your spam folder too.',
      ),
      _Step.password => (
        Icons.password_rounded,
        'Choose a new password',
        'For $_email. You will use it to sign in to Klocker and '
            'Klocker GO.',
      ),
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Reset password')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 450),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 36,
                    backgroundColor: scheme.primaryContainer,
                    child: Icon(icon, size: 36, color: scheme.primary),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'Step ${_step.index + 1} of 3',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 32),
                switch (_step) {
                  _Step.email => _buildEmailStep(),
                  _Step.code => _buildCodeStep(),
                  _Step.password => _buildPasswordStep(),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmailStep() {
    return Form(
      key: _emailForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _emailCont,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            onFieldSubmitted: (_) {
              if (!_busy) _sendCode();
            },
            decoration: const InputDecoration(
              labelText: 'Email',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty) return 'Enter your email';
              if (!value.contains('@') || !value.contains('.')) {
                return 'Enter a valid email address';
              }
              return null;
            },
          ),
          ..._errorAndButton('Send code', _sendCode),
        ],
      ),
    );
  }

  Widget _buildCodeStep() {
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: _codeForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _codeCont,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: 10,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              letterSpacing: 8,
              fontWeight: FontWeight.bold,
            ),
            onFieldSubmitted: (_) {
              if (!_busy) _verifyCode();
            },
            decoration: const InputDecoration(
              hintText: '••••••',
              counterText: '',
            ),
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.length < 6) return 'Enter the code from the email';
              return null;
            },
          ),
          ..._errorAndButton('Verify code', _verifyCode),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy || _resendIn > 0 ? null : _resendCode,
            child: Text(
              _resendIn > 0
                  ? 'Send a new code in ${_resendIn}s'
                  : 'Send a new code',
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _useDifferentEmail,
            style: TextButton.styleFrom(
              foregroundColor: scheme.onSurfaceVariant,
            ),
            child: const Text('Use a different email'),
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordStep() {
    return Form(
      key: _passwordForm,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _newCont,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: 'New password',
              helperText: 'At least 8 characters',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _showPassword ? 'Hide password' : 'Show password',
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () => setState(() => _showPassword = !_showPassword),
              ),
            ),
            validator: (v) {
              final value = (v ?? '').trim();
              if (value.isEmpty) return 'Choose a new password';
              if (value.length < 8) return 'Use at least 8 characters';
              return null;
            },
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: _confirmCont,
            obscureText: !_showPassword,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_busy) _savePassword();
            },
            decoration: const InputDecoration(
              labelText: 'Confirm new password',
              prefixIcon: Icon(Icons.lock_reset_outlined),
            ),
            validator: (v) => (v ?? '').trim() != _newCont.text.trim()
                ? 'Both password fields must match'
                : null,
          ),
          ..._errorAndButton('Save new password', _savePassword),
        ],
      ),
    );
  }

  /// The error box (if any) and the step's main button.
  List<Widget> _errorAndButton(String label, VoidCallback onPressed) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return [
      if (_error != null) ...[
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.errorContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _error!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 24),
      SizedBox(
        height: 54,
        child: ElevatedButton(
          onPressed: _busy ? null : onPressed,
          child: _busy
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: scheme.onPrimary,
                  ),
                )
              : Text(label),
        ),
      ),
    ];
  }
}
