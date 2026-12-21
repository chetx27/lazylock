import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lazylock/features/streaks/data/streak_check_result.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';

/// Zero-auth public GitHub Events REST client with ETag / 304 Not Modified
/// caching to protect the 60 req/hr unauthenticated rate limit.
class GitHubClient {
  GitHubClient({
    required http.Client httpClient,
    this.timeout = const Duration(seconds: 8),
    this.maxRetries = 1,
    Future<void> Function(Duration)? delayFn,
  })  : _httpClient = httpClient,
        _delayFn = delayFn ?? Future<void>.delayed;

  final http.Client _httpClient;
  final Duration timeout;
  final int maxRetries;
  final Future<void> Function(Duration) _delayFn;

  Future<StreakCheckResult> checkTodayPush({
    required String username,
    required DateTime nowLocal,
    String? previousEtag,
  }) async {
    final normalized = StreakResetCalculator.normalizeUsername(username);
    if (normalized == null) {
      return const StreakCheckError('No GitHub username set.');
    }

    final uri = Uri.parse(
      'https://api.github.com/users/${Uri.encodeComponent(normalized)}/events/public?per_page=30',
    );

