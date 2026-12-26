import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hiddify/features/account/data/panel_api.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) await requestStream.drain<void>();
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Map<String, dynamic> body, int status) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

void main() {
  group('PanelApi', () {
    test('login posts credentials and returns the Bearer auth_data', () async {
      final adapter = _FakeAdapter(
        (_) => _json({
          'status': 'success',
          'message': 'ok',
          'data': {'token': 'sub-token', 'auth_data': 'Bearer session-token', 'is_admin': 0},
        }, 200),
      );
      final api = PanelApi(dio: Dio(BaseOptions(baseUrl: 'https://panel.example'))..httpClientAdapter = adapter);

      final authData = await api.login(email: ' test@test.com ', password: 'secret');

      expect(authData, 'Bearer session-token');
      expect(adapter.requests.single.path, '/api/v1/passport/auth/login');
      expect(adapter.requests.single.data, {'email': 'test@test.com', 'password': 'secret'});
    });

    test('login failure surfaces the panel message', () async {
      final adapter = _FakeAdapter((_) => _json({'status': 'fail', 'message': '邮箱或密码错误', 'data': null}, 400));
      final dio = Dio(BaseOptions(baseUrl: 'https://panel.example', validateStatus: (s) => s != null && s < 500))
        ..httpClientAdapter = adapter;
      final api = PanelApi(dio: dio);

      await expectLater(
        api.login(email: 'test@test.com', password: 'wrong'),
        throwsA(isA<PanelApiException>().having((e) => e.message, 'message', '邮箱或密码错误')),
      );
    });

    test('fetchAccount sends Authorization and parses traffic and subscription', () async {
      final adapter = _FakeAdapter((options) {
        return switch (options.path) {
          '/api/v1/user/getSubscribe' => _json({
            'status': 'success',
            'data': {
              'email': 'test@test.com',
              'u': 100 * 1024 * 1024,
              'd': 924 * 1024 * 1024,
              'transfer_enable': 2 * 1024 * 1024 * 1024,
              'subscribe_url': 'https://my.kyzroaming.com/api/v1/client/subscribe?token=abc',
              'plan': {'name': 'Domivia 1GB'},
            },
          }, 200),
          '/api/v1/user/info' => _json({
            'status': 'success',
            'data': {
              'email': 'test@test.com',
              'telegram_id': 12345,
              'kyz_invite_url': 'https://my.kyzroaming.com/#/register?code=TESTCODE',
            },
          }, 200),
          _ => _json({'status': 'fail', 'message': 'not found'}, 404),
        };
      });
      final api = PanelApi(dio: Dio(BaseOptions(baseUrl: 'https://panel.example'))..httpClientAdapter = adapter);

      final account = await api.fetchAccount(authData: 'Bearer session-token');

      expect(adapter.requests.first.headers['Authorization'], 'Bearer session-token');
      expect(account.email, 'test@test.com');
      expect(account.usedBytes, 1024 * 1024 * 1024);
      expect(account.remainingBytes, 1024 * 1024 * 1024);
      expect(account.usedRatio, 0.5);
      expect(account.telegramBound, isTrue);
      expect(account.planName, 'Domivia 1GB');
      expect(account.inviteUrl, contains('code=TESTCODE'));
      expect(account.subscribeUrl, contains('/api/v1/client/subscribe?token='));
    });

    test('relative subscribe_url resolves against the panel', () {
      final account = PanelApi.parseAccount(
        authData: 'Bearer x',
        subscribe: {'subscribe_url': '/api/v1/client/subscribe?token=abc', 'u': '10', 'd': 5},
      );
      expect(account.subscribeUrl, 'https://my.kyzroaming.com/api/v1/client/subscribe?token=abc');
      expect(account.usedBytes, 15);
      expect(account.remainingBytes, 0);
    });

    test("sendEmailCode posts email and accepts data true", () async {
      final adapter = _FakeAdapter((_) => _json({"status": "success", "message": "ok", "data": true}, 200));
      final api = PanelApi(dio: Dio(BaseOptions(baseUrl: "https://panel.example"))..httpClientAdapter = adapter);
      await api.sendEmailCode(email: " new@example.com ");
      expect(adapter.requests.single.path, "/api/v1/passport/comm/sendEmailVerify");
      expect(adapter.requests.single.data, {"email": "new@example.com"});
    });

    test("register posts terms/source and returns Bearer", () async {
      final adapter = _FakeAdapter(
        (_) => _json({
          "status": "success",
          "data": {"auth_data": "Bearer <redacted>"},
        }, 200),
      );
      final api = PanelApi(dio: Dio(BaseOptions(baseUrl: "https://panel.example"))..httpClientAdapter = adapter);
      final authData = await api.register(
        email: "new@example.com",
        password: "password8",
        emailCode: "123456",
        source: "friend",
      );
      expect(authData, "Bearer <redacted>");
      expect(adapter.requests.single.path, "/api/v1/passport/auth/register");
      final data = adapter.requests.single.data as Map;
      expect(data["kyz_terms_agree"], "1");
      expect(data["kyz_source"], "friend");
      expect(data.containsKey("invite_code"), isFalse);
    });
  });

  group('formatTrafficBytes', () {
    test('formats GB, MB, KB', () {
      expect(formatTrafficBytes(2 * 1024 * 1024 * 1024), '2.00 GB');
      expect(formatTrafficBytes(812 * 1024 * 1024), '812 MB');
      expect(formatTrafficBytes(15 * 1024 * 1024), '15.0 MB');
      expect(formatTrafficBytes(512 * 1024), '512 KB');
      expect(formatTrafficBytes(0), '0 B');
    });
  });
}
