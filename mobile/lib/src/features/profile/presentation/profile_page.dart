import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/data/auth_repository.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/shared/config/api_config.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/services/firestore_repository.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _firstName;
  late final TextEditingController _lastName;
  late final TextEditingController _phone;
  late final TextEditingController _address;
  bool _saving = false;
  bool _uploadingPhoto = false;
  String? _localPhotoPath;

  @override
  void initState() {
    super.initState();
    final user = ref.read(sessionProvider).valueOrNull;
    _firstName = TextEditingController(text: user?.firstName);
    _lastName = TextEditingController(text: user?.lastName);
    _phone = TextEditingController(text: user?.phone);
    _address = TextEditingController(text: user?.address);
  }

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    await ref.read(sessionProvider.notifier).updateProfile(
          firstName: _firstName.text,
          lastName: _lastName.text,
          phone: _phone.text,
          address: _address.text,
        );
    if (!mounted) return;
    final error = ref.read(sessionProvider).error;
    setState(() => _saving = false);
    if (error != null) {
      final labels = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error is AuthException ? error.message : labels.error)),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.updated)),
    );
    context.pop();
  }

  // Picks a local image, uploads to Firebase Storage when available, and
  // stores the resulting URL in the user's Firestore profile document.
  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1024, imageQuality: 85);
    if (picked == null || !mounted) return;
    setState(() => _uploadingPhoto = true);
    try {
      final localPath = await _persistLocally(picked);
      if (mounted) setState(() => _localPhotoPath = localPath);
      final uid = FirebaseAuthService().currentUser?.uid;
      if (uid != null && FirebaseService.isAvailable) {
        final storageRef = FirebaseStorage.instance.ref().child('users/$uid/avatar.jpg');
        await storageRef.putFile(File(picked.path), SettableMetadata(contentType: 'image/jpeg'));
        final url = await storageRef.getDownloadURL();
        await ref.read(firestoreRepositoryProvider).saveProfile(uid, {'avatarUrl': url});
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.updated)),
      );
    } catch (error) {
      if (!mounted) return;
      // Local copy is still shown; upload failure is surfaced but not fatal.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${AppLocalizations.of(context)!.error}: $error')),
      );
    } finally {
      if (mounted) setState(() => _uploadingPhoto = false);
    }
  }

  Future<String> _persistLocally(XFile picked) async {
    final dir = await getApplicationDocumentsDirectory();
    final target = File('${dir.path}/profile_avatar.jpg');
    return (await File(picked.path).copy(target.path)).path;
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    final user = ref.watch(sessionProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(labels.profile)),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Center(
              child: Stack(
                children: [
                  _ProfileAvatar(
                    _localPhotoPath ?? user?.avatarUrl ?? '',
                    user?.displayName ?? '',
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: IconButton.filled(
                      onPressed: _uploadingPhoto ? null : _pickPhoto,
                      icon: _uploadingPhoto
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.photo_camera),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Center(child: Text(user?.email ?? '', style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(height: 24),
            TextFormField(
              controller: _firstName,
              decoration: InputDecoration(labelText: labels.firstName),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _lastName,
              decoration: InputDecoration(labelText: labels.lastName),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: labels.phone),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _address,
              decoration: InputDecoration(labelText: labels.address),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const CircularProgressIndicator()
                  : Text(labels.save),
            ),
          ],
        ),
      ),
    );
  }

  String? _required(String? value) => value == null || value.trim().isEmpty
      ? AppLocalizations.of(context)!.fieldRequired
      : null;
}

class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar(this.path, this.name);

  final String path;
  final String name;

  @override
  Widget build(BuildContext context) {
    final isLocal = path.isNotEmpty && !path.startsWith('http') && !path.startsWith('/');
    final imageUrl = path.isEmpty
        ? null
        : path.startsWith('http')
            ? path
            : '${ApiConfig.baseUrl.replaceFirst('/api', '')}$path';
    final ImageProvider? provider = path.isEmpty
        ? null
        : isLocal
            ? FileImage(File(path))
            : NetworkImage(imageUrl!);
    return CircleAvatar(
      radius: 46,
      backgroundImage: provider,
      child: provider == null ? Text(name.isEmpty ? '?' : name.substring(0, 1).toUpperCase()) : null,
    );
  }
}
