import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  test('ignores an in-flight response after logout without restoring its cookies', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final companyRequestStarted = Completer<void>();
    final releaseCompanyResponse = Completer<void>();
    final companyCookies = <String?>[];
    final userCookies = <String?>[];
    var companyRequests = 0;

    final serverTask = () async {
      await for (final request in server) {
        unawaited(() async {
          if (request.uri.path == '/api/method/login') {
            request.response.headers.add(
              HttpHeaders.setCookieHeader,
              'sid=active-session; Path=/; HttpOnly',
            );
            request.response.write(jsonEncode({'message': 'Logged In'}));
          } else if (request.uri.path == '/api/method/frappe.auth.get_logged_user') {
            userCookies.add(request.headers.value(HttpHeaders.cookieHeader));
            request.response.write(jsonEncode({'message': 'mobile@example.com'}));
          } else if (request.uri.path == '/api/method/logout') {
            request.response.write(jsonEncode({'message': 'Logged Out'}));
          } else if (request.uri.path == '/api/resource/Company') {
            companyRequests++;
            companyCookies.add(request.headers.value(HttpHeaders.cookieHeader));
            if (companyRequests == 1) {
              if (!companyRequestStarted.isCompleted) companyRequestStarted.complete();
              await releaseCompanyResponse.future;
              request.response.headers.add(
                HttpHeaders.setCookieHeader,
                'sid=stale-session; Path=/; HttpOnly',
              );
              request.response.write(jsonEncode({
                'data': [{'name': 'Stale Company', 'abbr': 'SC'}],
              }));
            } else {
              request.response.statusCode = HttpStatus.forbidden;
              request.response.write(jsonEncode({'message': 'Not logged in'}));
            }
          } else {
            request.response.statusCode = HttpStatus.notFound;
          }
          await request.response.close();
        }());
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    try {
      await api.login('mobile@example.com', 'test-password');
      final pendingCompanies = api.fetchCompanies();
      await companyRequestStarted.future;

      await api.logout();
      releaseCompanyResponse.complete();

      await expectLater(pendingCompanies, throwsA(isA<Exception>()));
      await expectLater(api.fetchCompanies(), throwsA(isA<Exception>()));

      expect(userCookies, hasLength(1));
      expect(userCookies.single, contains('sid=active-session'));
      expect(companyCookies, hasLength(2));
      expect(companyCookies.first, contains('sid=active-session'));
      expect(companyCookies.last, isNull);
    } finally {
      if (!releaseCompanyResponse.isCompleted) releaseCompanyResponse.complete();
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });
  test('login rejects missing, empty, or unrelated cookies instead of accepting a non-session cookie', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var loginRequests = 0;
    var userLookupRequests = 0;
    final serverTask = () async {
      await for (final request in server) {
        if (request.uri.path == '/api/method/login') {
          loginRequests++;
          if (loginRequests == 1) {
            request.response.headers.add(
              HttpHeaders.setCookieHeader,
              'other_cookie=not-a-session; Path=/',
            );
          } else {
            request.response.headers.add(
              HttpHeaders.setCookieHeader,
              'sid=; Path=/; HttpOnly',
            );
          }
          request.response.write(jsonEncode({'message': 'Logged In'}));
        } else if (request.uri.path == '/api/method/frappe.auth.get_logged_user') {
          userLookupRequests++;
          request.response.write(jsonEncode({'message': 'mobile@example.com'}));
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      }
    }();

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        final api = FrappeApi();
        api.configure('http://127.0.0.1:${server.port}');
        try {
          await expectLater(
            api.login('mobile@example.com', 'test-password'),
            throwsA(isA<Exception>()),
          );
        } finally {
          api.dispose();
        }
      }
      expect(loginRequests, 2);
      expect(userLookupRequests, 0);
    } finally {
      await server.close(force: true);
      await serverTask;
    }
  });

  test('clears the session when Frappe reports Guest after login', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    String? companyCookie;
    final serverTask = () async {
      await for (final request in server) {
        if (request.uri.path == '/api/method/login') {
          request.response.headers.add(
            HttpHeaders.setCookieHeader,
            'sid=invalid-session; Path=/; HttpOnly',
          );
          request.response.write(jsonEncode({'message': 'Logged In'}));
        } else if (request.uri.path == '/api/method/frappe.auth.get_logged_user') {
          request.response.write(jsonEncode({'message': 'Guest'}));
        } else if (request.uri.path == '/api/resource/Company') {
          companyCookie = request.headers.value(HttpHeaders.cookieHeader);
          request.response.statusCode = HttpStatus.forbidden;
          request.response.write(jsonEncode({'message': 'Not logged in'}));
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    try {
      await expectLater(
        api.login('mobile@example.com', 'test-password'),
        throwsA(isA<Exception>()),
      );
      await expectLater(api.fetchCompanies(), throwsA(isA<Exception>()));
      expect(companyCookie, isNull);
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });


  test('API token login verifies the user and sends authorization on API calls', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final authorizationHeaders = <String?>[];
    final serverTask = () async {
      await for (final request in server) {
        authorizationHeaders.add(request.headers.value(HttpHeaders.authorizationHeader));
        if (request.uri.path == '/api/method/frappe.auth.get_logged_user') {
          request.response.write(jsonEncode({'message': 'api-user@example.com'}));
        } else if (request.uri.path == '/api/resource/Company') {
          request.response.write(jsonEncode({'data': [
            {'name': 'Demo Company', 'abbr': 'DC', 'default_currency': 'YER'}
          ]}));
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    try {
      final user = await api.loginWithApiToken('test-api-key', 'test-api-secret');
      expect(user, 'api-user@example.com');
      await api.fetchCompanies();
      expect(authorizationHeaders, hasLength(2));
      expect(
        authorizationHeaders,
        everyElement('token test-api-key:test-api-secret'),
      );

      await api.logout();
      await expectLater(api.fetchCompanies(), throwsA(isA<Exception>()));
      expect(authorizationHeaders, hasLength(2));
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });

  test('API token login rejects missing credentials without making a request', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requestCount = 0;
    final serverTask = () async {
      await for (final request in server) {
        requestCount++;
        await request.response.close();
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    try {
      await expectLater(
        api.loginWithApiToken('', 'secret'),
        throwsA(isA<FormatException>()),
      );
      expect(requestCount, 0);
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });

  test('guest mode blocks all network and write-style API calls', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requestCount = 0;
    final serverTask = () async {
      await for (final request in server) {
        requestCount++;
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode({'data': []}));
        await request.response.close();
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    api.enableGuestMode();
    try {
      await expectLater(api.fetchCompanies(), throwsA(isA<Exception>()));
      expect(requestCount, 0);

      await expectLater(
        api.fetchAvailableSerialNumbers(
          itemCode: 'ITEM-001',
          warehouse: 'Main - CO',
          quantity: 1,
        ),
        throwsA(isA<Exception>()),
      );
      expect(requestCount, 0);
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });
}
