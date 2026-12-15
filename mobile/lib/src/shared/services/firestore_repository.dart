import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/src/shared/services/firebase_service.dart';

final firestoreRepositoryProvider = Provider<FirestoreRepository>(
  (ref) => FirestoreRepository(),
);

// Firestore is the local mobile data store for appointments and notifications.
// Clinical records remain in the Django API; this repository only stores the
// mobile-specific workflow data.
class FirestoreRepository {
  CollectionReference<Map<String, dynamic>> _userCollection(
    String uid,
    String name,
  ) {
    return FirebaseFirestore.instance.collection('users').doc(uid).collection(name);
  }

  Future<void> saveAppointment({
    required String uid,
    required String doctorName,
    required String date,
    required String reason,
  }) async {
    await _userCollection(uid, 'appointments').add({
      'doctorName': doctorName,
      'date': date,
      'reason': reason,
      'status': 'confirmed',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> addNotification({
    required String uid,
    required String title,
    required String body,
    required String screen,
  }) async {
    await _userCollection(uid, 'notifications').add({
      'title': title,
      'body': body,
      'screen': screen,
      'read': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> appointments(String uid) {
    return _userCollection(uid, 'appointments')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> notifications(String uid) {
    return _userCollection(uid, 'notifications')
        .orderBy('createdAt', descending: true)
        .snapshots();
  }

  // Stores profile extras (avatar URL) in Firestore; backend remains source
  // of truth for identity fields.
  Future<void> saveProfile(String uid, Map<String, dynamic> data) {
    return FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .set(data, SetOptions(merge: true));
  }

  bool get isAvailable => FirebaseService.isAvailable;
}
