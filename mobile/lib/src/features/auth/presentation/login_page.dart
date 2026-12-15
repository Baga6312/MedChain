import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/features/auth/data/auth_repository.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/features/auth/presentation/auth_widgets.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    FocusScope.of(context).unfocus();
    // Best effort: Django remains the source of truth for demo accounts, so a
    // Firebase-only failure must not block a valid backend sign-in.
    if (FirebaseService.isAvailable) {
      try {
        await FirebaseAuthService().signInWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      } catch (error) {
        debugPrint('Firebase email sign-in skipped: ${firebaseErrorMessage(error)}');
      }
    }
    await ref.read(sessionProvider.notifier).login(
          email: _emailController.text,
          password: _passwordController.text,
        );
    if (!mounted) {
      return;
    }
    final error = ref.read(sessionProvider).error;
    if (error != null) {
      _showError(
        error is AuthException ? error.message : 'Unable to sign in. Please try again.',
      );
      return;
    }
    // Firestore is keyed by the Firebase UID. Backend demo accounts have no
    // Firebase counterpart, so create one after the authoritative login.
    if (FirebaseService.isAvailable &&
        FirebaseAuthService().currentUser == null) {
      try {
        await FirebaseAuthService().registerWithEmail(
          email: _emailController.text,
          password: _passwordController.text,
        );
      } catch (error) {
        debugPrint('Firebase account setup skipped: ${firebaseErrorMessage(error)}');
      }
    }
    if (!mounted) return;
    context.goNamed('home');
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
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
    final session = ref.watch(sessionProvider);
    final isLoading = session.isLoading;
    final error = session.error;
    final errorMessage = error is AuthException
        ? error.message
        : error == null
            ? null
            : 'Unable to sign in. Please try again.';
    return AuthShell(
      title: labels.welcomeBack,
      subtitle: labels.signInSubtitle,
      child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: authInput(labels.email, Icons.email_outlined),
                  validator: (value) =>
                      value == null || !value.contains('@') ? labels.enterValidEmail : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  obscureText: true,
                  decoration: authInput(labels.password, Icons.lock_outline),
                  validator: (value) =>
                      value == null || value.isEmpty ? labels.enterPassword : null,
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    errorMessage,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: isLoading ? null : _submit,
                  child: isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(labels.signIn),
                ),
                const SizedBox(height: 12),
                GoogleButton(onPressed: _googleSignIn, loading: isLoading),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => context.goNamed('register'),
                  child: Text(labels.noAccount),
                ),
              ],
            ),
          ),
    );
  }
}
