// Port of Telethon's _updates/messagebox.py - Update state synchronization.
import 'package:logging/logging.dart';

/// How long to wait without receiving updates before forcing a sync.
const int noUpdatesTimeout = 15 * 60; // 15 minutes in seconds

/// How long to wait for late updates before declaring a gap.
const double possibleGapTimeout = 0.5; // seconds

/// Maximum number of channel difference entries for bots.
const int botChannelDiffLimit = 100000;

/// Maximum number of channel difference entries for users.
const int userChannelDiffLimit = 100;

/// Represents PTS information from an update.
class PtsInfo {
  final int pts;
  final int ptsCount;
  final dynamic entry;

  PtsInfo(this.pts, this.ptsCount, this.entry);
}

/// Tracks the state of a single PTS entry.
class UpdateState {
  int pts;
  double deadline;

  UpdateState(this.pts, this.deadline);
}

/// Sentinel values for special entries.
class EntryAccount {
  const EntryAccount();
  @override
  String toString() => 'EntryAccount';
}

class EntrySecret {
  const EntrySecret();
  @override
  String toString() => 'EntrySecret';
}

/// Manages update state and gap detection, equivalent to Telethon's MessageBox.
class MessageBox {
  static const entryAccount = EntryAccount();
  static const entrySecret = EntrySecret();

  final Logger _log = Logger('MessageBox');
  final Map<dynamic, UpdateState> _states = {};
  final Map<dynamic, List<dynamic>> _possibleGaps = {};
  int seq = 0;
  DateTime date = DateTime.now();

  /// Load initial states.
  void load(List<(dynamic, int)> states, {int seq = 0, DateTime? date}) {
    this.seq = seq;
    this.date = date ?? DateTime.now();
    for (final (entry, pts) in states) {
      _states[entry] = UpdateState(pts, _nextDeadline());
    }
  }

  double _nextDeadline() {
    return DateTime.now().millisecondsSinceEpoch / 1000 + noUpdatesTimeout;
  }

  bool get isInitialized => _states.isNotEmpty;

  void setUpdateState(dynamic entry, int pts) {
    _states[entry] = UpdateState(pts, _nextDeadline());
  }

  int? getUpdateState(dynamic entry) => _states[entry]?.pts;

  /// Process an incoming update and check for gaps.
  void processUpdate(dynamic update, PtsInfo? ptsInfo) {
    if (ptsInfo == null) return;

    final entry = ptsInfo.entry;
    final currentState = _states[entry];

    if (currentState == null) {
      _states[entry] = UpdateState(ptsInfo.pts, _nextDeadline());
      return;
    }

    // Gap detected: remote PTS jumped ahead
    if (ptsInfo.pts - ptsInfo.ptsCount > currentState.pts) {
      _log.info(
        'Possible gap for $entry: expected ${currentState.pts}, got ${ptsInfo.pts} (count=${ptsInfo.ptsCount})',
      );
      _possibleGaps.putIfAbsent(entry, () => []).add(update);
      return;
    }

    if (ptsInfo.pts > currentState.pts) {
      currentState.pts = ptsInfo.pts;
      currentState.deadline = _nextDeadline();
    }
  }

  bool hasPossibleGaps() => _possibleGaps.isNotEmpty;

  Map<dynamic, List<dynamic>> get possibleGaps =>
      Map.unmodifiable(_possibleGaps);

  void clearGaps() => _possibleGaps.clear();

  /// Check if any entries have passed their deadline and need syncing.
  List<dynamic> getExpiredEntries() {
    final now = DateTime.now().millisecondsSinceEpoch / 1000;
    return _states.entries
        .where((e) => e.value.deadline <= now)
        .map((e) => e.key)
        .toList();
  }

  /// Reset deadline for an entry after successful sync.
  void resetDeadline(dynamic entry) {
    final state = _states[entry];
    if (state != null) {
      state.deadline = _nextDeadline();
    }
  }

  /// Get all current states as a list for persistence.
  List<(dynamic, int)> getStates() {
    return _states.entries.map((e) => (e.key, e.value.pts)).toList();
  }

  void clear() {
    _states.clear();
    _possibleGaps.clear();
    seq = 0;
  }
}
