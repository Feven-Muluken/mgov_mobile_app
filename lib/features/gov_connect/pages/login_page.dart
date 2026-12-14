import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mgov_apps/core/auth/user_session.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';
import 'package:mgov_apps/core/widgets/auth_widgets.dart';
import 'package:mgov_apps/features/gov_connect/core/api_service.dart';
import 'package:mgov_apps/features/gov_connect/core/auth_validators.dart';
import 'package:mgov_apps/features/gov_connect/pages/forget_password_page.dart';
import 'package:mgov_apps/modules/notifications/notification_service.dart';

class SignInPage extends StatefulWidget {
  const SignInPage({super.key});

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> with TickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  late final TabController _mainTabController;
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _loading = false;

  /// After the first attempt, messages update while the user types.
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _mainTabController = TabController(length: 2, vsync: this);
    _mainTabController.addListener(() {
      if (_mainTabController.indexIsChanging) return;
      // A user name is not an email, so start the field again.
      setState(_usernameController.clear);
    });
  }

  @override
  void dispose() {
    _mainTabController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _loginUser() async {
    if (_loading) return;
    setState(() => _submitted = true);
    if (!validateAndReveal(context, _formKey)) return;
    setState(() => _loading = true);

    try {
      final response = await ApiService().login(
        username: _usernameController.text.trim(),
        password: _passwordController.text.trim(),
      );
      if (!mounted) return;

      final data = response.data;
      if (!response.success || data is! Map || data['access'] == null) {
        showAuthMessage(context, authFailureMessage(response, context.stringsNoListen));
        // The account exists and the password was right, but it is not active yet.
        if (data is Map && data['code'] == 'account_not_active' && data['verification_required'] == true) {
          await _offerPhoneVerification();
        }
        return;
      }

      await UserSession.saveLogin(
        accessToken: data['access'],
        refreshToken: data['refresh'],
        user: data['user'],
      );
      // Save this phone's push token on the backend for the user who just logged in
      NotificationService.registerTokenWithBackend();
      if (!mounted) return;
      showAuthMessage(context, context.stringsNoListen.success, success: true);
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) context.go('/home');
    } catch (e) {
      debugPrint('Sign in failed: $e');
      if (mounted) showAuthMessage(context, context.stringsNoListen.authSomethingWrong);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Not-active account: offer to verify the phone. The password typed to sign in is
  /// sent again, so a new code is only sent to the owner of the account.
  Future<void> _offerPhoneVerification() async {
    final verify = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.stringsNoListen.authVerifyPhoneTitle),
        content: Text(context.stringsNoListen.authVerifyPhoneBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.stringsNoListen.authNotNow)),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.stringsNoListen.authVerifyMyPhone)),
        ],
      ),
    );
    if (verify != true || !mounted) return;

    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();
    final api = ApiService();
    final sent = await api.resendActivationCode(username: username, password: password);
    if (!mounted) return;
    final phone = sent.data is Map ? (sent.data as Map)['phone_number']?.toString() : null;
    if (!sent.success || phone == null) {
      showAuthMessage(context, activationFailureMessage(sent, context.stringsNoListen));
      return;
    }
    final code = await showOtpDialog(
      context,
      onVerify: (code) async {
        final r = await api.verifyOtp(phone: phone, otp: code);
        if (r.success || !mounted) return null;
        return authFailureMessage(r, context.stringsNoListen);
      },
      onResend: () async {
        final r = await api.resendActivationCode(username: username, password: password);
        if (r.success || !mounted) return null;
        return activationFailureMessage(r, context.stringsNoListen);
      },
    );
    // Verified: the account is active now, so sign in with the same details.
    if (code != null && mounted) await _loginUser();
  }

  Future<void> _continueAsGuest() async {
    await UserSession.startGuest();
    if (mounted) context.go('/home');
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
              title: context.strings.signin,
              subtitle: context.strings.pleaseLogin,
            ),
            const SizedBox(height: 10),
            _buildMainTabBar(),
            _buildSignInForm(),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildMainTabBar() {
    Widget tab(IconData icon, String label) => Tab(
          height: 40,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 8),
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
            ],
          ),
        );
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 48),
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(24),
      ),
      child: TabBar(
        controller: _mainTabController,
        indicator: BoxDecoration(
          color: BrandColors.primary,
          borderRadius: BorderRadius.circular(24),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        dividerColor: Colors.transparent,
        splashBorderRadius: BorderRadius.circular(24),
        labelColor: Colors.white,
        unselectedLabelColor: Colors.black,
        tabs: [
          tab(Icons.phone, context.strings.phone),
          tab(Icons.email_outlined, context.strings.email),
        ],
      ),
    );
  }

  Widget _buildSignInForm() {
    final isEmailTab = _mainTabController.index == 1;
    const grey = TextStyle(color: Colors.grey);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 8),
      child: Form(
        key: _formKey,
        autovalidateMode:
            _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthTextField(
              // A new field per tab, so the other tab's message does not linger.
              key: ValueKey(isEmailTab),
              label: isEmailTab ? context.strings.email : context.strings.userName,
              hint: isEmailTab ? context.strings.enterEmailAddress : context.strings.enterUserName,
              icon: isEmailTab ? Icons.email_outlined : Icons.supervised_user_circle,
              controller: _usernameController,
              keyboardType: isEmailTab ? TextInputType.emailAddress : TextInputType.text,
              autofillHints: [isEmailTab ? AutofillHints.email : AutofillHints.username],
              validator: (value) => isEmailTab
                  ? AuthValidators.email(value, context.stringsNoListen)
                  : AuthValidators.requiredText(
                      value, context.stringsNoListen.authUserNameRequired),
            ),
            const SizedBox(height: 8),
            AuthTextField(
              label: context.strings.password,
              icon: Icons.lock_outline,
              controller: _passwordController,
              isPassword: true,
              autofillHints: const [AutofillHints.password],
              textInputAction: TextInputAction.done,
              onSubmitted: _loginUser,
              validator: (value) =>
                  AuthValidators.loginPassword(value, context.stringsNoListen),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const ForgetPasswordPage()),
                ),
                child: Text(
                  context.strings.forgotPassword,
                  style: const TextStyle(color: BrandColors.primary),
                ),
              ),
            ),
            const SizedBox(height: 4),
            AuthButton(label: context.strings.signin, loading: _loading, onPressed: _loginUser),
            const SizedBox(height: 4),
            Center(child: Text(context.strings.donothaveAccount, style: grey)),
            const SizedBox(height: 4),
            AuthButton(
              label: context.strings.signup,
              outlined: true,
              onPressed: _loading ? null : () => context.go('/register'),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                context.strings.orContinueWithLimitedFeatures,
                textAlign: TextAlign.center,
                style: grey,
              ),
            ),
            const SizedBox(height: 4),
            AuthButton(
              label: context.strings.continueAsGuest,
              outlined: true,
              onPressed: _loading ? null : _continueAsGuest,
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
        context.strings.footerText,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, color: Colors.black54),
      ),
    );
  }
}
