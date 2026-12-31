import 'package:flutter/foundation.dart';
import 'package:paperclip2/utils/logger.dart';

class RuntimeMetrics {
  static final Logger _logger = Logger.forComponent('metrics');
  static final Map<String, num> _counters = <String, num>{};
  static final Map<String, num> _gauges = <String, num>{};

  static void _inc(String key, [num by = 1]) {
    _counters.update(key, (v) => v + by, ifAbsent: () => by);
  }

  static void _setGauge(String key, num value) {
    _gauges[key] = value;
  }

  // Ticks
  static void recordTick({required int driftMs, required int durationMs}) {
    _inc('tick.count');
    _setGauge('tick.last.driftMs', driftMs);
    _setGauge('tick.last.durationMs', durationMs);
    if (kDebugMode) {
      // Lightweight structured log
      _logger.debug('[metrics] tick driftMs=$driftMs durationMs=$durationMs');
    }
  }

  static void recordRecoverOffline({required int durationMs, required bool didSimulate}) {
    _inc('recoverOffline.count');
    if (didSimulate) _inc('recoverOffline.simulated');
    _setGauge('recoverOffline.last.durationMs', durationMs);
    _setGauge('recoverOffline.last.didSimulate', didSimulate ? 1 : 0);
    if (kDebugMode) {
      _logger.debug('[metrics] recoverOffline durationMs=$durationMs didSimulate=$didSimulate');
    }
  }

  // Autosave
  static void recordAutosaveTriggered() {
    _inc('autosave.triggered');
    if (kDebugMode) {
      _logger.debug('[metrics] autosave triggered');
    }
  }

  static void recordAutosaveCompleted({required int durationMs, required bool success}) {
    _inc('autosave.completed');
    if (!success) _inc('autosave.errors');
    _setGauge('autosave.last.durationMs', durationMs);
    _setGauge('autosave.last.success', success ? 1 : 0);
    if (kDebugMode) {
      _logger.debug('[metrics] autosave completed durationMs=$durationMs success=$success');
    }
  }

}
