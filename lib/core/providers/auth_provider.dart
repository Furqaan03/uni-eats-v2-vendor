import 'dart:async';
import 'dart:developer' as developer;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:uuid/uuid.dart';

import '../../data/app_config.dart';
import '../../data/collection_name.dart';
import '../../data/firestore_service.dart';
import '../../data/models/add_address_model.dart';
import '../../data/models/owner_model.dart';
import '../../data/models/vendor_model.dart';

/// Thrown when a vendor signup tries to claim a restaurant another vendor
/// account already owns.
class RestaurantAlreadyClaimedException implements Exception {
  @override
  String toString() => 'This restaurant already has a vendor account.';
}

class VendorSession {
  final String email;
  final String restaurantId;
  final String restaurantName;
  final String restaurantLocation;

  const VendorSession({
    required this.email,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantLocation,
  });
}

/// Result of a Google sign-in attempt for the vendor app.
/// - [error] set: genuine failure.
/// - [pendingEmail] set (error null): this Google account has no vendor
///   record yet — caller should prompt for restaurant selection and call
///   [VendorAuthProvider.completeGoogleSignup].
/// - both null: signed in successfully, [VendorAuthProvider.session] is set.
class GoogleVendorSignInResult {
  final String? error;
  final String? pendingEmail;
  const GoogleVendorSignInResult({this.error, this.pendingEmail});
}

/// Result of verifying a phone OTP for the vendor app.
/// - [error] set: genuine failure (wrong/expired code, network).
/// - [needsApplication] true (error null): the number authenticated but has
///   no vendor account — vendor onboarding is application-based, so the caller
///   should route to "Apply for access".
/// - both falsy: signed in, [VendorAuthProvider.session] is set.
class VendorPhoneSignInResult {
  final String? error;
  final bool needsApplication;
  const VendorPhoneSignInResult({this.error, this.needsApplication = false});
}

/// Real Firebase Auth sign-in/sign-up for vendors, on the PRODUCTION schema:
/// the account profile lives at `owner/{uid}` (prod `OwnerModel` — no
/// password field; the original app persisted plaintext passwords here, which
/// this port removes) and the restaurant itself at `vendors/{vendorId}` with
/// `ownerId == uid`.
class VendorAuthProvider extends ChangeNotifier {
  VendorSession? _session;

  VendorSession? get session => _session;
  bool get isLoggedIn => _session != null;

  static bool _bootstrapped = false;

  /// Loads the prod `settings` docs the ported layer depends on (admin
  /// commission, document-verification flag, min amounts) — the original app
  /// did this in its global settings controller at startup.
  static Future<void> _ensureSettingsLoaded() async {
    if (_bootstrapped) return;
    _bootstrapped = true;
    final utils = FireStoreUtils();
    await utils.getSettings();
    await utils.getAdminCommission();
  }

  /// Loads owner + vendor prod docs and caches them in [Constant] the way the
  /// original app's login controller did. Returns null when no owner profile
  /// exists or the account is disabled (`active == false`).
  Future<VendorSession?> _loadSession(String uid, String fallbackEmail) async {
    await _ensureSettingsLoaded();
    var owner = await FireStoreUtils.getOwnerProfile(uid);
    // Legacy bridge: accounts created before the prod-schema refactor have a
    // v2-style `vendors/{uid}` doc but no `owner/{uid}` doc. Self-migrate to
    // the prod schema on first login so existing testers keep working.
    owner ??= await _migrateLegacyV2Account(uid, fallbackEmail);
    if (owner == null || owner.active != true) return null;

    VendorModel? vendor;
    if (owner.vendorId != null && owner.vendorId!.isNotEmpty) {
      vendor = await FireStoreUtils.getRestaurant(owner.vendorId!);
      if (vendor != null && vendor.active != true) return null;
    }
    return VendorSession(
      email: owner.email ?? fallbackEmail,
      restaurantId: owner.vendorId ?? '',
      restaurantName: vendor?.vendorName ?? '',
      restaurantLocation: vendor?.address?.getFullAddress() ?? '',
    );
  }

  /// Reads a pre-refactor v2 `vendors/{uid}` doc (shape: email/restaurantId/
  /// restaurantName/restaurantLocation) and, if found, creates the prod
  /// `owner/{uid}` + `vendors/{vendorId}` docs from it. Returns the new owner
  /// profile, or null when there is no legacy doc either.
  Future<OwnerModel?> _migrateLegacyV2Account(
      String uid, String fallbackEmail) async {
    try {
      final legacy = await FireStoreUtils.fireStore
          .collection(CollectionName.vendors)
          .doc(uid)
          .get();
      final data = legacy.data();
      // Prod vendor docs are keyed by vendor uuid and carry `vendorName`;
      // only treat this as a legacy doc if it has the old v2 shape.
      if (data == null || data['restaurantName'] == null) return null;

      await _createVendorAccount(
        uid: uid,
        email: (data['email'] as String?) ?? fallbackEmail,
        restaurantName: data['restaurantName'] as String? ?? '',
        restaurantLocation: data['restaurantLocation'] as String? ?? '',
        loginType: (data['authProvider'] as String?) ?? 'email',
      );
      developer.log('Migrated legacy v2 vendor account to prod schema');
      return FireStoreUtils.getOwnerProfile(uid);
    } on RestaurantAlreadyClaimedException {
      developer.log('Legacy migration skipped: restaurant already claimed');
      return null;
    } catch (e) {
      developer.log('Legacy account migration failed', error: e);
      return null;
    }
  }

  /// Creates the prod `owner/{uid}` profile plus its `vendors/{vendorId}`
  /// restaurant doc, mirroring the original signup controller's fields —
  /// minus the password it used to persist.
  ///
  /// Throws [RestaurantAlreadyClaimedException] when a vendor doc with the
  /// same (normalized) name already belongs to a different owner.
  Future<VendorSession> _createVendorAccount({
    required String uid,
    required String email,
    required String restaurantName,
    required String restaurantLocation,
    required String loginType,
  }) async {
    await _ensureSettingsLoaded();
    final existing = await FireStoreUtils.fireStore
        .collection(CollectionName.vendors)
        .where('vendorName', isEqualTo: restaurantName.trim())
        .limit(1)
        .get();
    if (existing.docs.isNotEmpty &&
        existing.docs.first.data()['ownerId'] != uid) {
      throw RestaurantAlreadyClaimedException();
    }

    final vendorId = existing.docs.isNotEmpty
        ? (existing.docs.first.data()['id'] as String? ??
            existing.docs.first.id)
        : const Uuid().v4();

    final vendor = VendorModel(
      id: vendorId,
      ownerId: uid,
      ownerFullName: '',
      vendorName: restaurantName.trim(),
      address: AddAddressModel(address: restaurantLocation.trim()),
      userType: Constant.restaurant,
      active: true,
      isOnline: false,
      isSelfDelivery: false,
      createdAt: Timestamp.now(),
    );

    final owner = OwnerModel(
      id: uid,
      vendorId: vendorId,
      firstName: '',
      lastName: '',
      email: email,
      loginType: loginType,
      profileImage: '',
      isOpen: false,
      fcmToken: '',
      createdAt: Timestamp.now(),
      active: true,
      walletAmount: '0.0',
      userType: Constant.owner,
      isVerified: !Constant.isDocumentVerificationEnable,
    );

    final vendorOk = await FireStoreUtils.updateRestaurant(vendor);
    final ownerOk = await FireStoreUtils.updateOwner(owner);
    if (!vendorOk || !ownerOk) {
      throw Exception('Failed to create vendor account documents.');
    }

    return VendorSession(
      email: email,
      restaurantId: vendorId,
      restaurantName: restaurantName.trim(),
      restaurantLocation: restaurantLocation.trim(),
    );
  }

  /// Returns null on success, an error message on failure.
  Future<String?> signIn(String email, String password) async {
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final cred = await fb.FirebaseAuth.instance.signInWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );

      final session = await _loadSession(cred.user!.uid, normalizedEmail);
      if (session == null) {
        return 'No active vendor profile found for this account.';
      }
      _session = session;
      notifyListeners();
      return null;
    } on fb.FirebaseAuthException catch (e) {
      return (e.code == 'wrong-password' || e.code == 'invalid-credential')
          ? 'Invalid email or password.'
          : e.message ?? 'Could not sign in. Please try again.';
    } catch (e) {
      developer.log('signIn failed', error: e);
      return 'Could not sign in — check your connection and try again.';
    }
  }

  /// Creates a new vendor account via Firebase Auth plus its prod Firestore
  /// docs. Returns null on success, an error message on failure.
  /// [restaurantId] is accepted for UI compatibility but the canonical vendor
  /// id is generated server-shape (uuid) — prod vendor ids are uuids.
  Future<String?> signUp({
    required String email,
    required String password,
    required String restaurantId,
    required String restaurantName,
    required String restaurantLocation,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    try {
      final cred =
          await fb.FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      _session = await _createVendorAccount(
        uid: cred.user!.uid,
        email: normalizedEmail,
        restaurantName: restaurantName,
        restaurantLocation: restaurantLocation,
        loginType: 'email',
      );
      notifyListeners();
      return null;
    } on fb.FirebaseAuthException catch (e) {
      return e.code == 'email-already-in-use'
          ? 'An account with this email already exists.'
          : e.message ?? 'Could not create your account. Please try again.';
    } on RestaurantAlreadyClaimedException catch (e) {
      return e.toString();
    } catch (e) {
      developer.log('signUp failed', error: e);
      return 'Could not create your account — check your connection and try again.';
    }
  }

  /// Sends a password-reset email via Firebase Auth. Returns null on success,
  /// an error message on failure. (Firebase may report success even for an
  /// unknown email to prevent account enumeration — that's expected.)
  Future<String?> sendPasswordReset(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty) return 'Enter your email address first.';
    try {
      await fb.FirebaseAuth.instance
          .sendPasswordResetEmail(email: normalizedEmail);
      return null;
    } on fb.FirebaseAuthException catch (e) {
      if (e.code == 'invalid-email') return 'That email address looks invalid.';
      if (e.code == 'user-not-found') {
        return 'No account found for that email.';
      }
      return e.message ?? 'Could not send the reset email. Please try again.';
    } catch (e) {
      developer.log('sendPasswordReset failed', error: e);
      return 'Could not send the reset email — check your connection.';
    }
  }

  // ── Phone (SMS OTP) sign-in ────────────────────────────────────────────────
  // Firebase's verifyPhoneNumber is callback-based; we hold the verificationId
  // between "send code" and "verify code".
  String? _phoneVerificationId;

  /// Sends an SMS verification code to [phoneE164] (must be full +974… form).
  /// Returns null when the code is on its way, or an error message on failure.
  /// On some Android devices Firebase auto-retrieves the SMS and completes
  /// sign-in without a code — [onAutoVerified] fires in that case.
  Future<String?> sendPhoneOtp(
    String phoneE164, {
    void Function(VendorPhoneSignInResult result)? onAutoVerified,
  }) async {
    final completer = Completer<String?>();
    try {
      await fb.FirebaseAuth.instance.verifyPhoneNumber(
        phoneNumber: phoneE164,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (credential) async {
          final result = await _finishPhoneSignIn(credential);
          if (onAutoVerified != null) onAutoVerified(result);
        },
        verificationFailed: (e) {
          if (!completer.isCompleted) {
            completer.complete(e.code == 'invalid-phone-number'
                ? 'That phone number looks invalid.'
                : (e.message ?? 'Could not send the code. Please try again.'));
          }
        },
        codeSent: (verificationId, _) {
          _phoneVerificationId = verificationId;
          if (!completer.isCompleted) completer.complete(null);
        },
        codeAutoRetrievalTimeout: (verificationId) {
          _phoneVerificationId = verificationId;
        },
      );
      return completer.future;
    } catch (e) {
      developer.log('sendPhoneOtp failed', error: e);
      return 'Could not send the code — check your connection and try again.';
    }
  }

  /// Verifies the [smsCode] against the code we just sent and resolves the
  /// vendor session.
  Future<VendorPhoneSignInResult> verifyPhoneOtp(String smsCode) async {
    final vid = _phoneVerificationId;
    if (vid == null) {
      return const VendorPhoneSignInResult(
          error: 'Your code expired — request a new one.');
    }
    try {
      final credential = fb.PhoneAuthProvider.credential(
        verificationId: vid,
        smsCode: smsCode.trim(),
      );
      return _finishPhoneSignIn(credential);
    } on fb.FirebaseAuthException catch (e) {
      return VendorPhoneSignInResult(
          error: (e.code == 'invalid-verification-code')
              ? 'That code is incorrect. Please check and try again.'
              : (e.message ?? 'Could not verify the code. Please try again.'));
    } catch (e) {
      developer.log('verifyPhoneOtp failed', error: e);
      return const VendorPhoneSignInResult(
          error: 'Could not verify the code — check your connection.');
    }
  }

  Future<VendorPhoneSignInResult> _finishPhoneSignIn(
      fb.PhoneAuthCredential credential) async {
    try {
      final cred =
          await fb.FirebaseAuth.instance.signInWithCredential(credential);
      final session = await _loadSession(
          cred.user!.uid, cred.user!.email?.toLowerCase().trim() ?? '');
      if (session != null) {
        _session = session;
        _phoneVerificationId = null;
        notifyListeners();
        return const VendorPhoneSignInResult();
      }
      // Authenticated, but this number has no vendor account. Vendor access is
      // application-based, so send them to Apply rather than auto-creating one.
      return const VendorPhoneSignInResult(needsApplication: true);
    } on fb.FirebaseAuthException catch (e) {
      return VendorPhoneSignInResult(
          error: (e.code == 'invalid-verification-code')
              ? 'That code is incorrect. Please check and try again.'
              : (e.message ?? 'Could not verify the code. Please try again.'));
    }
  }

  /// Signs in with Google via real Firebase Auth.
  Future<GoogleVendorSignInResult> signInWithGoogle() async {
    try {
      final googleSignIn = GoogleSignIn();
      // Force the account chooser every time. Without this, a previously
      // authorized Google session is returned SILENTLY (no picker), so the
      // user is logged straight in with a stale account — the "random login"
      // when they tap the button and try to dismiss it.
      await googleSignIn.signOut();
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        return const GoogleVendorSignInResult(); // user cancelled
      }
      final googleAuth = await googleUser.authentication;
      final credential = fb.GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final cred =
          await fb.FirebaseAuth.instance.signInWithCredential(credential);
      final email = (cred.user!.email ?? googleUser.email).toLowerCase().trim();

      final session = await _loadSession(cred.user!.uid, email);
      if (session != null) {
        _session = session;
        notifyListeners();
        return const GoogleVendorSignInResult();
      }

      // New vendor signing in via Google for the first time — no account yet.
      return GoogleVendorSignInResult(pendingEmail: email);
    } catch (e) {
      developer.log('Google sign-in failed', error: e);
      return const GoogleVendorSignInResult(
          error: 'Google sign-in failed. Please try again.');
    }
  }

  /// Finishes account creation for a first-time Google vendor once they've
  /// picked which restaurant they manage. Must be called while the Google
  /// credential from [signInWithGoogle] is still the active Firebase Auth
  /// session.
  Future<String?> completeGoogleSignup({
    required String email,
    required String restaurantId,
    required String restaurantName,
    required String restaurantLocation,
  }) async {
    final user = fb.FirebaseAuth.instance.currentUser;
    if (user == null) return 'Your session expired — please sign in again.';
    try {
      _session = await _createVendorAccount(
        uid: user.uid,
        email: email,
        restaurantName: restaurantName,
        restaurantLocation: restaurantLocation,
        loginType: 'google',
      );
      notifyListeners();
      return null;
    } on RestaurantAlreadyClaimedException catch (e) {
      return e.toString();
    } catch (e) {
      developer.log('completeGoogleSignup failed', error: e);
      return 'Could not create your account — check your connection and try again.';
    }
  }

  /// Restores the session from Firebase Auth's own persisted login state
  /// (no plaintext credentials stored by this app). Returns the session on
  /// success, null otherwise.
  Future<VendorSession?> tryAutoSignIn() async {
    final user = fb.FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    try {
      final session =
          await _loadSession(user.uid, user.email?.toLowerCase().trim() ?? '');
      if (session != null) {
        _session = session;
        notifyListeners();
      }
      return session;
    } catch (e) {
      developer.log('tryAutoSignIn failed', error: e);
      return null;
    }
  }

  Future<void> signOut() async {
    _session = null;
    Constant.ownerModel = null;
    Constant.vendorModel = null;
    await fb.FirebaseAuth.instance.signOut();
    notifyListeners();
  }
}
