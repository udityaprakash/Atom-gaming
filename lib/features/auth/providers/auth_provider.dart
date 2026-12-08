import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/database/database_provider.dart';
import '../data/auth_repository.dart';
import '../models/auth_user.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return AuthRepository(db);
});

class AuthState {
  final bool isAuthenticated;
  final bool isLoading;
  final AuthUser? user;
  final String? token;
  final String? errorMessage;
  final bool isInitialized;

  const AuthState({
    this.isAuthenticated = false,
    this.isLoading = false,
    this.user,
    this.token,
    this.errorMessage,
    this.isInitialized = false,
  });

  AuthState copyWith({
    bool? isAuthenticated,
    bool? isLoading,
    AuthUser? user,
    String? token,
    String? errorMessage,
    bool? isInitialized,
  }) {
    return AuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isLoading: isLoading ?? this.isLoading,
      user: user ?? this.user,
      token: token ?? this.token,
      errorMessage: errorMessage,
      isInitialized: isInitialized ?? this.isInitialized,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  @override
  AuthState build() {
    return const AuthState();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);

  /// Check initial auth state from local storage on startup
  Future<void> checkAuth() async {
    try {
      final isLoggedIn = await _repo.isLoggedIn();
      if (isLoggedIn) {
        final user = await _repo.getStoredUser();
        final token = await _repo.getStoredToken();
        state = state.copyWith(
          isAuthenticated: true,
          user: user,
          token: token,
          isInitialized: true,
          errorMessage: null,
        );

        // Fetch fresh profile in background
        _repo.getMe().then((freshUser) {
          if (freshUser != null) {
            state = state.copyWith(user: freshUser);
          }
        }).catchError((_) {});
      } else {
        state = state.copyWith(
          isAuthenticated: false,
          user: null,
          token: null,
          isInitialized: true,
          errorMessage: null,
        );
      }
    } catch (_) {
      state = state.copyWith(isInitialized: true);
    }
  }

  /// Merchant Signup
  Future<({bool success, bool requiresOtpVerification, String email, OtpTimer? otpTimer, String message})> signup({
    required String ownerName,
    required String shopName,
    required String email,
    required String phoneNumber,
    required String verbalAddress,
    required double latitude,
    required double longitude,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repo.signup(
        ownerName: ownerName,
        shopName: shopName,
        email: email,
        phoneNumber: phoneNumber,
        verbalAddress: verbalAddress,
        latitude: latitude,
        longitude: longitude,
        password: password,
      );

      if (result.isVerified && result.auth != null) {
        state = state.copyWith(
          isLoading: false,
          isAuthenticated: true,
          user: result.user,
          token: result.auth!.token,
          errorMessage: null,
        );
        return (
          success: true,
          requiresOtpVerification: false,
          email: result.user.email,
          otpTimer: null,
          message: result.message,
        );
      }

      state = state.copyWith(
        isLoading: false,
        isAuthenticated: false,
        user: null,
        token: null,
        errorMessage: null,
      );
      return (
        success: true,
        requiresOtpVerification: true,
        email: result.user.email.isNotEmpty ? result.user.email : email.trim().toLowerCase(),
        otpTimer: result.otpTimer,
        message: result.message,
      );
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isLoading: false, errorMessage: cleanMsg);
      return (
        success: false,
        requiresOtpVerification: false,
        email: email.trim().toLowerCase(),
        otpTimer: null,
        message: cleanMsg,
      );
    }
  }

  /// Merchant Login
  Future<({bool success, bool requiresOtpVerification, String email, OtpTimer? otpTimer, String message})> login({
    required String email,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repo.login(
        email: email,
        password: password,
      );

      if (result.isVerified && result.auth != null) {
        state = state.copyWith(
          isLoading: false,
          isAuthenticated: true,
          user: result.user,
          token: result.auth!.token,
          errorMessage: null,
        );
        return (
          success: true,
          requiresOtpVerification: false,
          email: result.user.email,
          otpTimer: null,
          message: result.message,
        );
      }

      state = state.copyWith(
        isLoading: false,
        isAuthenticated: false,
        user: null,
        token: null,
        errorMessage: null,
      );
      return (
        success: true,
        requiresOtpVerification: true,
        email: result.user.email.isNotEmpty ? result.user.email : email.trim().toLowerCase(),
        otpTimer: result.otpTimer,
        message: result.message,
      );
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isLoading: false, errorMessage: cleanMsg);
      return (
        success: false,
        requiresOtpVerification: false,
        email: email.trim().toLowerCase(),
        otpTimer: null,
        message: cleanMsg,
      );
    }
  }

  /// Verify Email OTP (for Signup & Unverified Login)
  Future<({bool success, String message})> verifyOtp({
    required String email,
    required String otp,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repo.verifyOtp(email: email, otp: otp);
      state = state.copyWith(
        isLoading: false,
        isAuthenticated: true,
        user: result.user,
        token: result.auth.token,
        errorMessage: null,
      );
      return (success: true, message: result.message);
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isLoading: false, errorMessage: cleanMsg);
      return (success: false, message: cleanMsg);
    }
  }

  /// Resend Email Verification OTP
  Future<({bool success, OtpTimer? otpTimer, String message})> resendOtp(String email) async {
    state = state.copyWith(errorMessage: null);
    try {
      final result = await _repo.resendOtp(email);
      return (success: true, otpTimer: result.otpTimer, message: result.message);
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(errorMessage: cleanMsg);
      return (success: false, otpTimer: null, message: cleanMsg);
    }
  }

  /// Forgot Password - Send OTP
  Future<({bool success, OtpTimer? otpTimer, String message})> forgotPassword(String email) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final result = await _repo.forgotPassword(email);
      state = state.copyWith(isLoading: false, errorMessage: null);
      return (success: true, otpTimer: result.otpTimer, message: result.message);
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isLoading: false, errorMessage: cleanMsg);
      return (success: false, otpTimer: null, message: cleanMsg);
    }
  }

  /// Reset Password with OTP
  Future<({bool success, String message})> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final msg = await _repo.resetPassword(
        email: email,
        otp: otp,
        newPassword: newPassword,
      );
      state = state.copyWith(isLoading: false, errorMessage: null);
      return (success: true, message: msg);
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isLoading: false, errorMessage: cleanMsg);
      return (success: false, message: cleanMsg);
    }
  }

  /// Refresh merchant profile from server
  Future<({bool success, String message})> refreshProfile() async {
    try {
      final fresh = await _repo.getMeWithMessage();
      if (fresh != null) {
        state = state.copyWith(user: fresh.user);
        return (success: true, message: fresh.message);
      }
      return (success: false, message: 'No active session to refresh.');
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      return (success: false, message: cleanMsg);
    }
  }

  /// Clear transient error message
  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  /// Logout merchant (database preserved)
  Future<void> logout() async {
    await _repo.logout();
    state = const AuthState(isInitialized: true, isAuthenticated: false);
  }

  /// Request account deletion on backend and clear local session
  Future<({bool success, String message})> deleteAccount() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final msg = await _repo.deleteAccount();
      state = const AuthState(isInitialized: true, isAuthenticated: false);
      return (success: true, message: msg);
    } catch (e) {
      final cleanMsg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(isLoading: false, errorMessage: cleanMsg);
      return (success: false, message: cleanMsg);
    }
  }
}

final authNotifierProvider =
    NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
