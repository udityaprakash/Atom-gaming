import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/analytics/presentation/analytics_screen.dart';
import '../../features/access/presentation/screens/access_revoked_screen.dart';
import '../../features/access/providers/access_provider.dart';
import '../../features/auth/models/auth_user.dart';
import '../../features/auth/presentation/screens/email_otp_verification_screen.dart';
import '../../features/auth/presentation/screens/forgot_password_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/merchant_profile_screen.dart';
import '../../features/auth/presentation/screens/otp_verification_screen.dart';
import '../../features/auth/presentation/screens/signup_screen.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/customers/presentation/customers_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/games/presentation/games_screen.dart';
import '../../features/reservations/presentation/reservations_screen.dart';
import '../../features/rooms/presentation/rooms_screen.dart';
import '../../features/sessions/presentation/sessions_screen.dart';
import '../../features/settings/presentation/business_profile_screen.dart';
import '../../features/settings/presentation/data_management_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../shared/widgets/app_scaffold.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

class AuthRouterListenable extends ChangeNotifier {
  final Ref _ref;
  bool? _lastIsAuthenticated;
  bool? _lastIsInitialized;
  bool? _lastIsRevoked;

  AuthRouterListenable(this._ref) {
    _ref.listen<AuthState>(
      authNotifierProvider,
      (previous, next) {
        if (_lastIsAuthenticated != next.isAuthenticated ||
            _lastIsInitialized != next.isInitialized) {
          _lastIsAuthenticated = next.isAuthenticated;
          _lastIsInitialized = next.isInitialized;
          notifyListeners();
        }
      },
    );
    _ref.listen<bool>(
      accessNotifierProvider.select((s) => s.entitlements.isRevoked),
      (previous, next) {
        if (_lastIsRevoked != next) {
          _lastIsRevoked = next;
          notifyListeners();
        }
      },
    );
  }
}

final authRouterListenableProvider = Provider<AuthRouterListenable>((ref) {
  return AuthRouterListenable(ref);
});

final appRouterProvider = Provider<GoRouter>((ref) {
  final authNotifier = ref.watch(authRouterListenableProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    refreshListenable: authNotifier,
    initialLocation: '/',
    redirect: (context, state) {
      final authState = ref.read(authNotifierProvider);
      if (!authState.isInitialized) return null;

      final loc = state.matchedLocation;
      final isAuthRoute = loc == '/login' ||
          loc == '/signup' ||
          loc == '/verify-otp' ||
          loc == '/forgot-password' ||
          loc == '/reset-password';

      // Not authenticated -> force login screen unless already on an auth route
      if (!authState.isAuthenticated) {
        return isAuthRoute ? null : '/login';
      }

      // Authenticated -> block all routes if account access is revoked
      final isRevoked =
          ref.read(accessNotifierProvider).entitlements.isRevoked;
      if (isRevoked) {
        return loc == '/revoked' ? null : '/revoked';
      }

      if (loc == '/revoked' || isAuthRoute) {
        return '/';
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/revoked',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const AccessRevokedScreen(),
      ),
      // Authentication Routes
      GoRoute(
        path: '/login',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/signup',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: '/verify-otp',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => EmailOtpVerificationScreen(
          initialEmail: state.uri.queryParameters['email'],
          initialOtpTimer: state.extra is OtpTimer ? state.extra as OtpTimer : null,
        ),
      ),
      GoRoute(
        path: '/forgot-password',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => OtpVerificationScreen(
          initialEmail: state.uri.queryParameters['email'],
          initialOtpTimer: state.extra is OtpTimer ? state.extra as OtpTimer : null,
        ),
      ),
      GoRoute(
        path: '/profile',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const MerchantProfileScreen(),
      ),

      // Standalone Full-screen Pages
      GoRoute(
        path: '/customers',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const CustomersScreen(),
      ),
      GoRoute(
        path: '/games',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const GamesScreen(),
      ),
      GoRoute(
        path: '/reservations',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const ReservationsScreen(),
      ),
      GoRoute(
        path: '/backup',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const DataManagementScreen(),
      ),
      GoRoute(
        path: '/business-profile',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const BusinessProfileScreen(),
      ),

      // Main Navigation Shell (IndexedStack)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppScaffold(navigationShell: navigationShell);
        },
        branches: [
          // Tab 1: Dashboard
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          // Tab 2: Rooms Management
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/rooms',
                builder: (context, state) => const RoomsScreen(),
              ),
            ],
          ),
          // Tab 3: Sessions & History
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/sessions',
                builder: (context, state) => const SessionsScreen(),
              ),
            ],
          ),
          // Tab 4: Analytics
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/analytics',
                builder: (context, state) => const AnalyticsScreen(),
              ),
            ],
          ),
          // Tab 5: Settings
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                builder: (context, state) => const SettingsScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});

// Fallback static router for backward compatibility with tests
final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/login',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/signup',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const SignupScreen(),
    ),
    GoRoute(
      path: '/verify-otp',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => EmailOtpVerificationScreen(
        initialEmail: state.uri.queryParameters['email'],
        initialOtpTimer: state.extra is OtpTimer ? state.extra as OtpTimer : null,
      ),
    ),
    GoRoute(
      path: '/forgot-password',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ForgotPasswordScreen(),
    ),
    GoRoute(
      path: '/reset-password',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => OtpVerificationScreen(
        initialEmail: state.uri.queryParameters['email'],
        initialOtpTimer: state.extra is OtpTimer ? state.extra as OtpTimer : null,
      ),
    ),
    GoRoute(
      path: '/profile',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const MerchantProfileScreen(),
    ),
    GoRoute(
      path: '/customers',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const CustomersScreen(),
    ),
    GoRoute(
      path: '/games',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const GamesScreen(),
    ),
    GoRoute(
      path: '/reservations',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const ReservationsScreen(),
    ),
    GoRoute(
      path: '/backup',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const DataManagementScreen(),
    ),
    GoRoute(
      path: '/business-profile',
      parentNavigatorKey: rootNavigatorKey,
      builder: (context, state) => const BusinessProfileScreen(),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppScaffold(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const DashboardScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/rooms',
              builder: (context, state) => const RoomsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/sessions',
              builder: (context, state) => const SessionsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/analytics',
              builder: (context, state) => const AnalyticsScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);
