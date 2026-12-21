/// Explicitly typed result of a zero-auth public streak API check.
sealed class StreakCheckResult {
  const StreakCheckResult();
}

class StreakCheckSuccess extends StreakCheckResult {
  const StreakCheckSuccess({
    required this.isCompletedToday,
    this.summary,
    this.etag,
  });

  final bool isCompletedToday;
  final String? summary;
  final String? etag;
}

class StreakCheckNotModified extends StreakCheckResult {
  const StreakCheckNotModified({this.etag});

  final String? etag;
}

class StreakCheckRateLimited extends StreakCheckResult {
  const StreakCheckRateLimited({
    required this.message,
    this.retryAfter,
  });

  final String message;
  final Duration? retryAfter;
}

class StreakCheckError extends StreakCheckResult {
  const StreakCheckError(this.message);

  final String message;
}
