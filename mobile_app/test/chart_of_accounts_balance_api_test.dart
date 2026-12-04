import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  test('Chart of Accounts balances follow the ERPNext Accounts Settings flag', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final calls = <String>[];
    server.listen((request) async {
      calls.add(request.uri.path);
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/frappe.client.get_single_value')) {
        expect(request.uri.queryParameters['doctype'], 'Accounts Settings');
        expect(request.uri.queryParameters['field'], 'show_balance_in_coa');
        request.response.write(jsonEncode({'message': 1}));
      } else if (request.uri.path.endsWith('/erpnext.accounts.utils.get_account_balances_coa')) {
        expect(request.uri.queryParameters['company'], 'COMP-1');
        expect(request.uri.queryParameters['include_default_fb_balances'], '1');
        request.response.write(jsonEncode({'message': [
          {
            'name': 'Cash - COMP-1',
            'value': 'Cash - COMP-1',
            'balance': 1250.5,
            'balance_in_account_currency': 1250.5,
            'company_currency': 'YER',
            'account_currency': 'YER',
          },
        ]}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final balances = await api.fetchChartOfAccountsBalances(company: 'COMP-1');
      expect(balances.single['name'], 'Cash - COMP-1');
      expect(balances.single['balance'], 1250.5);
      expect(calls, hasLength(2));
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

  test('Chart of Accounts skips balance queries when the ERPNext setting is disabled', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var balanceQueryCalled = false;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/frappe.client.get_single_value')) {
        request.response.write(jsonEncode({'message': 0}));
      } else if (request.uri.path.endsWith('/erpnext.accounts.utils.get_account_balances_coa')) {
        balanceQueryCalled = true;
        request.response.write(jsonEncode({'message': []}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final balances = await api.fetchChartOfAccountsBalances(company: 'COMP-1');
      expect(balances, isEmpty);
      expect(balanceQueryCalled, isFalse);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
  test('Account name and number changes use ERPNext native account update method', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/method/erpnext.accounts.doctype.account.account.update_account_number');
      final body = jsonDecode(await request.cast<List<int>>().transform(utf8.decoder).join()) as Map<String, dynamic>;
      expect(body['name'], 'Cash - COMP-1');
      expect(body['account_name'], 'Cash and Bank');
      expect(body['account_number'], '1001');
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'message': '1001 - Cash and Bank - COMP-1'}));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final updated = await api.updateAccountingAccountNameAndNumber(
        name: 'Cash - COMP-1',
        accountName: 'Cash and Bank',
        accountNumber: '1001',
      );
      expect(updated, '1001 - Cash and Bank - COMP-1');
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

}
