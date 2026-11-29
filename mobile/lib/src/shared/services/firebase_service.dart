import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'package:medchain_mobile/firebase_options.dart';

// Thin boundary around Firebase. Callers check isAvailable before using a
// Firebase product so the app still runs when no project is configured.
class FirebaseService {
  static Future<void> initialize() async {
    if (!DefaultFirebaseOptions.isConfigured) return;
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  }

  static bool get isAvailable => Firebase.apps.isNotEmpty;
}

class FirebaseAuthService {
  FirebaseAuth get _auth => FirebaseAuth.instance;

  Stream<User?> authStateChanges() => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<UserCredential> signInWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<UserCredential> registerWithEmail({
    required String email,
    required String password,
  }) {
    return _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  // Google signs in on the device first, then the Google credential is
  // exchanged for a Firebase session; no password is created or stored.
  Future<UserCredential> signInWithGoogle({String? serverClientId}) async {
    // Web client ID registered in the Firebase project; required for Android.
    const defaultServerClientId = String.fromEnvironment(
      'GOOGLE_SERVER_CLIENT_ID',
      defaultValue:
          '375196121791-2ushk66d3d9rkakj0ei0jtf6vn57d27e.apps.googleusercontent.com',
    );
    final account =
        await GoogleSignIn(serverClientId: serverClientId ?? defaultServerClientId)
            .signIn();
    if (account == null) {
      throw FirebaseAuthException(
        code: 'google-sign-in-cancelled',
        message: 'Google Sign-In was cancelled.',
      );
    }
    final authentication = await account.authentication;
    final credential = GoogleAuthProvider.credential(
      idToken: authentication.idToken,
      accessToken: authentication.accessToken,
    );
    return _auth.signInWithCredential(credential);
  }

  Future<void> signOut() => _auth.signOut();
}

// Converts provider-specific failures to text suitable for a SnackBar.
String firebaseErrorMessage(Object error) {
  if (error is FirebaseAuthException) {
    return error.message ?? error.code;
  }
  return 'Unable to complete the request.';
}
