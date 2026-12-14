import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/utils/local_storage_stub.dart';
import 'package:mgov_apps/core/widgets/auth_widgets.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/core/auth_validators.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController _userNameController = TextEditingController();
  final TextEditingController _firstNameController = TextEditingController();
  final TextEditingController _lastNameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  bool _loading = false;
  bool _submitted = false;
  Map<String, String> _serverErrors = {};

  final ApiService _api = ApiService();

  @override
  void dispose() {
    for (final controller in [
      _userNameController,
      _firstNameController,
      _lastNameController,
      _emailController,
      _phoneController,
      _passwordController,
      _confirmPasswordController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _registerUser() async {
    if (_loading) return;
    setState(() {
      _submitted = true;
      _serverErrors = {};
    });
    // Wait a frame so old server messages are gone before checking again.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !validateAndReveal(context, _formKey)) return;
    setState(() => _loading = true);

    try {
      final phone = AuthValidators.normalizePhone(_phoneController.text)!;
      final response = await _api.register(
        userName: _userNameController.text.trim(),
        email: _emailController.text.trim(),
        phone_number: phone,
        password: _passwordController.text.trim(),
        confirmPassword: _confirmPasswordController.text.trim(),
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
        userType: 'citizen',
        termAccepted: true,
        privacyConsent: true,
      );
      if (!mounted) return;

      if (!response.success || response.data == null) {
        final fields = authFieldErrors(response);
        setState(() => _serverErrors = fields);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        // Scrolls to the first field the server complained about.
        if (fields.isNotEmpty) validateAndReveal(context, _formKey);
        showAuthMessage(context, authFailureMessage(response, context.stringsNoListen));
        return;
      }

      await saveToLocalStorage('response_data', jsonEncode(response.data));
      if (!mounted) return;
      // 202 means the account exists but is NOT active yet. No message now: the code
      // dialog opens first, and the "not active" message shows only once it is over.
      final notActive = response.statusCode == 202 ||
          (response.data is Map && (response.data as Map)['active'] == false);
      final username = _userNameController.text.trim();
      final password = _passwordController.text.trim();
      _clearForm();
      setState(() => _loading = false);
      if (!notActive) {
        showAuthMessage(context, context.stringsNoListen.success, success: true);
        if (await _confirmPhone(phone) && mounted) context.go('/login');
        return;
      }
      final verified = await _confirmPhone(phone);
      if (!mounted) return;
      if (verified) {
        showAuthMessage(context, context.stringsNoListen.authAccountActive, success: true);
        context.go('/login');
        return;
      }
      // Cancelled or stopped without the code: the account stays inactive, so text the
      // verify link (it still needs the password) and tell the user, however it ended.
      final s = context.stringsNoListen;
      final link = await _api.sendActivationLink(username: username, password: password);
      if (!mounted) return;
      showAuthMessage(context, link.success ? s.authNotActiveLinkSent : s.authNotActiveNoLink);
      context.go('/login');
    } catch (e) {
      debugPrint('Registration failed: $e');
      if (mounted) showAuthMessage(context, context.stringsNoListen.authSomethingWrong);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _clearForm() {
    _formKey.currentState?.reset();
    for (final controller in [
      _userNameController,
      _firstNameController,
      _lastNameController,
      _emailController,
      _phoneController,
      _passwordController,
      _confirmPasswordController,
    ]) {
      controller.clear();
    }
    setState(() => _submitted = false);
  }

  /// True only when the code was verified.
  Future<bool> _confirmPhone(String phone) async {
    final code = await showOtpDialog(
      context,
      onVerify: (code) async {
        final response = await _api.verifyOtp(phone: phone, otp: code);
        if (response.success || !mounted) return null;
        return authFailureMessage(response, context.stringsNoListen);
      },
      onResend: () async {
        final response = await _api.resendOtp(phoneNumber: phone);
        if (response.success || !mounted) return null;
        return authFailureMessage(response, context.stringsNoListen);
      },
    );
    return code != null;
  }

  /// Checks the whole value, and forgets the server's complaint once it changes.
  Widget _field({
    required String field,
    required String label,
    required TextEditingController controller,
    required String? Function(String?) validator,
    String? hint,
    IconData? icon,
    Widget? prefix,
    bool isPassword = false,
    bool isLast = false,
    TextInputType? keyboardType,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AuthTextField(
        label: label,
        hint: hint,
        icon: icon,
        prefix: prefix,
        controller: controller,
        isPassword: isPassword,
        keyboardType: keyboardType,
        textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
        onSubmitted: isLast ? _registerUser : null,
        serverError: _serverErrors[field],
        onChanged: (_) {
          if (_serverErrors.containsKey(field)) {
            setState(() => _serverErrors = {..._serverErrors}..remove(field));
          }
        },
        validator: validator,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SingleChildScrollView(
        child: Column(
          children: [
            AuthHeader(
              compact: true,
              title: context.strings.signup,
              subtitle: context.strings.createAccount,
            ),
            _buildForm(),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildForm() {
    final s = context.strings;
    // Read when a field is checked, so it follows the current language.
    String required(String? v, String Function() message) =>
        AuthValidators.requiredText(v, message()) ?? '';
    String? orNull(String message) => message.isEmpty ? null : message;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
      child: Form(
        key: _formKey,
        autovalidateMode:
            _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field(
              field: 'username',
              label: '${s.userName}(*)',
              hint: s.enterUserName,
              controller: _userNameController,
              validator: (v) => AuthValidators.newUserName(v, context.stringsNoListen),
            ),
            _field(
              field: 'first_name',
              label: '${s.firstName}(*)',
              hint: s.enterFirstName,
              controller: _firstNameController,
              validator: (v) =>
                  orNull(required(v, () => context.stringsNoListen.firstNameRequired)),
            ),
            _field(
              field: 'last_name',
              label: '${s.lastName}(*)',
              hint: s.enterLastName,
              controller: _lastNameController,
              validator: (v) =>
                  orNull(required(v, () => context.stringsNoListen.lastNameRequired)),
            ),
            _field(
              field: 'phone_number',
              label: '${s.phoneNumber}(*)',
              hint: s.enterPhoneNumber,
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              prefix: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('+251', style: TextStyle(fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              validator: (v) => AuthValidators.phone(v, context.stringsNoListen),
            ),
            _field(
              field: 'email',
              label: s.emailAddressOptional,
              hint: s.enterEmailAddress,
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              validator: (v) =>
                  AuthValidators.email(v, context.stringsNoListen, optional: true),
            ),
            _field(
              field: 'password',
              label: '${s.password}(*)',
              icon: Icons.lock_outline,
              controller: _passwordController,
              isPassword: true,
              validator: (v) => AuthValidators.newPassword(v, context.stringsNoListen),
            ),
            _field(
              field: 'password_confirm',
              label: '${s.authRepeatPassword}(*)',
              icon: Icons.lock_outline,
              controller: _confirmPasswordController,
              isPassword: true,
              isLast: true,
              validator: (v) => AuthValidators.confirmPassword(
                  v, _passwordController.text, context.stringsNoListen),
            ),
            const SizedBox(height: 8),
            AuthButton(label: s.signup, loading: _loading, onPressed: _registerUser),
            const SizedBox(height: 6),
            Center(child: Text(s.authHaveAccount, style: const TextStyle(color: Colors.grey))),
            const SizedBox(height: 6),
            AuthButton(
              label: s.signin,
              outlined: true,
              onPressed: _loading ? null : () => context.go('/login'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        context.strings.footerTextRegister,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: Colors.black54),
      ),
    );
  }
}
