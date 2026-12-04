import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/chart_of_accounts_page.dart';
import 'package:erpnext_mobile/models/erp_models.dart';

void main() {
  testWidgets('Chart of Accounts displays ERPNext company and foreign-currency balances', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var balanceRequestSeen = false;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/resource/Account') {
        request.response.write(jsonEncode({'data': [
          {
            'name': '1000 - Bank - AC',
            'account_name': 'Bank',
            'account_number': '1000',
            'parent_account': 'Assets - AC',
            'account_type': 'Bank',
            'root_type': 'Asset',
            'account_currency': 'USD',
            'company': 'Company A',
            'is_group': 0,
            'disabled': 0,
            'lft': 2,
            'rgt': 3,
          },
        ]}));
      } else if (request.uri.path == '/api/method/frappe.client.get_single_value') {
        request.response.write(jsonEncode({'message': 1}));
      } else if (request.uri.path == '/api/method/erpnext.accounts.utils.get_account_balances_coa') {
        balanceRequestSeen = true;
        request.response.write(jsonEncode({'message': [
          {
            'value': '1000 - Bank - AC',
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
      await tester.pumpWidget(MaterialApp(
        home: ChartOfAccountsPage(
          api: api,
          companies: const [ErpCompany(name: 'Company A', defaultCurrency: 'YER')],
        ),
      ));
      await tester.pumpAndSettle();

      expect(balanceRequestSeen, isTrue);
      expect(find.text('Bank'), findsOneWidget);
      expect(find.text('الرصيد: 10.00 USD مدين / 250.00 YER مدين'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}
