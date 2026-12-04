import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/master_data_page.dart';

void main() {
  testWidgets('master-data quick editor opens the full metadata-driven ERPNext form', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/resource/Item' && request.method == 'GET') {
        request.response.write(jsonEncode({'data': [
          {
            'name': 'ITEM-1',
            'item_name': 'Item One',
            'item_group': 'Products',
            'stock_uom': 'Nos',
            'is_stock_item': 1,
          },
        ]}));
      } else if (request.uri.path == '/api/method/frappe.desk.form.load.getdoctype') {
        request.response.write(jsonEncode({
          'message': {
            'docs': [
              {
                'doctype': 'DocType',
                'name': 'Item',
                'is_submittable': 0,
                'fields': [
                  {
                    'fieldname': 'item_name',
                    'label': 'اسم الصنف من ERPNext',
                    'fieldtype': 'Data',
                    'in_list_view': 1,
                  },
                  {
                    'fieldname': 'valuation_method',
                    'label': 'طريقة التقييم',
                    'fieldtype': 'Select',
                    'options': 'FIFO\nMoving Average',
                  },
                ],
              },
            ],
          },
        }));
      } else if (request.uri.path == '/api/resource/Item/ITEM-1') {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Item',
          'name': 'ITEM-1',
          'item_name': 'Item One',
          'valuation_method': 'FIFO',
        }}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request: ${request.uri}'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: MasterDataPage(api: api, companies: const []),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('تعديل سريع'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فتح النموذج الكامل وحقول ERPNext الإضافية'));
      await tester.pumpAndSettle();

      expect(find.text('تعديل الأصناف'), findsOneWidget);
      expect(find.text('اسم الصنف من ERPNext'), findsOneWidget);
      expect(find.text('طريقة التقييم'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}
