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

    final headers = <String, String>{
      'Accept': 'application/vnd.github+json',
      'User-Agent': 'LazyLock-Android/1.0',
      if (previousEtag != null && previousEtag.isNotEmpty)
        'If-None-Match': previousEtag,
    };

    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        final response = await _httpClient
            .get(uri, headers: headers)
            .timeout(timeout);

        if (response.statusCode == 304) {
          return StreakCheckNotModified(
            etag: response.headers['etag'] ?? previousEtag,
          );
        }

        if (response.statusCode == 403 || response.statusCode == 429) {
          final remaining = response.headers['x-ratelimit-remaining'];
          if (remaining == '0' || response.statusCode == 429) {
            return const StreakCheckRateLimited(
              message: 'GitHub rate limit reached. Try later or mark done manually.',
            );
          }
          return const StreakCheckError(
            'GitHub denied access (403). Check username or mark done manually.',
          );
        }

        if (response.statusCode == 404) {
          return StreakCheckError('GitHub user "$normalized" not found.');
        }

        if (response.statusCode >= 500 && attempt < maxRetries) {
          await _delayFn(Duration(milliseconds: 400 * (attempt + 1)));
          continue;
        }

        if (response.statusCode != 200) {
          return StreakCheckError(
            'GitHub returned HTTP ${response.statusCode}. Mark done manually.',
          );
        }

        return _parseEventsResponse(
          response.body,
          nowLocal: nowLocal,
          etag: response.headers['etag'],
        );
      } on TimeoutException {
        if (attempt < maxRetries) {
          await _delayFn(Duration(milliseconds: 400 * (attempt + 1)));
          continue;
        }
        return const StreakCheckError(
          'GitHub timed out (8s). Mark done manually if pushed.',
        );
      } on SocketException {
        return const StreakCheckError(
          'Offline — could not reach GitHub. Mark done manually.',
        );
      } catch (_) {
        return const StreakCheckError(
          'Could not parse GitHub events. Mark done manually.',
        );
      }
    }

    return const StreakCheckError(
      'GitHub check unavailable. Mark done manually.',
    );
  }

  StreakCheckResult _parseEventsResponse(
    String rawBody, {
    required DateTime nowLocal,
    required String? etag,
  }) {
    final decoded = jsonDecode(rawBody);
    if (decoded is! List) {
      return const StreakCheckError('Unexpected GitHub events payload.');
    }

    for (final event in decoded) {
      if (event is! Map<String, dynamic>) continue;
      if (event['type'] != 'PushEvent') continue;

      final createdRaw = event['created_at'] as String?;
      if (createdRaw == null) continue;
      final createdUtc = DateTime.tryParse(createdRaw)?.toUtc();
      if (createdUtc == null) continue;

      if (StreakResetCalculator.isGitHubEventToday(
        eventCreatedAtUtc: createdUtc,
        nowLocal: nowLocal,
      )) {
        final repoMap = event['repo'];
        final repoName = repoMap is Map<String, dynamic>
            ? repoMap['name'] as String?
            : null;
        return StreakCheckSuccess(
          isCompletedToday: true,
          etag: etag,
          summary: repoName != null && repoName.isNotEmpty
              ? 'Pushed to $repoName'
              : 'Push verified today',
        );
      }
    }

    return StreakCheckSuccess(
      isCompletedToday: false,
      etag: etag,
      summary: 'No public push yet today',
    );
  }
}
