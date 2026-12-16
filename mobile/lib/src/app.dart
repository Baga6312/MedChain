import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:medchain_mobile/l10n/generated/app_localizations.dart';
import 'package:medchain_mobile/src/features/admin/presentation/admin_page.dart';
import 'package:medchain_mobile/src/features/assistant/presentation/ai_assistant_page.dart';
import 'package:medchain_mobile/src/features/appointments/presentation/appointments_page.dart';
import 'package:medchain_mobile/src/features/auth/presentation/login_page.dart';
import 'package:medchain_mobile/src/features/auth/presentation/register_page.dart';
import 'package:medchain_mobile/src/features/auth/presentation/session_provider.dart';
import 'package:medchain_mobile/src/features/catalog/data/catalog_repository.dart';
import 'package:medchain_mobile/src/features/catalog/presentation/doctors_page.dart';
import 'package:medchain_mobile/src/features/catalog/presentation/patients_page.dart';
import 'package:medchain_mobile/src/features/catalog/presentation/records_page.dart';
import 'package:medchain_mobile/src/features/home/presentation/home_page.dart';
import 'package:medchain_mobile/src/features/notifications/presentation/notifications_page.dart';
import 'package:medchain_mobile/src/features/profile/presentation/profile_page.dart';
import 'package:medchain_mobile/src/features/settings/presentation/settings_page.dart';
import 'package:medchain_mobile/src/features/splash/presentation/splash_page.dart';
import 'package:medchain_mobile/src/features/treatments/presentation/treatments_page.dart';
import 'package:medchain_mobile/src/shared/locale/locale_provider.dart';
import 'package:medchain_mobile/src/shared/services/push_service.dart';
import 'package:medchain_mobile/src/shared/theme/theme_provider.dart';

class MedChainApp extends ConsumerWidget {
  const MedChainApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);

    final router = GoRouter(
      initialLocation: '/splash',
      redirect: (context, state) {
        final location = state.matchedLocation;
        if (location == '/splash' || session.isLoading) return null;
        final authenticated = session.valueOrNull != null;
        final isAuthRoute =
            location == '/login' || location == '/register';
        if (!authenticated && !isAuthRoute) return '/login';
        if (authenticated && isAuthRoute) return '/home';
        return null;
      },
      routes: [
        GoRoute(
          path: '/splash',
          name: 'splash',
          builder: (context, state) => const SplashPage(),
        ),
        GoRoute(
          path: '/login',
          name: 'login',
          builder: (context, state) => const LoginPage(),
        ),
        GoRoute(
          path: '/register',
          name: 'register',
          builder: (context, state) => const RegisterPage(),
        ),
        GoRoute(
          path: '/notifications',
          name: 'notifications',
          builder: (context, state) => const NotificationsPage(),
        ),
        GoRoute(
          path: '/assistant',
          name: 'assistant',
          builder: (context, state) => const AiAssistantPage(),
        ),
        GoRoute(
          path: '/settings',
          name: 'settings',
          builder: (context, state) => const SettingsPage(),
        ),
        GoRoute(
          path: '/admin',
          name: 'admin',
          builder: (context, state) => const AdminPage(),
        ),
        StatefulShellRoute.indexedStack(
          builder: (context, state, navigationShell) =>
              MainShell(navigationShell),
          branches: [
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/home',
                  name: 'home',
                  builder: (context, state) => const HomePage(),
                  routes: [
                    GoRoute(
                      path: 'treatments',
                      name: 'treatments',
                      builder: (context, state) => const TreatmentsPage(),
                    ),
                    GoRoute(
                      path: 'records',
                      name: 'records',
                      builder: (context, state) => const RecordsPage(),
                      routes: [
                        GoRoute(
                          path: ':id',
                          name: 'recordDetail',
                          builder: (context, state) => RecordDetailPage(
                            recordId: state.pathParameters['id'] ?? '',
                            record: state.extra as MedicalRecord?,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/appointments',
                  name: 'appointments',
                  builder: (context, state) => const AppointmentsPage(),
                  routes: [
                    GoRoute(
                      path: 'new',
                      name: 'newAppointment',
                      builder: (context, state) => const NewAppointmentPage(),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/doctors',
                  name: 'doctors',
                  builder: (context, state) {
                    final isDoctor = ref.watch(sessionProvider).valueOrNull?.role == 'doctor';
                    return isDoctor ? const PatientsPage() : const DoctorsPage();
                  },
                  routes: [
                    GoRoute(
                      path: ':id',
                      name: 'doctorDetail',
                      builder: (context, state) => DoctorDetailPage(
                        doctorId: state.pathParameters['id'] ?? '',
                        doctor: state.extra as Doctor?,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: '/profile',
                  name: 'profile',
                  builder: (context, state) => const ProfilePage(),
                ),
              ],
            ),
          ],
        ),
      ],
    );

    // Deep links from push notifications need access to the active router.
    PushNotificationService.router = router;

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'MedChain',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0553B1)),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF38BDF8),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      routerConfig: router,
    );
  }
}

class MainShell extends ConsumerWidget {
  const MainShell(this.navigationShell, {super.key});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labels = AppLocalizations.of(context)!;
    final isDoctor = ref.watch(sessionProvider).valueOrNull?.role == 'doctor';
    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        currentIndex: navigationShell.currentIndex,
        onTap: (index) => navigationShell.goBranch(
          index,
          initialLocation: index == navigationShell.currentIndex,
        ),
        items: [
          BottomNavigationBarItem(
            icon: const Icon(Icons.home_outlined),
            label: labels.home,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.calendar_month_outlined),
            label: labels.appointments,
          ),
          BottomNavigationBarItem(
            icon: Icon(isDoctor ? Icons.people_outline : Icons.medical_information_outlined),
            label: isDoctor ? labels.patients : labels.doctors,
          ),
          BottomNavigationBarItem(
            icon: const Icon(Icons.person_outline),
            label: labels.profile,
          ),
        ],
      ),
    );
  }
}
