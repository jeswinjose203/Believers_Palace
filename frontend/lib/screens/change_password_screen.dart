import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/firebase_app_config.dart';
import '../l10n/app_locale.dart';
import '../services/api_service.dart';
import '../widgets/user_error.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirmation = TextEditingController();
  final _code = TextEditingController();
  FirebaseAuth? _firebaseAuth;
  String? _challenge;
  String? _verificationId;
  String? _phone;
  PhoneAuthCredential? _automaticCredential;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _confirmation.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final newLength = utf8.encode(_new.text).length;
    if (_old.text.isEmpty || newLength < 8 || newLength > 72) {
      setState(
        () => _error = 'Enter your current password and a new password between 8 and 72 bytes.',
      );
      return;
    }
    if (_new.text != _confirmation.text) {
      setState(() => _error = 'The new passwords do not match.');
      return;
    }
    final options = FirebaseAppConfig.options;
    if (options == null) {
      setState(
        () => _error = 'Phone verification is unavailable on this device.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    final verification = Completer<String>();
    PhoneAuthCredential? automaticCredential;
    try {
      final result = await ref
          .read(apiServiceProvider)
          .startPasswordChange(_old.text);
      if (!mounted) return;
      setState(() {
        _challenge = null;
        _verificationId = null;
        _automaticCredential = null;
      });
      final firebase = FirebaseAuth.instanceFor(
        app: await FirebaseAppConfig.initialize(options),
      );
      if (!mounted) return;
      final verificationId = await Future.wait<Object?>([
        verification.future,
        firebase
            .verifyPhoneNumber(
              phoneNumber: result.phone,
              verificationCompleted: (credential) {
                if (verification.isCompleted) return;
                automaticCredential = credential;
                verification.complete(credential.verificationId ?? '');
              },
              verificationFailed: (error) {
                if (!verification.isCompleted)
                  verification.completeError(error);
              },
              codeSent: (id, _) {
                if (!verification.isCompleted) verification.complete(id);
              },
              codeAutoRetrievalTimeout: (id) {
                if (!verification.isCompleted) verification.complete(id);
              },
            )
            .then((_) => null),
      ], eagerError: true).timeout(const Duration(seconds: 90));
      if (!mounted) return;
      _code.clear();
      setState(() {
        _firebaseAuth = firebase;
        _challenge = result.challenge;
        _phone = result.phone;
        _verificationId = verificationId.first as String;
        _automaticCredential = automaticCredential;
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = userErrorMessage(
            error,
            fallback: 'Could not send a verification code. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyAndSave() async {
    final automatic = _automaticCredential;
    if (automatic == null && _code.text.length != 6) {
      setState(() => _error = 'Enter the six-digit verification code.');
      return;
    }
    final api = ref.read(apiServiceProvider);
    final firebase = _firebaseAuth!;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final credential =
          automatic ??
          PhoneAuthProvider.credential(
            verificationId: _verificationId!,
            smsCode: _code.text,
          );
      final result = await firebase.signInWithCredential(credential);
      final proof = await result.user?.getIdToken(true);
      if (!mounted) return;
      if (proof == null) throw StateError('Missing phone verification proof');
      await api.completePasswordChange(
        challenge: _challenge!,
        oldPassword: _old.text,
        newPassword: _new.text,
        firebaseIdToken: proof,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = userErrorMessage(
          error,
          fallback: 'Verification failed. Check the code or request a new one.',
        );
      });
    } finally {
      try {
        await firebase.signOut();
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _passwordField(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        enabled: !_busy,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(labelText: context.tr(label)),
      );

  @override
  Widget build(BuildContext context) {
    final verifying = _challenge != null;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Change password'))),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (!verifying) ...[
            _passwordField(_old, 'Current password'),
            _passwordField(_new, 'New password'),
            _passwordField(_confirmation, 'Re-enter new password'),
          ] else ...[
            Text(
              context.tr('Verify your phone number ending in {0}.', [
                _phone!.substring(_phone!.length - 4),
              ]),
            ),
            if (_automaticCredential == null)
              TextField(
                controller: _code,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: context.tr('Verification code'),
                ),
              ),
          ],
          if (_error case final error?)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                context.tr(error),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : (verifying ? _verifyAndSave : _sendCode),
            child: Text(
              context.tr(
                verifying
                    ? 'Verify and change password'
                    : 'Send verification code',
              ),
            ),
          ),
          if (verifying)
            TextButton(
              onPressed: _busy ? null : _sendCode,
              child: Text(context.tr('Request a new code')),
            ),
        ],
      ),
    );
  }
}
