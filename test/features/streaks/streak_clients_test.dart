import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lazylock/features/streaks/data/github_client.dart';
import 'package:lazylock/features/streaks/data/leetcode_client.dart';
import 'package:lazylock/features/streaks/data/streak_check_result.dart';
import 'package:mocktail/mocktail.dart';

class _MockHttpClient extends Mock implements http.Client {}

void main() {
  late _MockHttpClient mockHttp;

  setUpAll(() {
    registerFallbackValue(Uri.parse('https://example.com'));
  });

  setUp(() {
    mockHttp = _MockHttpClient();
  });

  group('LeetCodeClient', () {
    test('detects today AC submission in UTC and returns problem title', () async {
      final nowUtc = DateTime.utc(2026, 12, 21, 12, 0);
      final acSec =
          DateTime.utc(2026, 12, 21, 8, 15).millisecondsSinceEpoch ~/ 1000;

      when(
        () => mockHttp.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode({
            'data': {
              'recentAcSubmissionList': [
                {
                  'title': 'Two Sum',
                  'titleSlug': 'two-sum',
                  'timestamp': '$acSec',
                },
              ],
            },
          }),
          200,
        ),
      );

      final client = LeetCodeClient(
        httpClient: mockHttp,
        delayFn: (_) async {},
      );
      final result = await client.checkTodayAc(
        username: 'coder',
        nowUtc: nowUtc,
      );

      expect(result, isA<StreakCheckSuccess>());
      final ok = result as StreakCheckSuccess;
      expect(ok.isCompletedToday, isTrue);
      expect(ok.summary, 'AC: Two Sum');
    });

    test('returns StreakCheckRateLimited on HTTP 429', () async {
      when(
        () => mockHttp.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response('rate limited', 429));

      final client = LeetCodeClient(
        httpClient: mockHttp,
        delayFn: (_) async {},
      );
      final result = await client.checkTodayAc(
        username: 'coder',
        nowUtc: DateTime.utc(2026, 12, 21, 12, 0),
      );

      expect(result, isA<StreakCheckRateLimited>());
    });

    test('retries once on timeout and falls back to StreakCheckError', () async {
      when(
        () => mockHttp.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenThrow(TimeoutException('timeout'));

      final client = LeetCodeClient(
        httpClient: mockHttp,
        maxRetries: 1,
        delayFn: (_) async {},
      );
      final result = await client.checkTodayAc(
        username: 'coder',
        nowUtc: DateTime.utc(2026, 12, 21, 12, 0),
      );

      expect(result, isA<StreakCheckError>());
      verify(
        () => mockHttp.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).called(2);
    });
  });

  group('GitHubClient', () {
    test('detects local-day PushEvent and captures ETag header', () async {
      final nowLocal = DateTime(2026, 12, 21, 15, 0);
      final pushUtcIso = DateTime(2026, 12, 21, 10, 0).toUtc().toIso8601String();

      when(
        () => mockHttp.get(
          any(),
          headers: any(named: 'headers'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          jsonEncode([
            {
              'type': 'PushEvent',
              'created_at': pushUtcIso,
              'repo': {'name': 'chetx27/lazylock'},
            },
          ]),
          200,
          headers: {'etag': '"abc123"'},
        ),
      );

      final client = GitHubClient(
        httpClient: mockHttp,
        delayFn: (_) async {},
      );
      final result = await client.checkTodayPush(
        username: 'chetx27',
        nowLocal: nowLocal,
      );

      expect(result, isA<StreakCheckSuccess>());
      final ok = result as StreakCheckSuccess;
      expect(ok.isCompletedToday, isTrue);
      expect(ok.etag, '"abc123"');
      expect(ok.summary, 'Pushed to chetx27/lazylock');
    });

    test('sends If-None-Match and returns StreakCheckNotModified on HTTP 304', () async {
      Map<String, String>? capturedHeaders;
      when(
        () => mockHttp.get(
          any(),
          headers: any(named: 'headers'),
        ),
      ).thenAnswer((invocation) async {
        capturedHeaders =
            invocation.namedArguments[#headers] as Map<String, String>?;
        return http.Response('', 304, headers: {'etag': '"abc123"'});
      });

      final client = GitHubClient(
        httpClient: mockHttp,
        delayFn: (_) async {},
      );
      final result = await client.checkTodayPush(
        username: 'chetx27',
        nowLocal: DateTime(2026, 12, 21, 15, 0),
        previousEtag: '"abc123"',
      );

      expect(capturedHeaders?['If-None-Match'], '"abc123"');
      expect(result, isA<StreakCheckNotModified>());
    });

    test('maps HTTP 403 with x-ratelimit-remaining=0 to StreakCheckRateLimited', () async {
      when(
        () => mockHttp.get(
          any(),
          headers: any(named: 'headers'),
        ),
      ).thenAnswer(
        (_) async => http.Response(
          'API rate limit exceeded',
          403,
          headers: {'x-ratelimit-remaining': '0'},
        ),
      );

      final client = GitHubClient(
        httpClient: mockHttp,
        delayFn: (_) async {},
      );
      final result = await client.checkTodayPush(
        username: 'chetx27',
        nowLocal: DateTime(2026, 12, 21, 15, 0),
      );

      expect(result, isA<StreakCheckRateLimited>());
    });
  });
}
