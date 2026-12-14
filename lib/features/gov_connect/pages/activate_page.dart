import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mgov_apps/core/auth/user_session.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/core/widgets/auth_widgets.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/core/auth_validators.dart';
import 'package:mgov_apps/modules/notifications/notification_service.dart';

/// Opened from the link in the verification SMS (govconnect:///verify?t=...).
///
/// The link alone never activates anything: the person must type the account
/// password. If they did not register, they simply ignore the SMS.
class ActivatePage extends StatefulWidget {
  final String? token;
  const ActivatePage({super.key, required this.token});

  @override
  State<ActivatePage> createState() => _ActivatePageState();
}

class _ActivatePageState extends State<ActivatePage> {
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    final token = widget.token;
    if (_loading || token == null || token.isEmpty) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _loading = true);
    try {
      final response = await ApiService().activateWithLink(
        token: token,
        password: _passwordController.text.trim(),
      );
      if (!mounted) return;
      final data = response.data;
      if (!response.success || data is! Map || data['tokens'] == null) {
        showAuthMessage(context, activationFailureMessage(response, context.stringsNoListen));
        return;
      }
      await UserSession.saveLogin(
        accessToken: data['tokens']['access'],
        refreshToken: data['tokens']['refresh'],
        user: data['user'],
      );
      NotificationService.registerTokenWithBackend();
      if (!mounted) return;
      showAuthMessage(context, context.stringsNoListen.authAccountActive, success: true);
      context.go('/home');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final hasToken = widget.token != null && widget.token!.isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        title: Text(s.authVerifyLinkTitle, style: const TextStyle(color: Colors.black)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                hasToken ? s.authVerifyLinkIntro : s.authVerifyLinkInvalid,
              ),
              const SizedBox(height: 16),
              if (hasToken) ...[
                AuthTextField(
                  label: s.password,
                  icon: Icons.lock_outline,
                  controller: _passwordController,
                  isPassword: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: _activate,
                  validator: (v) => (v == null || v.isEmpty) ? s.authEnterYourPassword : null,
                ),
                const SizedBox(height: 12),
                AuthButton(label: s.authActivate, loading: _loading, onPressed: _activate),
              ],
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => context.go('/login'),
                child: Text(s.authBackToSignIn, style: const TextStyle(color: BrandColors.primary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
