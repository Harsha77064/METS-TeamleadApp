import 'dart:typed_data';

import 'package:fieldforce_team_lead/api.dart';
import 'package:fieldforce_team_lead/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

void main() {
  test('sign-in refuses accounts that are not Team Leads', () async {
    final backend = FakeBackend();
    backend.routes['POST /auth/login'] = (_) => {
      'login_token': 'x',
      'role': 'executive',
    };
    final api = backend.api(tokens: MemoryTokenStore());
    await expectLater(
      api.login('BDE-10427', 'secret'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          contains('Team Leads'),
        ),
      ),
    );
    expect(backend.calls('POST', '/auth/login').single.json, {
      'team_lead_code': 'BDE-10427',
      'password': 'secret',
    });
  });

  test('the server error message reaches the user', () async {
    final backend = FakeBackend();
    backend.failures['POST /auth/login'] = (
      401,
      {'detail': 'Wrong login ID or password.', 'code': 'INVALID_CREDENTIALS'},
    );
    final api = backend.api(tokens: MemoryTokenStore());
    await expectLater(
      api.login('TL-2041', 'nope'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.message, 'message', 'Wrong login ID or password.')
            .having((e) => e.code, 'code', 'INVALID_CREDENTIALS'),
      ),
    );
    // A failed sign-in is not a request to refresh the session.
    expect(backend.calls('POST', '/auth/refresh'), isEmpty);
  });

  test('a passed face check stores the session tokens', () async {
    final backend = FakeBackend();
    backend.routes['POST /auth/face'] = (_) => {
      'matched': true,
      'access_token': 'a1',
      'refresh_token': 'r1',
    };
    final tokens = MemoryTokenStore();
    final api = backend.api(tokens: tokens);
    expect(await api.verifyFace('login', Uint8List.fromList([65])), isTrue);
    expect((tokens.access, tokens.refresh), ('a1', 'r1'));
    final sent = backend.calls('POST', '/auth/face').single.body;
    expect(sent, contains('name="login_token"'));
    expect(sent, contains('name="selfie"'));
  });

  test(
    'an expired access token is renewed once and the request retried',
    () async {
      final backend = FakeBackend();
      backend.failures['GET /auth/me'] = (401, {'detail': 'Expired'});
      backend.routes['POST /auth/refresh'] = (_) => {
        'access_token': 'new-access',
        'refresh_token': 'new-refresh',
      };
      final tokens = MemoryTokenStore()
        ..access = 'old'
        ..refresh = 'refresh';
      final api = backend.api(tokens: tokens);
      final me = await api.get('/auth/me') as Map<String, dynamic>;
      expect(me['name'], 'Priya Sharma');
      expect(tokens.access, 'new-access');
      expect(backend.calls('POST', '/auth/refresh').single.json, {
        'refresh_token': 'refresh',
      });
    },
  );

  test('a revoked session signs the user out', () async {
    final backend = FakeBackend();
    backend.failures['GET /auth/me'] = (401, {'detail': 'Expired'});
    backend.failures['POST /auth/refresh'] = (
      401,
      {'detail': 'Please log in again.'},
    );
    final tokens = MemoryTokenStore()
      ..access = 'old'
      ..refresh = 'refresh';
    final api = backend.api(tokens: tokens);
    var signedOut = false;
    api.onSignedOut = () => signedOut = true;
    await expectLater(api.get('/auth/me'), throwsA(isA<ApiException>()));
    expect(signedOut, isTrue);
    expect(tokens.refresh, isNull);
  });

  test('money and dates are formatted for India', () {
    expect(rupees(345500), '₹3.46L');
    expect(rupees(1200000), '₹12L');
    expect(rupees(24600), '₹24,600');
    expect(rupees(950), '₹950');
    expect(monthLabel('2026-11'), 'November 2026');
    expect(clock(DateTime(2026, 12, 2, 9, 5)), '9:05 AM');
    expect(clock(DateTime(2026, 12, 2, 0, 30)), '12:30 AM');
  });
}
