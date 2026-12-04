import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/master_data_page.dart';

void main() {
  testWidgets('item Select fields use ERPNext DocType metadata options', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/resource/Item') {
        request.response.write(jsonEncode({'data': []}));
      } else if (request.uri.path == '/api/method/frappe.desk.form.load.getdoctype') {
        expect(request.uri.queryParameters['doctype'], 'Item');
        request.response.write(jsonEncode({
          'message': {
            'docs': [
              {
                'doctype': 'DocType',
                'name': 'Item',
                'fields': [
                  {
                    'fieldname': 'valuation_method',
                    'fieldtype': 'Select',
                    'options': 'FIFO\nMoving Average',
                  },
                  {
                    'fieldname': 'default_material_request_type',
                    'fieldtype': 'Select',
                    'options': 'Purchase\nManufacture\nMaterial Transfer',
                  },
                ],
              },
            ],
          },
        }));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: MasterDataPage(api: api, companies: const []),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إضافة'));
      await tester.pumpAndSettle();

      final valuationLabel = find.text('طريقة التقييم');
      expect(valuationLabel, findsOneWidget);
      await tester.ensureVisible(valuationLabel);
      await tester.tap(valuationLabel);
      await tester.pumpAndSettle();
      expect(find.text('FIFO'), findsWidgets);
      expect(find.text('Moving Average'), findsOneWidget);
      await tester.tap(find.text('FIFO').last);
      await tester.pumpAndSettle();

      final requestTypeLabel = find.text('نوع طلب المواد الافتراضي');
      expect(requestTypeLabel, findsOneWidget);
      await tester.ensureVisible(requestTypeLabel);
      await tester.tap(requestTypeLabel);
      await tester.pumpAndSettle();
      expect(find.text('Purchase'), findsOneWidget);
      expect(find.text('Manufacture'), findsOneWidget);
      expect(find.text('Material Transfer'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}
