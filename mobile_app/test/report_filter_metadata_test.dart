import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  test('extracts safe static filters from standard ERPNext Script Report JS', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'message': {
          'filters': [],
          'script': r'''
            frappe.query_reports["Sales Register"] = {
              filters: [
                {
                  fieldname: "from_date",
                  label: __("From Date"),
                  fieldtype: "Date",
                  reqd: 1,
                  default: frappe.datetime.add_months(frappe.datetime.get_today(), -1),
                },
                {
                  fieldname: "cost_center",
                  label: __("Cost Center"),
                  fieldtype: "MultiSelectList",
                  options: "Cost Center",
                  get_data: function (txt) { return []; },
                },
                {
                  fieldname: "categorize_by",
                  label: __("Categorize by"),
                  fieldtype: "Select",
                  options: [
                    "",
                    { label: __("By Voucher"), value: "voucher" },
                    { label: __("By Account"), value: "account" },
                  ],
                },
                {
                  fieldname: "private_filter",
                  fieldtype: "Data",
                  hidden: 1,
                },
              ],
            };
          ''',
        },
      }));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:' + server.port.toString());
    try {
      final definition = await api.fetchWorkspaceReportDefinition(reportName: 'Sales Register');
      final filters = definition['filters'] as List;
      expect(filters, hasLength(4));
      expect(filters[0]['fieldname'], 'from_date');
      expect(filters[0]['label'], 'From Date');
      expect(filters[0]['fieldtype'], 'Date');
      expect(filters[0]['reqd'], 1);
      // Dynamic JS defaults and get_data callbacks are intentionally not executed.
      expect(filters[0].containsKey('default'), isFalse);
      expect(filters[1]['fieldtype'], 'MultiSelectList');
      expect(filters[1]['options'], 'Cost Center');
      expect(filters[2]['options'], [
        '',
        {'label': 'By Voucher', 'value': 'voucher'},
        {'label': 'By Account', 'value': 'account'},
      ]);
      expect(filters[3]['hidden'], 1);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

  test('restores Stock Balance filters delegated to the ERPNext shared helper', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({
        'message': {
          'filters': [],
          'script': 'frappe.query_reports["Stock Balance"] = erpnext.get_stock_balance_report_settings();',
        },
      }));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:' + server.port.toString());
    try {
      final definition = await api.fetchWorkspaceReportDefinition(reportName: 'Stock Balance');
      final filters = definition['filters'] as List;
      expect(filters, hasLength(15));
      expect(filters.map((filter) => filter['fieldname']), containsAll([
        'company', 'from_date', 'to_date', 'item_group', 'item_code',
        'warehouse', 'warehouse_type', 'valuation_field_type',
        'include_uom', 'show_alt_uom_balance', 'show_variant_attributes',
        'show_stock_ageing_data', 'ignore_closing_balance',
        'include_zero_stock_items', 'show_dimension_wise_stock',
      ]));
      expect(filters.firstWhere((filter) => filter['fieldname'] == 'item_code')['options'], 'Item');
      expect(filters.firstWhere((filter) => filter['fieldname'] == 'warehouse')['fieldtype'], 'MultiSelectList');
      expect(filters.firstWhere((filter) => filter['fieldname'] == 'include_zero_stock_items')['default'], 1);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });


  test('restores shared Sales and Purchase Trends filter definitions', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      final reportName = request.uri.queryParameters['report_name'] ?? '';
      final script = reportName.startsWith('Sales')
          ? 'frappe.query_reports["Sales Invoice Trends"] = \$.extend({}, erpnext.sales_trends_filters);'
          : 'frappe.query_reports["Purchase Invoice Trends"] = \$.extend({}, erpnext.purchase_trends_filters);';
      request.response.write(jsonEncode({'message': {'filters': [], 'script': script}}));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:' + server.port.toString());
    try {
      final sales = await api.fetchWorkspaceReportDefinition(reportName: 'Sales Invoice Trends');
      final purchase = await api.fetchWorkspaceReportDefinition(reportName: 'Purchase Invoice Trends');
      final salesFilters = sales['filters'] as List;
      final purchaseFilters = purchase['filters'] as List;
      expect(salesFilters.map((filter) => filter['fieldname']), containsAll([
        'company', 'period', 'based_on', 'group_by', 'fiscal_year', 'item_code',
      ]));
      expect(purchaseFilters.map((filter) => filter['fieldname']), containsAll([
        'company', 'period', 'based_on', 'group_by', 'fiscal_year', 'item_code',
      ]));
      expect(salesFilters.firstWhere((filter) => filter['fieldname'] == 'based_on')['options'],
        contains({'value': 'Customer', 'label': 'Customer'}));
      expect(purchaseFilters.firstWhere((filter) => filter['fieldname'] == 'based_on')['options'],
        contains({'value': 'Supplier', 'label': 'Supplier'}));
      expect(purchaseFilters.firstWhere((filter) => filter['fieldname'] == 'company')['reqd'], 1);
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

}
