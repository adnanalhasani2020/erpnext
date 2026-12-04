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
        if (hasCompany && hasGroup) sawScopedParentQuery = true;
        request.response.write(jsonEncode({'data': hasCompany && hasGroup ? [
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
  testWidgets('editing an Account excludes its current NestedSet subtree from parent choices', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var sawSubtreeExclusion = false;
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
                  {'fieldname': 'company', 'label': 'Company', 'fieldtype': 'Link', 'options': 'Company'},
                  {'fieldname': 'parent_account', 'label': 'Parent Account', 'fieldtype': 'Link', 'options': 'Account', 'reqd': 1},
                  {'fieldname': 'account_name', 'label': 'Account Name', 'fieldtype': 'Data', 'reqd': 1},
                ],
              },
            ],
          },
        }));
      } else if (request.uri.path == '/api/resource/Account/Current%20Assets%20-%20COMP-1' ||
          request.uri.path == '/api/resource/Account/Current Assets - COMP-1') {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Account',
          'name': 'Current Assets - COMP-1',
          'company': 'COMP-1',
          'parent_account': 'Assets - COMP-1',
          'account_name': 'Current Assets',
          'is_group': 1,
          'lft': 2,
          'rgt': 7,
        }}));
      } else if (request.uri.path == '/api/resource/Account') {
        final rawFilters = request.uri.queryParameters['filters'];
        final filters = rawFilters == null ? <dynamic>[] : jsonDecode(rawFilters) as List;
        final hasCompany = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'company' && filter[1] == '=' && filter[2] == 'COMP-1');
        final hasGroup = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'is_group' && filter[1] == '=' && filter[2] == 1);
        final excludesCurrentSubtree = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'lft' && filter[1] == 'not between' &&
          filter[2] is List && filter[2][0] == 2 && filter[2][1] == 7);
        if (hasCompany && hasGroup && excludesCurrentSubtree) sawSubtreeExclusion = true;
        request.response.write(jsonEncode({'data': hasCompany && hasGroup && excludesCurrentSubtree ? [
          {'name': 'Outside Group - COMP-1', 'account_name': 'Outside Group'},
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
          definition: const ErpDocTypeDefinition('المحاسبة', 'الحسابات', 'Account', Icons.account_balance_outlined),
          initialDocumentName: 'Current Assets - COMP-1',
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('اختيار سجل').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Outside Group');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(sawSubtreeExclusion, isTrue);
      expect(find.text('Outside Group - COMP-1'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

}
