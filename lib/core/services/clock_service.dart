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

