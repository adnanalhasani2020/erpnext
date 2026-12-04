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
      await request.response.close();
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
}
