import 'dart:convert';
import 'dart:io';

import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/doctype_workspace_directory_page.dart';
import 'package:erpnext_mobile/doctype_workspace_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('workspace directory includes sidebar-only reports beside card links', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final subscription = server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/method/frappe.desk.desktop.get_workspace_sidebar_items') {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      } else if (request.uri.path == '/api/method/frappe.sessions.get') {
        request.response.write(jsonEncode({
          'message': {
            'workspace_pages': [
              {'name': 'Selling', 'title': 'Selling', 'module': 'Selling'},
            ],
          },
        }));
      } else if (request.uri.path == '/api/resource/Workspace/Selling') {
        request.response.write(jsonEncode({
          'data': {
            'doctype': 'Workspace',
            'name': 'Selling',
            'title': 'Selling',
            'module': 'Selling',
            'links': [
              {'type': 'Card Break', 'label': 'Orders'},
              {
                'type': 'Link',
                'link_type': 'DocType',
                'link_to': 'Sales Order',
                'label': 'Sales Order',
              },
            ],
            'sidebar_items': [
              {'type': 'Section Break', 'label': 'Additional Reports'},
              {
                'type': 'Link',
                'link_type': 'report',
                'link_to': 'Available Stock for Packing Items',
                'label': 'Available Stock for Packing Items',
              },
            ],
            'shortcuts': [],
            'charts': [],
            'quick_lists': [],
            'number_cards': [],
          },
        }));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      }
      await request.response.close();
    });

    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    ErpDocTypeDefinition? opened;
    try {
      await tester.pumpWidget(MaterialApp(
        home: ErpDocTypeDirectoryPage(
          api: api,
          onOpenDefinition: (definition) => opened = definition,
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('المبيعات').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Additional Reports'));
      await tester.pumpAndSettle();

      expect(find.text('Available Stock for Packing Items'), findsOneWidget);
      await tester.tap(find.text('Available Stock for Packing Items'));
      expect(opened?.linkType, 'Report');
      expect(opened?.doctype, 'Available Stock for Packing Items');
    } finally {
      api.dispose();
      await server.close(force: true);
      await subscription.cancel();
    }
  });
}
