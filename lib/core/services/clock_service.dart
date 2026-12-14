/// Injectable time source so all business logic remains deterministic in tests.
abstract interface class ClockService {
  DateTime nowLocal();
  DateTime nowUtc();
}

/// Production wall-clock implementation.
class SystemClockService implements ClockService {
  const SystemClockService();

  @override
  DateTime nowLocal() => DateTime.now();

  @override
  DateTime nowUtc() => DateTime.now().toUtc();
}

/// Fixed clock for unit and widget testing.
class FixedClockService implements ClockService {
  FixedClockService(DateTime fixedLocal) : _fixedLocal = fixedLocal;

  DateTime _fixedLocal;

  void setNow(DateTime newLocal) {
    _fixedLocal = newLocal;
  }

  void advance(Duration duration) {
    _fixedLocal = _fixedLocal.add(duration);
  }

  @override
  DateTime nowLocal() => _fixedLocal;

  @override
  DateTime nowUtc() => _fixedLocal.toUtc();
}
