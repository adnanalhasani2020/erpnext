import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  late FrappeApi api;

  setUp(() => api = FrappeApi());
  tearDown(() => api.dispose());

  test('searchable Currency, Country and Employee references use ERPNext records', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <String>{};
    server.listen((request) async {
      try {
      request.response.headers.contentType = ContentType.json;
      final doctype = request.uri.pathSegments.last;
      seen.add(doctype);
      final filters = jsonDecode(request.uri.queryParameters['or_filters']!) as List;
      expect(filters, isNotEmpty);
      switch (doctype) {
        case 'Currency':
          expect(request.uri.queryParameters['fields'], contains('currency_name'));
          expect(filters.any((row) => row[0] == 'currency_name'), isTrue);
          request.response.write(jsonEncode({'data': [
            {'name': 'YER', 'currency_name': 'Yemeni Rial', 'symbol': 'ر.ي', 'enabled': 1},
          ]}));
          break;
        case 'Country':
          expect(filters.any((row) => row[0] == 'name'), isTrue);
          request.response.write(jsonEncode({'data': [{'name': 'Yemen'}]}));
          break;
        case 'Employee':
          expect(filters.any((row) => row[0] == 'employee_name'), isTrue);
          request.response.write(jsonEncode({'data': [
            {'name': 'HR-EMP-0001', 'employee_name': 'Test Employee', 'status': 'Active', 'company': 'Company A'},
          ]}));
          break;
        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'Unexpected doctype'}));
      }
      } catch (error) {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'error': error.toString()}));
      } finally {
        await request.response.close();
      }
    });
    api.configure('http://127.0.0.1:${server.port}');
    try {
      final currency = await api.fetchMasterDataRows(doctype: 'Currency', search: 'YER');
      final country = await api.fetchMasterDataRows(doctype: 'Country', search: 'Yem');
      final employee = await api.fetchMasterDataRows(doctype: 'Employee', search: 'Test');
      expect(currency.single['name'], 'YER');
      expect(country.single['name'], 'Yemen');
      expect(employee.single['name'], 'HR-EMP-0001');
      expect(seen, containsAll({'Currency', 'Country', 'Employee'}));
    } finally {
      await server.close(force: true);
    }
  });

  test('searches item, accounting and operational link references from ERPNext', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final seen = <String>{};
    server.listen((request) async {
      try {
      request.response.headers.contentType = ContentType.json;
      final doctype = request.uri.pathSegments.last;
      seen.add(doctype);
      final filters = jsonDecode(request.uri.queryParameters['or_filters']!) as List;
      expect(filters, isNotEmpty);
      final sample = switch (doctype) {
        'Brand' => {'name': 'Acme'},
        'Manufacturer' => {'name': 'MFG-1', 'short_name': 'Maker', 'full_name': 'Maker Full Name'},
        'BOM' => {'name': 'BOM-1', 'item': 'ITEM-1', 'is_active': 1, 'is_default': 1},
        'Quality Inspection Template' => {'name': 'QIT-1', 'quality_inspection_template_name': 'Incoming'},
        'Cost Center' => {'name': 'CC-1', 'cost_center_name': 'Operations', 'company': 'Company A'},
        'Project' => {'name': 'PROJ-1', 'project_name': 'Expansion', 'company': 'Company A', 'status': 'Open'},
        'Department' => {'name': 'Operations - A', 'department_name': 'Operations', 'company': 'Company A', 'is_group': 0},
        'Designation' => {'name': 'Accountant', 'designation_name': 'Accountant'},
        'Leave Type' => {'name': 'Annual Leave', 'is_lwp': 0},
        'Account' => {'name': 'Expense - A', 'account_name': 'Expense', 'company': 'Company A', 'is_group': 0},
        'Company' => {'name': 'Company A', 'abbr': 'CA', 'default_currency': 'YER'},
        'Sales Partner' => {'name': 'SP-1', 'partner_name': 'Partner One'},
        'Campaign' => {'name': 'CAMP-1', 'campaign_name': 'Winter Campaign', 'status': 'Active'},
        _ => <String, dynamic>{'name': 'unexpected'},
      };
      request.response.write(jsonEncode({'data': [sample]}));
      } catch (error) {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'error': error.toString()}));
      } finally {
        await request.response.close();
      }
    });
    api.configure('http://127.0.0.1:${server.port}');
    try {
      const doctypes = [
        'Brand', 'Manufacturer', 'BOM', 'Quality Inspection Template',
        'Cost Center', 'Project', 'Department', 'Designation', 'Leave Type',
        'Account', 'Company', 'Sales Partner', 'Campaign',
      ];
      for (final doctype in doctypes) {
        final rows = await api.fetchMasterDataRows(doctype: doctype, search: 'test');
        expect(rows, hasLength(1), reason: doctype);
      }
      expect(seen, containsAll(doctypes));
    } finally {
      await server.close(force: true);
    }
  });

  test('customer and supplier directory responses retain ERPNext contact details', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      try {
      request.response.headers.contentType = ContentType.json;
      final doctype = request.uri.pathSegments.last;
      final fields = request.uri.queryParameters['fields'] ?? '';
      if (doctype == 'Customer') {
        expect(fields, contains('mobile_no'));
        expect(fields, contains('default_currency'));
        request.response.write(jsonEncode({'data': [{
          'name': 'CUST-1',
          'customer_name': 'Customer One',
          'customer_type': 'Company',
          'customer_group': 'Commercial',
          'territory': 'Yemen',
          'mobile_no': '777000000',
          'email_id': 'customer@example.test',
          'default_currency': 'YER',
          'default_price_list': 'Standard Selling',
          'tax_id': 'TAX-1',
        }]}));
      } else if (doctype == 'Supplier') {
        expect(fields, contains('country'));
        expect(fields, contains('email_id'));
        request.response.write(jsonEncode({'data': [{
          'name': 'SUP-1',
          'supplier_name': 'Supplier One',
          'supplier_group': 'Local',
          'supplier_type': 'Company',
          'country': 'Yemen',
          'mobile_no': '777111111',
          'email_id': 'supplier@example.test',
          'tax_id': 'TAX-2',
        }]}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Unexpected doctype'}));
      }
      } catch (error) {
        request.response.statusCode = HttpStatus.internalServerError;
        request.response.write(jsonEncode({'error': error.toString()}));
      } finally {
        await request.response.close();
      }
    });
    api.configure('http://127.0.0.1:${server.port}');
    try {
      final customers = await api.fetchCustomers();
      final suppliers = await api.fetchSuppliers();
      expect(customers.single.mobile, '777000000');
      expect(customers.single.currency, 'YER');
      expect(customers.single.priceList, 'Standard Selling');
      expect(suppliers.single.country, 'Yemen');
      expect(suppliers.single.email, 'supplier@example.test');
    } finally {
      await server.close(force: true);
    }
  });
}
