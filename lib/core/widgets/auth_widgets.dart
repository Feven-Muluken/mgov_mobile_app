import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mgov_apps/core/localization/language_provider.dart';
import 'package:mgov_apps/core/theme/brand_colors.dart';

/// The grey "English / አማርኛ" button.
class LanguageButton extends StatelessWidget {
  const LanguageButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.grey[200],
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        hoverColor: Colors.black.withValues(alpha: 0.08),
        onTap: () => context.languageProvider.toggleLanguage(),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.language, color: Colors.black54, size: 18),
              const SizedBox(width: 8),
              Text(
                context.currentLanguage.name,
                style: const TextStyle(color: Colors.black54),
              ),
              const Icon(Icons.arrow_drop_down, color: Colors.black54),
            ],
          ),
        ),
      ),
    );
  }
}

/// Language button, logo, title and subtitle at the top of the account screens.
class AuthHeader extends StatelessWidget {
  final String title;
  final String subtitle;

  /// Smaller logo and title, for screens with a long form.
  final bool compact;

  const AuthHeader({super.key, required this.title, required this.subtitle, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 4, 24, 0),
            child: Align(alignment: Alignment.centerRight, child: LanguageButton()),
          ),
          if (!compact) const SizedBox(height: 12),
          Image.asset('assets/images/logo.png', height: compact ? 130 : 160),
          SizedBox(height: compact ? 0 : 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: compact ? 28 : 32,
              fontWeight: FontWeight.bold,
              color: BrandColors.dark,
            ),
          ),
          SizedBox(height: compact ? 2 : 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: compact ? 15 : 16, color: Colors.black54),
            ),
          ),
        ],
      ),
    );
  }
}

/// A labelled grey text field. Password fields get a show/hide button.
class AuthTextField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final String? Function(String?) validator;
  final IconData? icon;
  final Widget? prefix;
  final bool isPassword;
  final TextInputType? keyboardType;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;

  /// A complaint from the server, shown until the user edits the field.
  final String? serverError;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  const AuthTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.validator,
    this.hint,
    this.icon,
    this.prefix,
    this.isPassword = false,
    this.keyboardType,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.serverError,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  State<AuthTextField> createState() => _AuthTextFieldState();
}

class _AuthTextFieldState extends State<AuthTextField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    final prefix = widget.prefix ??
        (widget.icon == null
            ? null
            : Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Icon(widget.icon, color: Colors.grey[600]),
              ));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.label,
          style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: widget.controller,
          validator: widget.validator,
          forceErrorText: widget.serverError,
          onChanged: widget.onChanged,
          onFieldSubmitted: (_) => widget.onSubmitted?.call(),
          obscureText: widget.isPassword && _hidden,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          autofillHints: widget.autofillHints,
          autocorrect: false,
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            filled: true,
            fillColor: Colors.grey[200],
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            hintText: widget.hint,
            errorMaxLines: 3,
            prefixIcon: prefix,
            suffixIcon: widget.isPassword
                ? Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: IconButton(
                      icon: Icon(
                        _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                        color: Colors.grey[600],
                      ),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// The account screens' main (filled) or secondary (outlined) button. While
/// [loading] it shows a spinner and ignores taps, so a form is not sent twice.
class AuthButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool outlined;

  const AuthButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.outlined = false,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    const padding = EdgeInsets.symmetric(vertical: 12);
    final child = loading
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, color: outlined ? BrandColors.primary : Colors.white),
          );
    if (outlined) {
      return OutlinedButton(
        onPressed: loading ? null : onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          padding: padding,
          side: const BorderSide(color: BrandColors.primary),
          shape: shape,
        ),
        child: child,
      );
    }
    return ElevatedButton(
      onPressed: loading ? null : onPressed,
      style: ElevatedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        padding: padding,
        backgroundColor: BrandColors.primary,
        disabledBackgroundColor: BrandColors.border,
        shape: shape,
      ),
      child: child,
    );
  }
}

/// Red (or green) message at the bottom of the screen; replaces any earlier one.
void showAuthMessage(BuildContext context, String message, {bool success = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: success ? Colors.green.shade700 : Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: success ? 2 : 4),
      ),
    );
}

/// Validates the form. When something is wrong, scrolls to the first bad field
/// and says so.
bool validateAndReveal(BuildContext context, GlobalKey<FormState> formKey) {
  final invalid = formKey.currentState!.validateGranularly();
  if (invalid.isEmpty) {
    FocusScope.of(context).unfocus();
    return true;
  }
  double top(FormFieldState<Object?> field) =>
      (field.context.findRenderObject() as RenderBox).localToGlobal(Offset.zero).dy;
  final first = invalid.reduce((a, b) => top(a) <= top(b) ? a : b);
  Scrollable.ensureVisible(
    first.context,
    alignment: 0.2,
    duration: const Duration(milliseconds: 300),
  );
  showAuthMessage(context, context.stringsNoListen.authFixFields);
  return false;
}

/// Asks for the 6-digit code. [onVerify] and [onResend] return an error message,
/// or null on success. Resolves to the code once it is accepted, or null if the
/// user closes the dialog.
Future<String?> showOtpDialog(
  BuildContext context, {
  required Future<String?> Function(String code) onVerify,
  required Future<String?> Function() onResend,
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _OtpDialog(onVerify: onVerify, onResend: onResend),
  );
}

class _OtpDialog extends StatefulWidget {
  final Future<String?> Function(String code) onVerify;
  final Future<String?> Function() onResend;

  const _OtpDialog({required this.onVerify, required this.onResend});

  @override
  State<_OtpDialog> createState() => _OtpDialogState();
}

class _OtpDialogState extends State<_OtpDialog> {
  final TextEditingController _code = TextEditingController();
  Timer? _timer;
  int _wait = 30;
  bool _busy = false;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _startWait();
  }

  void _startWait() {
    _timer?.cancel();
    _wait = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (--_wait <= 0) timer.cancel();
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_busy) return;
    if (_code.text.length != 6) {
      setState(() => _error = context.stringsNoListen.authCodeIncomplete);
      return;
    }
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    final error = await widget.onVerify(_code.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, _code.text);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _error = _notice = null;
    });
    final error = await widget.onResend();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
      if (error == null) {
        _notice = context.stringsNoListen.authCodeSent;
        _startWait();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(s.confirmPhoneNumber),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(s.otpCodeMessage, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            TextField(
              controller: _code,
              autofocus: true,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              maxLength: 6,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: const TextStyle(fontSize: 22, letterSpacing: 10),
              decoration: InputDecoration(
                counterText: '',
                border: const OutlineInputBorder(),
                errorText: _error,
                errorMaxLines: 4,
                helperText: _notice,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _verify(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(s.authCancel),
        ),
        TextButton(
          onPressed: _busy || _wait > 0 ? null : _resend,
          child: Text(_wait > 0 ? s.authResendIn(_wait) : s.authResend),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _verify,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(s.verify),
        ),
      ],
    );
  }
}
