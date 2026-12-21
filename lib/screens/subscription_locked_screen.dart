import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:klockerapp/screens/login_screen.dart';
import 'package:klockerapp/supabase/repo/supabase_service.dart';
import 'package:klockerapp/utils/custom_theme/k_palette.dart';

/// Shown instead of the app when a company has no access: its trial ended,
/// its paid month ran out, or Klocker paused it.
///
/// Payment is by EFT. Klocker staff record each payment in the superadmin
/// console, which moves the paid-until date forward. Then "I've paid"
/// re-checks and lets everyone straight back in. Nothing is ever deleted.
class SubscriptionLockedScreen extends StatefulWidget {
  /// The map returned by `my_billing_state()`. Null is tolerated: the
  /// screen still renders, just without the company name, code and dates.
  final Map<String, dynamic>? billingState;

  const SubscriptionLockedScreen({super.key, this.billingState});

  @override
  State<SubscriptionLockedScreen> createState() =>
      _SubscriptionLockedScreenState();
}

class _SubscriptionLockedScreenState extends State<SubscriptionLockedScreen> {
  static const _billingEmail = 'info@klockerapp.com';

  bool _isChecking = false;
  Map<String, dynamic>? _state;

  @override
  void initState() {
    super.initState();
    _state = widget.billingState;
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: isError
              ? theme.textTheme.bodyMedium?.copyWith(color: scheme.onError)
              : null,
        ),
        backgroundColor: isError ? scheme.error : null,
      ),
    );
  }

  /// Re-reads the billing state. If the payment has been recorded, drop this
  /// screen and let the app re-resolve the route.
  Future<void> _recheck() async {
    setState(() => _isChecking = true);
    try {
      final fresh = await SupabaseService().getBillingState();
      if (!mounted) return;

      if (fresh?['is_active'] == true) {
        // Simplest reliable way back in: bounce through the login screen,
        // which rebuilds from the restored session.
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (route) => false,
        );
        return;
      }

      setState(() {
        _state = fresh;
        _isChecking = false;
      });
      _showSnack(
        "We haven't confirmed your payment yet. An EFT can take up to a "
        "business day to clear. Try again later.",
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isChecking = false);
      _showSnack("Couldn't check your subscription: $e", isError: true);
    }
  }

  Future<void> _emailBilling() async {
    final code = _companyCode;
    final subject = code == null
        ? 'Klocker payment'
        : 'Klocker payment - $code';
    final uri = Uri(
      scheme: 'mailto',
      path: _billingEmail,
      query: 'subject=${Uri.encodeComponent(subject)}',
    );
    if (!await launchUrl(uri)) {
      _showSnack("Couldn't open your email app. Write to $_billingEmail");
    }
  }

  Future<void> _copyCode() async {
    final code = _companyCode;
    if (code == null) return;
    await Clipboard.setData(ClipboardData(text: code));
    _showSnack('Payment reference copied');
  }

  Future<void> _signOut() async {
    final navigator = Navigator.of(context);
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  String? get _companyName => _state?['company_name']?.toString();
  String? get _companyCode => _state?['company_code']?.toString();

  /// 'trial_ended', 'suspended', 'lapsed', 'inactive'... see
  /// tenant_access_state() in the database. Older databases don't send it.
  String? get _accessState => _state?['access_state']?.toString();

  String? _formatDate(String key) {
    final raw = _state?[key];
    if (raw == null) return null;
    final date = DateTime.tryParse(raw.toString())?.toLocal();
    if (date == null) return null;
    return DateFormat('d MMMM yyyy').format(date);
  }

  String get _title {
    switch (_accessState) {
      case 'trial_ended':
        return 'Your free trial has ended';
      case 'suspended':
        return 'Account paused';
      default:
        return 'Subscription not renewed';
    }
  }

  String get _subtitle {
    final who = _companyName ?? 'Your workspace';
    switch (_accessState) {
      case 'trial_ended':
        return '$who is paused until the first payment is made.';
      case 'suspended':
        return '$who has been paused by Klocker. Contact us to restore '
            'access.';
      default:
        return '$who is paused until the subscription is renewed.';
    }
  }

  String? get _dateLine {
    if (_accessState == 'trial_ended') {
      final ended = _formatDate('trial_ends_at');
      return ended == null ? null : 'Trial ended $ended.';
    }
    if (_accessState == 'suspended') return null;
    final ended = _formatDate('expires_at');
    return ended == null ? null : 'Last paid period ended $ended.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = context.status;
    final dateLine = _dateLine;
    final code = _companyCode;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: status.pendingBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.lock_clock_outlined,
                      size: 48,
                      color: status.pendingFg,
                    ),
                  ),
                  const SizedBox(height: 28),

                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 12),

                  Text(
                    _subtitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),

                  if (dateLine != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      dateLine,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),

                  // The reassurance is the point: people assume "locked"
                  // means "wiped".
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outline),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.shield_outlined,
                          size: 20,
                          color: context.brandText,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            "Nothing has been deleted. Your staff records, "
                            "attendance history and payslips are all still "
                            "here and come straight back when you renew, "
                            "however long it takes.",
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_accessState != 'suspended') ...[
                    const SizedBox(height: 16),
                    _PayByEftCard(code: code, onCopy: _copyCode),
                  ],

                  const SizedBox(height: 32),

                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: _emailBilling,
                      icon: const Icon(Icons.mail_outline, size: 18),
                      label: Text(
                        _accessState == 'suspended'
                            ? 'Contact Klocker'
                            : 'Email us for an invoice',
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      onPressed: _isChecking ? null : _recheck,
                      child: _isChecking
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text("I've paid — check again"),
                    ),
                  ),
                  const SizedBox(height: 8),

                  TextButton(
                    onPressed: _isChecking ? null : _signOut,
                    child: const Text("Sign out"),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    "Not the account owner? Let your manager know.",
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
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

/// How to pay: EFT with the company code as the reference. Banking details
/// go out on the invoice, so they never need an app release to change.
class _PayByEftCard extends StatelessWidget {
  final String? code;
  final VoidCallback onCopy;

  const _PayByEftCard({required this.code, required this.onCopy});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Pay by EFT', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
            code == null
                ? "Email us and we'll send an invoice with our banking "
                      "details."
                : "Email us and we'll send an invoice with our banking "
                      "details. Use this as your payment reference:",
            style: theme.textTheme.bodyMedium,
          ),
          if (code != null) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: onCopy,
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: scheme.outline),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        code!,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                    Icon(Icons.copy, size: 18, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            "We unlock your account as soon as we've confirmed the payment, "
            "usually within one business day.",
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
