import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// How a biometric check ended.
enum BioOutcome {
  success,

  /// Cancelled, not recognised, or the prompt was dismissed: the resident can simply try again.
  cancelled,

  /// Too many tries for now.
  lockedOut,

  /// Biometrics stay locked until the phone is unlocked with its PIN / pattern.
  lockedOutLong,

  /// No hardware, nothing enrolled, or no screen lock any more.
  unavailable,
}

/// Fingerprint / face checks, behind an interface so tests can stand in for the phone.
abstract class BiometricService {
  /// True when the phone has biometric hardware with a fingerprint or face enrolled.
  Future<bool> available();

  /// Asks for a fingerprint or face (the phone's PIN / pattern is allowed as a fallback).
  Future<BioOutcome> authenticate(String reason);

  /// The phone's own PIN / pattern / password screen, without the fingerprint. [BioOutcome.unavailable]: no screen lock.
  Future<BioOutcome> devicePin(String reason);

  /// Remembers the phone's current fingerprints / faces for [id] (a society), to notice changes later.
  Future<void> createKey(String id);

  /// True if a fingerprint or face was added or removed since [createKey].
  Future<bool> changed(String id);

  Future<void> deleteKey(String id);
}

class DeviceBiometrics implements BiometricService {
  DeviceBiometrics();
  final _auth = LocalAuthentication();
  static const _key = MethodChannel('infrasure/biokey');

  @override
  Future<bool> available() async {
    try {
      return await _auth.canCheckBiometrics && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<BioOutcome> authenticate(String reason) async {
    try {
      // Not "persist across backgrounding": in local_auth_android 2.3.2 it opens a second prompt after a cancel
      // (flutter/flutter#191804). Face unlocks without an extra Confirm tap, like the phone's own lock screen.
      final ok = await _auth.authenticate(localizedReason: reason, sensitiveTransaction: false);
      return ok ? BioOutcome.success : BioOutcome.cancelled;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.temporaryLockout => BioOutcome.lockedOut,
        LocalAuthExceptionCode.biometricLockout => BioOutcome.lockedOutLong,
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable =>
          BioOutcome.unavailable,
        _ => BioOutcome.cancelled,
      };
    } catch (_) {
      return BioOutcome.cancelled;
    }
  }

  @override
  Future<BioOutcome> devicePin(String reason) async {
    try {
      final ok = await _key.invokeMethod<bool>('pin', {'reason': reason});
      return ok == null ? BioOutcome.unavailable : (ok ? BioOutcome.success : BioOutcome.cancelled);
    } catch (_) {
      return BioOutcome.cancelled;
    }
  }

  @override
  Future<void> createKey(String id) async {
    try {
      await _key.invokeMethod<bool>('create', {'id': id});
    } catch (_) {}
  }

  @override
  Future<bool> changed(String id) async {
    try {
      return await _key.invokeMethod<String>('state', {'id': id}) == 'changed';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> deleteKey(String id) async {
    try {
      await _key.invokeMethod<void>('delete', {'id': id});
    } catch (_) {}
  }
}
