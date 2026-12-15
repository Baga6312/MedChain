import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:medchain_mobile/src/shared/network/api_client.dart';

class Doctor {
  const Doctor({required this.id, required this.name, required this.specialty, this.phone = '', this.avatarUrl = ''});

  factory Doctor.fromJson(Map<String, dynamic> json) => Doctor(
        id: json['id'] as int? ?? 0,
        name: json['name'] as String? ?? '',
        specialty: json['specialty'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        avatarUrl: json['avatar_url'] as String? ?? '',
      );

  final int id;
  final String name;
  final String specialty;
  final String phone;
  final String avatarUrl;

  @override
  bool operator ==(Object other) => other is Doctor && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

class MedicalRecord {
  const MedicalRecord({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
  });

  factory MedicalRecord.fromJson(Map<String, dynamic> json) => MedicalRecord(
        id: json['id'] as int? ?? 0,
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
        createdAt: json['created_at'] as String? ?? '',
      );

  final int id;
  final String title;
  final String content;
  final String createdAt;
}

class Patient {
  const Patient({required this.id, required this.name, required this.phone, this.avatarUrl = ''});

  factory Patient.fromJson(Map<String, dynamic> json) => Patient(
        id: json['id'] as int? ?? 0,
        name: json['name'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        avatarUrl: json['avatar_url'] as String? ?? '',
      );

  final int id;
  final String name;
  final String phone;
  final String avatarUrl;
}

class CatalogRepository {
  const CatalogRepository(this._client);

  final Dio _client;

  Future<List<Doctor>> doctors() async {
    final response = await _client.get<List<dynamic>>('/doctors/');
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Doctor.fromJson)
        .toList();
  }

  Future<List<MedicalRecord>> records() async {
    final response = await _client.get<List<dynamic>>('/medical-records/');
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(MedicalRecord.fromJson)
        .toList();
  }

  Future<List<Patient>> patients() async {
    final response = await _client.get<List<dynamic>>('/patients/');
    return (response.data ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Patient.fromJson)
        .toList();
  }
}

final catalogRepositoryProvider = Provider<CatalogRepository>(
  (ref) => CatalogRepository(ref.watch(apiClientProvider)),
);
