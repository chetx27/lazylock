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

    final body = jsonEncode({
      'query': _query,
      'variables': {
        'username': normalized,
        'limit': 15,
      },
    });

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        final response = await _httpClient
            .post(
              _graphqlUri,
              headers: const {
                'Content-Type': 'application/json',
                'Accept': 'application/json',
                'Referer': 'https://leetcode.com/',
              },
              body: body,
            )
            .timeout(timeout);

        if (response.statusCode == 429) {
          return const StreakCheckRateLimited(
            message: 'LeetCode rate-limited right now. Mark done manually.',
          );
        }

        if (response.statusCode >= 500 && attempt < maxRetries) {
          await _delayFn(Duration(milliseconds: 400 * (attempt + 1)));
          continue;
        }

        if (response.statusCode != 200) {
          return StreakCheckError(
            'LeetCode returned HTTP ${response.statusCode}. Mark done manually if solved.',
          );
        }

        return _parseGraphqlResponse(
          response.body,
          nowUtc: nowUtc,
        );
      } on TimeoutException {
        if (attempt < maxRetries) {
          await _delayFn(Duration(milliseconds: 400 * (attempt + 1)));
          continue;
        }
        return const StreakCheckError(
          'LeetCode timed out (8s). Mark done manually if solved.',
        );
      } on SocketException {
        return const StreakCheckError(
          'Offline — could not reach LeetCode. Mark done manually.',
        );
      } catch (_) {
        return const StreakCheckError(
          'Could not parse LeetCode response. Mark done manually.',
        );
      }
    }

    return const StreakCheckError(
      'LeetCode check unavailable. Mark done manually.',
    );
  }

  StreakCheckResult _parseGraphqlResponse(
    String rawBody, {
    required DateTime nowUtc,
  }) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! Map<String, dynamic>) {
      return const StreakCheckError('Unexpected LeetCode payload.');
    }

    final data = decoded['data'];
    if (data is! Map<String, dynamic>) {
      return const StreakCheckError(
        'LeetCode profile unavailable or schema changed.',
      );
    }

    final list = data['recentAcSubmissionList'];
    if (list == null) {
      return const StreakCheckSuccess(
        isCompletedToday: false,
        summary: 'No recent AC submissions found',
      );
    }
    if (list is! List) {
      return const StreakCheckError('Unexpected submissions format.');
    }

    for (final item in list) {
      if (item is! Map<String, dynamic>) continue;
      final rawTs = item['timestamp'];
      final tsSeconds = rawTs is int
          ? rawTs
          : int.tryParse(rawTs?.toString() ?? '');
      if (tsSeconds == null) continue;

      if (StreakResetCalculator.isLeetCodeSubmissionToday(
        unixSeconds: tsSeconds,
        nowUtc: nowUtc,
      )) {
        final title = item['title'] as String?;
        return StreakCheckSuccess(
          isCompletedToday: true,
          summary: title != null && title.isNotEmpty
              ? 'AC: $title'
              : 'AC verified today',
        );
      }
    }

    return const StreakCheckSuccess(
      isCompletedToday: false,
      summary: 'No AC yet today (UTC)',
    );
  }
}
