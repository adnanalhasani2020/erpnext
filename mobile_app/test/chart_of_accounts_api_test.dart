import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  test('loads Chart of Accounts balances only when ERPNext enables the setting', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var balanceRequestSeen = false;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/method/frappe.client.get_single_value') {
        expect(request.uri.queryParameters['doctype'], 'Accounts Settings');
        expect(request.uri.queryParameters['field'], 'show_balance_in_coa');
        request.response.write(jsonEncode({'message': 1}));
      } else if (request.uri.path == '/api/method/erpnext.accounts.utils.get_account_balances_coa') {
        balanceRequestSeen = true;
        expect(request.uri.queryParameters['company'], 'Company A');
        expect(request.uri.queryParameters['include_default_fb_balances'], '1');
        request.response.write(jsonEncode({'message': [
          {
            'value': 'Bank - AC',
            'company_currency': 'YER',
            'balance': 250,
            'account_currency': 'USD',
            'balance_in_account_currency': 10,
          },
        ]}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request: ${request.uri}'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final rows = await api.fetchChartOfAccountsBalances(company: 'Company A');
      expect(balanceRequestSeen, isTrue);
      expect(rows.single['value'], 'Bank - AC');
      expect(rows.single['balance'], 250);
      expect(rows.single['balance_in_account_currency'], 10);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

  test('skips Chart of Accounts balance query when ERPNext setting is disabled', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var balanceRequestSeen = false;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/method/frappe.client.get_single_value') {
        request.response.write(jsonEncode({'message': 0}));
      } else {
        balanceRequestSeen = true;
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Balance endpoint must not be called'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      expect(await api.fetchChartOfAccountsBalances(company: 'Company A'), isEmpty);
      expect(balanceRequestSeen, isFalse);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

  test('renames an Account through ERPNext controlled account-number method', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    coreMap = null;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/method/erpnext.accounts.doctype.account.account.update_account_number' &&
          request.method == 'POST') {
        coreMap = jsonDecode(await utf8.decoder.bind(request).join()) as Map<String, dynamic>;
        request.response.write(jsonEncode({'message': '1000 - New Bank - AC'}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request: ${request.uri}'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final renamed = await api.updateAccountingAccountNameAndNumber(
        name: '1000 - Old Bank - AC',
        accountName: 'New Bank',
        accountNumber: '1000',
      );
      expect(renamed, '1000 - New Bank - AC');
      expect(coreMap, {
        'name': '1000 - Old Bank - AC',
        'account_name': 'New Bank',
        'account_number': '1000',
      });
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}

Map<String, dynamic>? coreMap;
