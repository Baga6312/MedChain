import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/shared/config/api_config.dart';
import 'package:medchain_mobile/src/shared/locale/locale_provider.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/theme/theme_provider.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final TextEditingController _apiUrl;

  @override
  void initState() {
    super.initState();
    _apiUrl = TextEditingController(text: ApiConfig.baseUrl);
  }

  @override
  void dispose() {
    _apiUrl.dispose();
    super.dispose();
  }

  Future<void> _saveApiUrl() async {
    await ApiConfig.setBaseUrl(_apiUrl.text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(AppLocalizations.of(context)!.updated)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labels = AppLocalizations.of(context)!;
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.canPop() ? context.pop() : context.go('/home'),
        ),
        title: Text(labels.settings),
      ),
      body: ListView(
        children: [
          SwitchListTile(
            title: Text(labels.darkTheme),
            value: themeMode == ThemeMode.dark,
            onChanged: (_) => ref.read(themeModeProvider.notifier).toggle(),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(labels.language),
          ),
          RadioGroup<String>(
            groupValue: locale.languageCode,
            onChanged: (value) {
              if (value != null) {
                ref.read(localeProvider.notifier).setLocale(Locale(value));
              }
            },
            child: Column(
              children: [
                for (final code in LocaleNotifier.supportedCodes)
                  RadioListTile<String>(
                    title: Text(_languageName(code)),
                    value: code,
                  ),
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              controller: _apiUrl,
              decoration: const InputDecoration(
                labelText: 'API base URL',
                helperText: 'Example: http://192.168.1.10:8000/api',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.url,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton(
              onPressed: _saveApiUrl,
              child: const Text('Save API URL'),
            ),
          ),
          if (ref.watch(sessionProvider).valueOrNull?.role == 'admin') ...[
            const Divider(),
            ListTile(
              leading: const Icon(Icons.admin_panel_settings_outlined),
              title: Text(labels.admin),
              onTap: () => context.go('/admin'),
            ),
          ],
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(labels.signOut),
            onTap: () async {
              if (FirebaseService.isAvailable) {
                await FirebaseAuthService().signOut();
              }
              await ref.read(sessionProvider.notifier).logout();
              if (context.mounted) context.go('/login');
            },
          ),
        ],
      ),
    );
  }

  String _languageName(String code) {
    if (code == 'fr') return 'Francais';
    if (code == 'ar') return 'العربية';
    return 'English';
  }
}
