import 'package:flutter/material.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/widgets/auth_widgets.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/core/auth_validators.dart';
import 'package:mgov_apps/features/gov_connect/pages/password_reset_page.dart';

class ForgetPasswordPage extends StatefulWidget {
  const ForgetPasswordPage({super.key});

  @override
  State<ForgetPasswordPage> createState() => _ForgetPasswordPageState();
}

class _ForgetPasswordPageState extends State<ForgetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _phoneNumberController = TextEditingController();
  bool _loading = false;
  bool _submitted = false;

  @override
  void dispose() {
    _phoneNumberController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (_loading) return;
    setState(() => _submitted = true);
    if (!validateAndReveal(context, _formKey)) return;
    setState(() => _loading = true);

    try {
      final api = ApiService();
      final phone = AuthValidators.normalizePhone(_phoneNumberController.text)!;
      final response = await api.forgetPassword(phone: phone);
      if (!mounted) return;
      if (!response.success) {
        showAuthMessage(context, authFailureMessage(response, context.stringsNoListen));
        return;
      }
      setState(() => _loading = false);

      final code = await showOtpDialog(
        context,
        onVerify: (code) async {
          final result = await api.verifyOtp(phone: phone, otp: code);
          if (result.success || !mounted) return null;
          return authFailureMessage(result, context.stringsNoListen);
        },
        onResend: () async {
          final result = await api.resendOtp(phoneNumber: phone);
          if (result.success || !mounted) return null;
          return authFailureMessage(result, context.stringsNoListen);
        },
      );
      if (code == null || !mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => PasswordResetPage(phoneNumber: phone, otpCode: code),
        ),
      );
    } catch (e) {
      debugPrint('Password reset request failed: $e');
      if (mounted) showAuthMessage(context, context.stringsNoListen.authSomethingWrong);
    } finally {
      if (mounted) setState(() => _loading = false);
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
            AuthHeader(title: s.authForgetTitle, subtitle: s.authEnterPhone),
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
                      label: s.phone,
                      hint: s.enterPhoneNumber,
                      icon: Icons.phone,
                      controller: _phoneNumberController,
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.done,
                      onSubmitted: _sendCode,
                      validator: (v) => AuthValidators.phone(v, context.stringsNoListen),
                    ),
                    const SizedBox(height: 32),
                    AuthButton(label: s.authSendCode, loading: _loading, onPressed: _sendCode),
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
