import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/widgets/auth_widgets.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/core/auth_validators.dart';

class PasswordResetPage extends StatefulWidget {
  final String phoneNumber;
  final String otpCode;

  const PasswordResetPage({
    super.key,
    required this.phoneNumber,
    required this.otpCode,
  });

  @override
  State<PasswordResetPage> createState() => _PasswordResetPageState();
}

class _PasswordResetPageState extends State<PasswordResetPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  bool _loading = false;
  bool _submitted = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _resetPassword() async {
    if (_loading) return;
    setState(() => _submitted = true);
    if (!validateAndReveal(context, _formKey)) return;
    setState(() => _loading = true);

    try {
      final response = await ApiService().resetPassword(
        phoneNumber: widget.phoneNumber,
        otpCode: widget.otpCode,
        newPassword: _passwordController.text.trim(),
        confirmPassword: _confirmPasswordController.text.trim(),
      );
      if (!mounted) return;

      if (!response.success) {
        showAuthMessage(context, authFailureMessage(response, context.stringsNoListen));
        setState(() => _loading = false);
        return;
      }

      final data = response.data;
      showAuthMessage(
        context,
        (data is Map ? data['message'] as String? : null) ?? context.stringsNoListen.success,
        success: true,
      );
      // The button stays busy until the screen closes.
      await Future.delayed(const Duration(seconds: 1));

      if (!mounted) return;
      // Close the screens opened on top of sign-in; go() alone leaves them
      // showing when the app is already on /login.
      final router = GoRouter.of(context);
      Navigator.of(context).popUntil((route) => route.isFirst);
      router.go('/login');
    } catch (e) {
      debugPrint('Password reset failed: $e');
      if (!mounted) return;
      showAuthMessage(context, context.stringsNoListen.authSomethingWrong);
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            AuthHeader(title: s.authForgetTitle, subtitle: s.authEnterNewPassword),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 48, 24, 16),
              child: Form(
                key: _formKey,
                autovalidateMode:
                    _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AuthTextField(
                      label: s.authNewPassword,
                      icon: Icons.lock_outline,
                      controller: _passwordController,
                      isPassword: true,
                      validator: (v) =>
                          AuthValidators.newPassword(v, context.stringsNoListen),
                    ),
                    const SizedBox(height: 16),
                    AuthTextField(
                      label: s.authConfirmNewPassword,
                      icon: Icons.lock_outline,
                      controller: _confirmPasswordController,
                      isPassword: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: _resetPassword,
                      validator: (v) => AuthValidators.confirmPassword(
                          v, _passwordController.text, context.stringsNoListen),
                    ),
                    const SizedBox(height: 32),
                    AuthButton(label: s.authConfirm, loading: _loading, onPressed: _resetPassword),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
