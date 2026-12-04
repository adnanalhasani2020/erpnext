import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';
import 'package:erpnext_mobile/models/erp_models.dart';
import 'package:erpnext_mobile/financial_reports_page.dart';
import 'package:erpnext_mobile/workspace_report_page.dart';

void main() {
  testWidgets('inventory valuation groups Bin stock value by company currency', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requested = <String>[];
    server.listen((request) async {
      requested.add(request.uri.pathSegments.last);
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/Warehouse')) {
        request.response.write(jsonEncode({'data': [
          {'name': 'Main - AC', 'warehouse_name': 'Main', 'company': 'Company A', 'is_group': 0},
        ]}));
      } else if (request.uri.path.endsWith('/Bin')) {
        request.response.write(jsonEncode({'data': [
          {'item_code': 'ITEM-1', 'warehouse': 'Main - AC', 'actual_qty': 4, 'stock_uom': 'Nos', 'valuation_rate': 10, 'stock_value': 40},
          {'item_code': 'ITEM-2', 'warehouse': 'Main - AC', 'actual_qty': 3, 'stock_uom': 'Nos', 'valuation_rate': 20, 'stock_value': 60},
        ]}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: Material(
          child: FinancialReportsPage(
          api: api,
          companies: const [ErpCompany(name: 'Company A', defaultCurrency: 'YER')],
          ),
        ),
      ));
      await tester.tap(find.text('فتح تقرير قيمة المخزون'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(find.text('Company A'), findsOneWidget);
      expect(find.textContaining('100.00 YER'), findsOneWidget);
      expect(find.text('ITEM-1'), findsOneWidget);
      expect(find.text('ITEM-2'), findsOneWidget);
      expect(requested, containsAll(['Warehouse', 'Bin']));

      await tester.tap(find.text('العودة إلى تقارير الذمم'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(find.text('ذمم العملاء'), findsOneWidget);
      expect(requested.where((type) => type == 'Sales Invoice').length, greaterThanOrEqualTo(2));
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

  testWidgets('financial aging report loads receivables and switches to payables', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requestedTypes = <String>[];
    server.listen((request) async {
      final segments = request.uri.pathSegments;
      final doctype = segments.last;
      requestedTypes.add(doctype);
      expect(request.method, 'GET');
      final filters = jsonDecode(request.uri.queryParameters['filters']!) as List;
      expect(filters, contains(['docstatus', '=', 1]));
      expect(filters, contains(['outstanding_amount', '>', 0]));
      expect(filters, contains(['is_return', '=', 0]));
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'data': doctype == 'Sales Invoice'
            ? [
                {
                  'name': 'SINV-AGING-1',
                  'customer': 'CUST-1',
                  'customer_name': 'عميل تجريبي',
                  'company': 'Company A',
                  'due_date': '2026-10-01',
                  'currency': 'YER',
                  'outstanding_amount': 1250,
                },
                {
                  'name': 'SINV-AGING-2',
                  'customer': 'CUST-2',
                  'company': 'Company A',
                  'due_date': '2099-01-01',
                  'currency': 'USD',
                  'outstanding_amount': 20,
                },
              ]
            : [
                {
                  'name': 'PINV-AGING-1',
                  'supplier': 'SUP-1',
                  'supplier_name': 'مورد تجريبي',
                  'company': 'Company A',
                  'due_date': '2026-10-01',
                  'currency': 'YER',
                  'outstanding_amount': 800,
                },
              ],
      }));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: Material(child: FinancialReportsPage(api: api, companies: const [])),
      ));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(find.text('SINV-AGING-1'), findsOneWidget);
      expect(find.textContaining('عميل تجريبي'), findsOneWidget);
      expect(find.textContaining('1250.00 YER'), findsWidgets);
      expect(find.textContaining('20.00 USD'), findsWidgets);

      await tester.tap(find.text('ذمم الموردين'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pump();
      expect(find.text('PINV-AGING-1'), findsOneWidget);
      expect(find.textContaining('مورد تجريبي'), findsOneWidget);
      expect(requestedTypes, ['Sales Invoice', 'Purchase Invoice']);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });
  testWidgets('workspace Report link opens the requested standard report preselected', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requestedPaths = <String>[];
    server.listen((request) async {
      requestedPaths.add(request.uri.path);
      request.response.statusCode = HttpStatus.notFound;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'message': 'Unexpected request'}));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: Material(
          child: FinancialReportsPage(
            api: api,
            companies: const [ErpCompany(name: 'Company A', defaultCurrency: 'YER')],
            initialReportName: 'Stock Ledger',
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('القوائم المالية'), findsOneWidget);
      expect(find.text('دفتر حركة المخزون'), findsOneWidget);
      expect(requestedPaths, isEmpty);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

  testWidgets('workspace query report supports native search and sortable columns', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/frappe.desk.query_report.get_script')) {
        request.response.write(jsonEncode({'message': {
          'filters': [
            {'fieldname': 'company', 'label': 'الشركة', 'fieldtype': 'Data', 'default': 'Company A'},
          ],
        }}));
      } else if (request.uri.path.endsWith('/frappe.desk.query_report.run')) {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        expect(body['report_name'], 'Sales Register');
        expect((body['filters'] as Map)['company'], 'Company A');
        request.response.write(jsonEncode({'message': {
          'columns': [
            {'fieldname': 'invoice', 'label': 'الفاتورة'},
            {'fieldname': 'amount', 'label': 'المبلغ'},
          ],
          'result': [
            ['INV-001', 10],
            ['INV-002', 25],
          ],
          'report_summary': [],
          'chart': {
            'type': 'percentage',
            'title': 'توزيع المبيعات',
            'data': {
              'labels': ['الأول', 'الثاني'],
              'datasets': [{'name': 'المبيعات', 'values': [10, 30]}],
            },
          },
        }}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: WorkspaceReportPage(
          api: api,
          reportName: 'Sales Register',
          companies: const [ErpCompany(name: 'Company A', defaultCurrency: 'YER')],
        ),
      ));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump();
      expect(find.text('الشركة'), findsOneWidget);
      await tester.tap(find.text('تضمين معاملات نقاط البيع'));
      await tester.pump();
      await tester.tap(find.text('تشغيل التقرير'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      expect(find.text('توزيع المبيعات'), findsOneWidget);
      expect(find.textContaining('25.0%'), findsOneWidget);
      expect(find.textContaining('75.0%'), findsOneWidget);
      expect(find.text('INV-001'), findsOneWidget);
      expect(find.text('INV-002'), findsOneWidget);
      await tester.enterText(find.byWidgetPredicate((widget) => widget is TextField && widget.decoration?.labelText == 'بحث داخل نتائج التقرير'), 'INV-002');
      await tester.pump();
      expect(find.text('INV-002'), findsOneWidget);
      expect(find.text('INV-001'), findsNothing);
      expect(find.textContaining('1 من 2'), findsOneWidget);
      await tester.tap(find.text('المبلغ'));
      await tester.pump();
      expect(find.text('INV-002'), findsOneWidget);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });


  testWidgets('bank reconciliation report selects active company Bank and Cash accounts', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var reportAccount = '';
    var reportName = '';
    var includePosTransactions = 0;
    var companyScoped = false;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.method == 'GET' && request.uri.path.endsWith('/Account')) {
        final filters = jsonDecode(request.uri.queryParameters['filters']!) as List;
        companyScoped = filters.any((filter) =>
          filter is List && filter.length == 3 &&
          filter[0] == 'company' && filter[1] == '=' && filter[2] == 'Company A'
        );
        request.response.write(jsonEncode({'data': [
          {'name': 'Bank - AC', 'account_name': 'Main Bank', 'account_type': 'Bank',
            'company': 'Company A', 'account_currency': 'YER', 'is_group': 0, 'disabled': 0},
          {'name': 'Cash - AC', 'account_name': 'Cash Box', 'account_type': 'Cash',
            'company': 'Company A', 'account_currency': 'YER', 'is_group': 0, 'disabled': 0},
          {'name': 'Expense - AC', 'account_name': 'Office Expense', 'account_type': 'Expense',
            'company': 'Company A', 'account_currency': 'YER', 'is_group': 0, 'disabled': 0},
          {'name': 'Bank Group - AC', 'account_name': 'Bank Group', 'account_type': 'Bank',
            'company': 'Company A', 'account_currency': 'YER', 'is_group': 1, 'disabled': 0},
          {'name': 'Disabled Bank - AC', 'account_name': 'Old Bank', 'account_type': 'Bank',
            'company': 'Company A', 'account_currency': 'YER', 'is_group': 0, 'disabled': 1},
        ]}));
      } else if (request.method == 'POST' &&
          request.uri.path.endsWith('/frappe.desk.query_report.run')) {
        final body = jsonDecode(await utf8.decoder.bind(request).join()) as Map;
        final filters = body['filters'] as Map;
        reportAccount = filters['account']?.toString() ?? '';
        reportName = body['report_name']?.toString() ?? '';
        includePosTransactions = filters['include_pos_transactions'] as int? ?? 0;
        request.response.write(jsonEncode({'message': {
          'columns': [{'fieldname': 'account', 'label': 'الحساب'}],
          'result': [{'account': reportAccount}],
        }}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected request'}));
      }
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      await tester.pumpWidget(MaterialApp(
        home: Material(
          child: FinancialReportsPage(
            api: api,
            companies: const [ErpCompany(name: 'Company A', defaultCurrency: 'YER')],
            initialReportName: 'Bank Reconciliation Statement',
          ),
        ),
      ));
      await tester.pump();
      await tester.tap(find.text('كشف التسوية البنكية'));
      await tester.pumpAndSettle();
      expect(find.text('حسابات العملاء المدينة'), findsOneWidget);
      expect(find.text('حسابات الموردين الدائنة'), findsOneWidget);
      expect(find.text('انحرافات الموازنة'), findsOneWidget);
      await tester.tap(find.text('كشف التسوية البنكية').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('جميع الشركات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Company A').last);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('bank-reconciliation-account-picker')));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      expect(find.text('Main Bank'), findsOneWidget);
      expect(find.text('Office Expense'), findsNothing);
      expect(find.text('Cash Box'), findsOneWidget);
      expect(find.text('Bank Group'), findsNothing);
      expect(find.text('Old Bank'), findsNothing);
      await tester.tap(find.text('Main Bank'));
      await tester.pump();
      expect(find.text('Bank - AC'), findsOneWidget);
      await tester.tap(find.text('تشغيل التقرير'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump();
      expect(reportAccount, 'Bank - AC');
      expect(reportName, 'Bank Reconciliation Statement');
      expect(includePosTransactions, 1);
      expect(companyScoped, isTrue);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });


  testWidgets('Accounts Receivable opens its ERPNext metadata filters with company preselected', (tester) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    var requestedReport = '';
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      if (request.uri.path.endsWith('/frappe.desk.query_report.get_script')) {
        requestedReport = request.uri.queryParameters['report_name'] ?? '';
        request.response.write(jsonEncode({'message': {
          'filters': [
            {'fieldname': 'company', 'label': 'الشركة', 'fieldtype': 'Link', 'options': 'Company'},
            {'fieldname': 'party_type', 'label': 'نوع الطرف', 'fieldtype': 'Select', 'options': 'Customer\nSupplier'},
            {'fieldname': 'report_date', 'label': 'تاريخ التقرير', 'fieldtype': 'Date'},
          ],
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
        home: Material(
          child: FinancialReportsPage(
            api: api,
            companies: const [ErpCompany(name: 'Company A', defaultCurrency: 'YER')],
            initialReportName: 'Accounts Receivable',
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('جميع الشركات'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Company A').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('فتح التقرير وفلاتره'));
      await tester.pumpAndSettle();

      expect(requestedReport, 'Accounts Receivable');
      expect(find.text('معايير التقرير'), findsOneWidget);
      expect(find.text('الشركة'), findsWidgets);
      expect(find.text('نوع الطرف'), findsOneWidget);
      expect(find.text('Company A'), findsWidgets);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

}
