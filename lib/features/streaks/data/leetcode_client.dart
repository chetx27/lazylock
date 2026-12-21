import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lazylock/features/streaks/data/streak_check_result.dart';
import 'package:lazylock/features/streaks/domain/streak_reset_calculator.dart';

/// Zero-auth public LeetCode GraphQL client querying `recentAcSubmissionList`.
///
/// Only ever uses a public username — zero cookies, tokens, or passwords.
class LeetCodeClient {
  LeetCodeClient({
    required http.Client httpClient,
    this.timeout = const Duration(seconds: 8),
    this.maxRetries = 1,
    Future<void> Function(Duration)? delayFn,
  })  : _httpClient = httpClient,
        _delayFn = delayFn ?? Future<void>.delayed;

  static final Uri _graphqlUri = Uri.parse('https://leetcode.com/graphql');
  static const String _query = r'''
query recentAcSubmissions($username: String!, $limit: Int!) {
  recentAcSubmissionList(username: $username, limit: $limit) {
    title
    titleSlug
    timestamp
  }
}
''';

  final http.Client _httpClient;
  final Duration timeout;
  final int maxRetries;
  final Future<void> Function(Duration) _delayFn;

  Future<StreakCheckResult> checkTodayAc({
    required String username,
    required DateTime nowUtc,
  }) async {
    final normalized = StreakResetCalculator.normalizeUsername(username);
    if (normalized == null) {
      return const StreakCheckError('No LeetCode username set.');
    }

