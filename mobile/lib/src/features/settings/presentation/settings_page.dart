import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/shared/locale/locale_provider.dart';
import 'package:medchain_mobile/src/shared/services/firebase_service.dart';
import 'package:medchain_mobile/src/shared/theme/theme_provider.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(labels.settings)),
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
          ListTile(
            leading: const Icon(Icons.admin_panel_settings_outlined),
            title: Text(labels.admin),
            onTap: () => context.go('/admin'),
          ),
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
