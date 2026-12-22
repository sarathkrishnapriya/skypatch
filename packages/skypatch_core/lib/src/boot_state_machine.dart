/// Shared client boot-safety state machine implemented identically across all 4 SDKs.
enum SkyPatchBootState {
  checkManifest,
  useCurrent,
  downloading,
  verifying,
  discard,
  staged,
  trialBoot,
  verifiedStable,
  autoRollback,
}

class BootStateSnapshot {
  const BootStateSnapshot({
    required this.state,
    this.activeReleaseId,
    this.previousReleaseId,
    this.pendingReleaseId,
    this.trialPending = false,
    this.lastError,
  });

  final SkyPatchBootState state;
  final String? activeReleaseId;
  final String? previousReleaseId;
  final String? pendingReleaseId;
  final bool trialPending;
  final String? lastError;

  BootStateSnapshot copyWith({
    SkyPatchBootState? state,
    String? activeReleaseId,
    String? previousReleaseId,
    String? pendingReleaseId,
    bool? trialPending,
    String? lastError,
    bool clearPending = false,
    bool clearError = false,
  }) {
    return BootStateSnapshot(
      state: state ?? this.state,
      activeReleaseId: activeReleaseId ?? this.activeReleaseId,
      previousReleaseId: previousReleaseId ?? this.previousReleaseId,
      pendingReleaseId: clearPending ? null : (pendingReleaseId ?? this.pendingReleaseId),
      trialPending: trialPending ?? this.trialPending,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}

/// Pure, testable state machine for safe OTA staging, verification, trial boot, and rollback.
class SkyPatchBootStateMachine {
  SkyPatchBootStateMachine({BootStateSnapshot? initial})
      : _snapshot = initial ??
            const BootStateSnapshot(state: SkyPatchBootState.checkManifest);

  BootStateSnapshot _snapshot;
  BootStateSnapshot get snapshot => _snapshot;

  BootStateSnapshot onNoUpdateOrOffline() {
    _snapshot = _snapshot.copyWith(
      state: SkyPatchBootState.useCurrent,
      clearError: true,
    );
    return _snapshot;
  }

  BootStateSnapshot onStartDownload(String releaseId) {
    _snapshot = _snapshot.copyWith(
      state: SkyPatchBootState.downloading,
      pendingReleaseId: releaseId,
      clearError: true,
    );
    return _snapshot;
  }

  BootStateSnapshot onDownloadComplete() {
    _snapshot = _snapshot.copyWith(state: SkyPatchBootState.verifying);
    return _snapshot;
  }

  BootStateSnapshot onVerificationFailed(String reason) {
    _snapshot = _snapshot.copyWith(
      state: SkyPatchBootState.discard,
      clearPending: true,
      lastError: reason,
    );
    return _snapshot;
  }

  BootStateSnapshot onVerificationSucceeded() {
    final pending = _snapshot.pendingReleaseId;
    if (pending == null) {
      return onVerificationFailed('No pending release to stage');
    }
    _snapshot = _snapshot.copyWith(
      state: SkyPatchBootState.staged,
      previousReleaseId: _snapshot.activeReleaseId,
      activeReleaseId: pending,
      trialPending: true,
      clearPending: true,
      clearError: true,
    );
    return _snapshot;
  }

  /// Called on app startup. If a trial boot never called `markHealthy()`, auto-rolls back.
  BootStateSnapshot onAppLaunch() {
    if (_snapshot.trialPending) {
      _snapshot = BootStateSnapshot(
        state: SkyPatchBootState.autoRollback,
        activeReleaseId: _snapshot.previousReleaseId,
        previousReleaseId: null,
        trialPending: false,
        lastError: 'Previous trial boot did not call markHealthy() before terminating',
      );
      return _snapshot;
    }
    _snapshot = _snapshot.copyWith(
      state: SkyPatchBootState.trialBoot,
      clearError: true,
    );
    return _snapshot;
  }

  /// Called 3–5 seconds after successful first frame.
  BootStateSnapshot markHealthy() {
    _snapshot = _snapshot.copyWith(
      state: SkyPatchBootState.verifiedStable,
      trialPending: false,
      clearError: true,
    );
    return _snapshot;
  }
}

