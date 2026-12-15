import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/features/auth/data/auth_repository.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/features/auth/presentation/auth_widgets.dart';

class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});

  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _firstName.dispose();
    _lastName.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _isSubmitting = true);
    try {
      // Best effort: the backend account is authoritative. A Firebase-only
      // failure (for example an email already used there) must not block it.
      if (FirebaseService.isAvailable) {
        try {
          await FirebaseAuthService().registerWithEmail(
            email: _email.text,
            password: _password.text,
          );
        } catch (error) {
          debugPrint('Firebase email registration skipped: ${firebaseErrorMessage(error)}');
        }
      }
      await ref.read(sessionProvider.notifier).register(
            email: _email.text,
            password: _password.text,
            firstName: _firstName.text,
            lastName: _lastName.text,
          );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account created. You can now sign in.')),
      );
      context.goNamed('login');
    } on AuthException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(firebaseErrorMessage(error))),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }

  }

  Future<void> _googleSignIn() async {
    if (FirebaseService.isAvailable) {
      try {
        await FirebaseAuthService().signInWithGoogle();
      } catch (error) {
        if (!mounted) return;
        await showAuthError(context, firebaseErrorMessage(error));
        return;
      }
    }
    await ref.read(sessionProvider.notifier).loginWithGoogle();
    if (!mounted) return;
    final error = ref.read(sessionProvider).error;
    if (error != null) {
      await showAuthError(
        context,
        error is AuthException ? error.message : 'Google sign-in failed.',
      );
      return;
    }
    context.goNamed('home');
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    return AuthShell(
      title: labels.createAccount,
      subtitle: labels.registerSubtitle,
      child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _firstName,
                decoration: authInput(labels.firstName, Icons.person_outline),
                validator: (value) => _required(value, labels.fieldRequired),
              ),
              TextFormField(
                controller: _lastName,
                decoration: authInput(labels.lastName, Icons.person_outline),
                validator: (value) => _required(value, labels.fieldRequired),
              ),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: authInput(labels.email, Icons.email_outlined),
                validator: (value) => value == null || !value.contains('@')
                    ? labels.enterValidEmail
                    : null,
              ),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: authInput(labels.password, Icons.lock_outline),
                validator: (value) => value == null || value.length < 8
                    ? labels.passwordTooShort
                    : null,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const CircularProgressIndicator()
                    : Text(labels.createAccount),
              ),
              const SizedBox(height: 12),
              GoogleButton(onPressed: _googleSignIn, loading: _isSubmitting),
              TextButton(
                onPressed: () => context.goNamed('login'),
                child: Text(labels.haveAccount),
              ),
            ],
          ),
        ),
    );
  }

  String? _required(String? value, String message) =>
      value == null || value.trim().isEmpty ? message : null;
}
