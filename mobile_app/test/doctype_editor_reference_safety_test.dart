import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/doctype_workspace_editor_page.dart';
import 'package:erpnext_mobile/doctype_workspace_model.dart';

void main() {
  testWidgets('generic DocType editor never turns unresolved Select or Link fields into free text', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path == '/api/method/frappe.desk.form.load.getdoctype') {
        request.response.write(jsonEncode({
          'message': {
            'docs': [
              {
                'doctype': 'DocType',
                'name': 'Demo DocType',
                'is_submittable': 0,
                'fields': [
                  {
                    'fieldname': 'select_without_options',
                    'label': 'Select Without Options',
                    'fieldtype': 'Select',
                    'options': '',
                    'in_list_view': 0,
                  },
                  {
                    'fieldname': 'link_without_target',
                    'label': 'Link Without Target',
                    'fieldtype': 'Link',
                    'options': '',
                    'in_list_view': 0,
                  },
                ],
              },
            ],
          },
        }));
      } else if (request.uri.path == '/api/resource/Demo%20DocType' ||
          request.uri.path == '/api/resource/Demo DocType') {
        request.response.write(jsonEncode({'data': []}));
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
            'اختبار',
            'مستند تجريبي',
            'Demo DocType',
            Icons.description_outlined,
          ),
          initialCreate: true,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('خيارات هذا الحقل غير متاحة في تعريف ERPNext؛ لا يمكن إدخال قيمة حرة.'), findsOneWidget);
      expect(find.text('نوع السجل غير محدد في تعريف ERPNext'), findsOneWidget);
      expect(find.text('Select Without Options'), findsOneWidget);
      expect(find.text('Link Without Target'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
}
