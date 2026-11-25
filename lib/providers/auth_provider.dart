import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../services/storage_service.dart';
import '../core/network/api_client.dart';

class AuthState {
  final bool isLoading;
  final bool isLoggedIn;
  final UserModel? user;
  final String? errorMessage;

  AuthState({
    this.isLoading = false,
    this.isLoggedIn = false,
    this.user,
    this.errorMessage,
  });

  AuthState copyWith({
    bool? isLoading,
    bool? isLoggedIn,
    UserModel? user,
    String? errorMessage,
  }) {
    return AuthState(
      isLoading: isLoading ?? this.isLoading,
      isLoggedIn: isLoggedIn ?? this.isLoggedIn,
      user: user ?? this.user,
      errorMessage: errorMessage,
    );
  }
}

class AuthNotifier extends Notifier<AuthState> {
  final AuthService _authService = AuthService();
  final StorageService _storage = StorageService();

  @override
  AuthState build() {
    Future.microtask(() => checkInitialAuth());
    return AuthState(isLoading: true);
  }

  Future<void> checkInitialAuth() async {
    final loggedIn = _storage.isLoggedIn();
    final authId = _storage.getAuthId();

    if (loggedIn && authId != null) {
      final user = UserModel(
        id: authId,
        email: _storage.getEmail(),
        phone: _storage.getPhone(),
        firstName: _storage.getFirstName(),
        lastName: _storage.getLastName(),
        profilePic: _storage.getProfileImageUrl(),
        role: _storage.getRole(),
      );
      state = state.copyWith(isLoading: false, isLoggedIn: true, user: user);
    } else {
      state = state.copyWith(isLoading: false, isLoggedIn: false);
    }
  }

  Future<bool> login(String emailOrPhone, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final user = await _authService.login(
        emailOrPhone: emailOrPhone,
        password: password,
      );
      state = state.copyWith(isLoading: false, isLoggedIn: true, user: user);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      return false;
    }
  }

  Future<bool> register({
    required String firstName,
    required String lastName,
    required String email,
    required String phone,
    required String password,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final user = await _authService.register(
        firstName: firstName,
        lastName: lastName,
        email: email,
        phone: phone,
        password: password,
      );
      state = state.copyWith(isLoading: false, isLoggedIn: true, user: user);
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString().replaceFirst('Exception: ', ''),
      );
      return false;
    }
  }

  Future<bool> loginWithOAuth({
    required String token,
    required String authId,
    String? email,
    String? firstName,
    String? lastName,
    String? phoneNumber,
  }) async {
    state = state.copyWith(isLoading: true, errorMessage: null);

    try {
      // 1. Validate JWT structure and expiration
      final exp = getJwtExpiration(token);
      if (exp == null) {
        throw Exception('Invalid token format received from OAuth broker.');
      }
      if (exp.isBefore(DateTime.now())) {
        throw Exception('OAuth token has expired.');
      }

      // 2. Extract role claim from JWT if available
      final jwtPayload = getJwtPayload(token);
      final jwtRole = jwtPayload?['roleCode']?.toString() ??
          jwtPayload?['role']?.toString();

      // 3. Register / link user with ReNote backend via POST /api/users/create-user
      // Do not save token or mark user logged in if server creation fails!
      final createResult = await _authService.createUserWithOAuth(
        token: token,
        authId: authId,
        firstName: firstName,
        lastName: lastName,
        email: email,
        phoneNumber: phoneNumber,
      );

      final verifiedUserId = createResult['userId'] as String;
      final resData = (createResult['data'] as Map<String, dynamic>?) ?? {};

      // 4. Resolve verified profile fields
      final verifiedAuthId = authId.isNotEmpty ? authId : verifiedUserId;
      final verifiedEmail = email ?? resData['email']?.toString();
      final verifiedFirstName = firstName ?? resData['firstName']?.toString();
      final verifiedLastName = lastName ?? resData['lastName']?.toString();
      final verifiedPhone = phoneNumber ??
          resData['phoneNumber']?.toString() ??
          resData['phone']?.toString();
      final verifiedRole = jwtRole ?? resData['role']?.toString() ?? 'USER';
      final verifiedPic = resData['profilePic']?.toString() ??
          resData['profileImageUrl']?.toString();

      // 5. Save access token (handle missing refreshToken safely as null - do not invent one)
      await _storage.saveTokens(
        accessToken: token,
        refreshToken: null,
      );

      // 6. Save verified user details into StorageService
      await _storage.saveUserData(
        authId: verifiedAuthId,
        userId: verifiedUserId,
        email: verifiedEmail,
        phone: verifiedPhone,
        firstName: verifiedFirstName,
        lastName: verifiedLastName,
        profileImageUrl: verifiedPic,
        role: verifiedRole,
      );

      // 7. Update AuthProvider state
      final user = UserModel(
        id: verifiedUserId,
        email: verifiedEmail,
        phone: verifiedPhone,
        firstName: verifiedFirstName,
        lastName: verifiedLastName,
        profilePic: verifiedPic,
        role: verifiedRole,
      );

      state = state.copyWith(
        isLoading: false,
        isLoggedIn: true,
        user: user,
      );

      return true;
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      state = state.copyWith(
        isLoading: false,
        isLoggedIn: false,
        errorMessage: msg,
      );
      return false;
    }
  }

  Future<void> logout() async {
    await _authService.logout();
    state = AuthState(isLoggedIn: false, user: null);
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);
