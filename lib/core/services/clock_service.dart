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

