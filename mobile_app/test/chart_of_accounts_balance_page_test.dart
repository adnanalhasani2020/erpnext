import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/chart_of_accounts_page.dart';
import 'package:erpnext_mobile/models/erp_models.dart';

void main() {
  testWidgets('Chart of Accounts displays ERPNext balances when enabled in Accounts Settings', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/resource/Account') {
        request.response.write(jsonEncode({'data': [
          {
            'name': 'Cash - COMP-1',
            'account_name': 'Cash',
            'parent_account': 'Current Assets - COMP-1',
            'account_type': 'Cash',
            'root_type': 'Asset',
            'account_currency': 'YER',
            'account_number': '1001',
            'company': 'COMP-1',
            'is_group': 0,
            'disabled': 0,
            'lft': 10,
            'rgt': 11,
          },
        ]}));
      } else if (request.uri.path.endsWith('/frappe.client.get_single_value')) {
        request.response.write(jsonEncode({'message': 1}));
      } else if (request.uri.path.endsWith('/erpnext.accounts.utils.get_account_balances_coa')) {
        request.response.write(jsonEncode({'message': [
          {
            'value': 'Cash - COMP-1',
            'balance': 1250.5,
            'balance_in_account_currency': 1250.5,
            'company_currency': 'YER',
            'account_currency': 'YER',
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
          companies: const [ErpCompany(name: 'COMP-1', defaultCurrency: 'YER')],
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('Cash'), findsOneWidget);
      expect(find.text('الرصيد: 1250.50 YER مدين'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}
