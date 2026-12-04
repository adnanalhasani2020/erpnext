import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/doctype_workspace_editor_page.dart';
import 'package:erpnext_mobile/doctype_workspace_model.dart';

void main() {
  testWidgets('Account Parent Account picker is restricted to same-company group accounts', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var sawScopedParentQuery = false;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/method/frappe.desk.form.load.getdoctype') {
        request.response.write(jsonEncode({
          'message': {
            'docs': [
              {
                'doctype': 'DocType',
                'name': 'Account',
                'is_submittable': 0,
                'fields': [
                  {
                    'fieldname': 'company',
                    'label': 'Company',
                    'fieldtype': 'Link',
                    'options': 'Company',
                    'default': 'COMP-1',
                  },
                  {
                    'fieldname': 'parent_account',
                    'label': 'Parent Account',
                    'fieldtype': 'Link',
                    'options': 'Account',
                    'reqd': 1,
                  },
                  {
                    'fieldname': 'account_name',
                    'label': 'Account Name',
                    'fieldtype': 'Data',
                    'reqd': 1,
                  },
                ],
              },
            ],
          },
        }));
      } else if (request.uri.path == '/api/resource/Account') {
        final rawFilters = request.uri.queryParameters['filters'];
        final filters = rawFilters == null ? <dynamic>[] : jsonDecode(rawFilters) as List;
        final hasCompany = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'company' && filter[1] == '=' && filter[2] == 'COMP-1');
        final hasGroup = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'is_group' && filter[1] == '=' && filter[2] == 1);
        final hasActiveParent = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'disabled' && filter[1] == '=' && filter[2] == 0);
        if (hasCompany && hasGroup && hasActiveParent) sawScopedParentQuery = true;
        request.response.write(jsonEncode({'data': hasCompany && hasGroup && hasActiveParent ? [
          {'name': 'Current Assets - COMP-1', 'account_name': 'Current Assets'},
        ] : []}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request: ${request.uri}'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: ErpDocTypeWorkspacePage(
          api: api,
          definition: const ErpDocTypeDefinition(
            'المحاسبة',
            'الحسابات',
            'Account',
            Icons.account_balance_outlined,
          ),
          initialCreate: true,
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('اختيار سجل').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Current Assets');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(sawScopedParentQuery, isTrue);
      expect(find.text('Current Assets - COMP-1'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}
