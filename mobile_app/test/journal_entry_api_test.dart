import 'dart:core';
import 'dart:core' as core;
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  late FrappeApi api;
  setUp(() => api = FrappeApi());
  tearDown(() => api.dispose());


  test('journal entry history applies posting-date and voucher-type filters server-side', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      expect(request.method, 'GET');
      expect(request.uri.pathSegments.last, 'Journal Entry');
      final filters = jsonDecode(request.uri.queryParameters['filters']!) as List;
      expect(filters.any((row) => jsonEncode(row) == jsonEncode(['posting_date', '>=', '2026-01-01'])), isTrue);
      expect(filters.any((row) => jsonEncode(row) == jsonEncode(['posting_date', '<=', '2026-01-31'])), isTrue);
      expect(filters.any((row) => jsonEncode(row) == jsonEncode(['voucher_type', '=', 'Bank Entry'])), isTrue);
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'data': [{
        'name': 'JV-FILTER-1', 'company': 'Company A',
        'posting_date': '2026-01-15', 'voucher_type': 'Bank Entry',
        'docstatus': 1, 'total_debit': 10, 'total_credit': 10,
      }]}));
      await request.response.close();
    });
    final client = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final rows = await client.fetchJournalEntryDrafts(
        company: 'Company A',
        fromDate: '2026-01-01',
        toDate: '2026-01-31',
        voucherType: 'Bank Entry',
      );
      expect(rows.single['name'], 'JV-FILTER-1');
    } finally {
      client.dispose();
      await server.close(force: true);
    }
  });

  test('creates a balanced multi-currency Journal Entry using base-currency totals', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    core.Map<String, dynamic>? submittedPayload;
    var submittedCount = 0;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      final segments = request.uri.pathSegments;
      if (segments.contains('Company')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Company', 'name': 'Company A', 'default_currency': 'USD',
        }}));
      } else if (segments.contains('Bank Account')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Bank Account', 'name': 'BA-001', 'company': 'Company A',
          'is_company_account': 1, 'disabled': 0, 'account': 'Local Bank - AC',
        }}));
      } else if (segments.contains('Mode of Payment')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Mode of Payment', 'name': 'Bank Transfer',
        }}));
      } else if (segments.contains('Party Type')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Party Type', 'name': 'Customer', 'account_type': 'Receivable',
        }}));
      } else if (segments.contains('Customer')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Customer', 'name': segments.last,
        }}));
      } else if (segments.contains('Sales Invoice')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Sales Invoice', 'name': 'SINV-001', 'company': 'Company A',
          'customer': 'CUST-001', 'docstatus': 1,
          'outstanding_amount': 50, 'debit_to': 'Foreign Receivable - AC',
        }}));
      } else if (segments.contains('Account')) {
        final account = segments.last;
        request.response.write(jsonEncode({'data': {
          'doctype': 'Account',
          'name': account,
          'company': 'Company A',
          'is_group': 0,
          'disabled': 0,
          'account_type': account == 'Foreign Receivable - AC' ? 'Receivable' : 'Bank',
          'account_currency': account == 'Foreign Receivable - AC' ? 'EUR' : 'USD',
        }}));
      } else if (request.method == 'POST' && segments.contains('Journal Entry')) {
        submittedCount++;
        submittedPayload = jsonDecode(await utf8.decoder.bind(request).join()) as core.Map<String, dynamic>;
        request.response.write(jsonEncode({'data': {
          'doctype': 'Journal Entry',
          'name': 'JV-MULTI-0001',
          'company': 'Company A',
          'docstatus': 0,
        }}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      }
      await request.response.close();
    });
    final client = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final result = await client.saveJournalEntryDraft(
        company: 'Company A',
        postingDate: '2026-11-09',
        remark: 'Foreign currency test',
        voucherType: 'Bank Entry',
        chequeNo: 'CHQ-001',
        chequeDate: '2026-11-09',
        billNo: 'BILL-001',
        billDate: '2026-11-08',
        dueDate: '2026-12-08',
        isOpening: 'No',
        modeOfPayment: 'Bank Transfer',
        payToReceivedFrom: 'Main Branch',
        accounts: const [
          {
            'account': 'Foreign Receivable - AC', 'debit': 10, 'credit': 0, 'exchange_rate': 2.5,
            'party_type': 'Customer', 'party': 'CUST-001',
            'reference_type': 'Sales Invoice', 'reference_name': 'SINV-001',
            'reference_due_date': '2026-12-15',
            'is_advance': 'Yes', 'user_remark': 'Line note',
          },
          {'account': 'Local Bank - AC', 'debit': 0, 'credit': 25, 'exchange_rate': 1, 'bank_account': 'BA-001'},
        ],
      );
      expect(result['name'], 'JV-MULTI-0001');
      expect(submittedPayload?['multi_currency'], 1);
      expect(submittedPayload?['voucher_type'], 'Bank Entry');
      expect(submittedPayload?['cheque_no'], 'CHQ-001');
      expect(submittedPayload?['cheque_date'], '2026-11-09');
      expect(submittedPayload?['bill_no'], 'BILL-001');
      expect(submittedPayload?['bill_date'], '2026-11-08');
      expect(submittedPayload?['due_date'], '2026-12-08');
      expect(submittedPayload?['is_opening'], 'No');
      expect(submittedPayload?['mode_of_payment'], 'Bank Transfer');
      expect(submittedPayload?['pay_to_recd_from'], 'Main Branch');
      final rows = submittedPayload?['accounts'] as List;
      expect(rows[0]['account_currency'], 'EUR');
      expect(rows[0]['exchange_rate'], 2.5);
      expect(rows[0]['debit_in_account_currency'], 10);
      expect(rows[0]['debit'], 25);
      expect(rows[0]['party_type'], 'Customer');
      expect(rows[0]['party'], 'CUST-001');
      expect(rows[0]['reference_type'], 'Sales Invoice');
      expect(rows[0]['reference_name'], 'SINV-001');
      expect(rows[1]['bank_account'], 'BA-001');
      expect(rows[0]['reference_due_date'], '2026-12-15');
      expect(rows[0]['is_advance'], 'Yes');
      expect(rows[0]['user_remark'], 'Line note');
      expect(rows[1]['account_currency'], 'USD');
      expect(rows[1]['credit'], 25);

      await expectLater(
        client.saveJournalEntryDraft(
          company: 'Company A',
          postingDate: '2026-11-09',
          remark: 'Mismatched party reference',
          accounts: const [
            {
              'account': 'Foreign Receivable - AC',
              'debit': 10,
              'credit': 0,
              'exchange_rate': 2.5,
              'party_type': 'Customer',
              'party': 'CUST-OTHER',
              'reference_type': 'Sales Invoice',
              'reference_name': 'SINV-001',
            },
            {'account': 'Local Bank - AC', 'debit': 0, 'credit': 25, 'exchange_rate': 1},
          ],
        ),
        throwsA(isA<FormatException>()),
      );
      expect(submittedCount, 1);
    } finally {
      client.dispose();
      await server.close(force: true);
    }
  });


  test('allows repeated account rows when they represent separate journal allocations', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    core.Map<String, dynamic>? payload;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      final segments = request.uri.pathSegments;
      if (segments.contains('Company')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Company', 'name': 'Company A', 'default_currency': 'USD',
        }}));
      } else if (segments.contains('Account')) {
        final account = segments.last;
        request.response.write(jsonEncode({'data': {
          'doctype': 'Account', 'name': account, 'company': 'Company A',
          'is_group': 0, 'disabled': 0, 'account_currency': 'USD',
        }}));
      } else if (request.method == 'POST' && segments.contains('Journal Entry')) {
        payload = jsonDecode(await utf8.decoder.bind(request).join()) as core.Map<String, dynamic>;
        request.response.write(jsonEncode({'data': {
          'doctype': 'Journal Entry', 'name': 'JV-REPEATED-001',
          'company': 'Company A', 'docstatus': 0,
        }}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      }
      await request.response.close();
    });
    final client = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final result = await client.saveJournalEntryDraft(
        company: 'Company A',
        postingDate: '2026-11-10',
        remark: 'Repeated account allocations',
        accounts: const [
          {'account': 'Expense - AC', 'debit': 10, 'credit': 0, 'exchange_rate': 1},
          {'account': 'Expense - AC', 'debit': 15, 'credit': 0, 'exchange_rate': 1},
          {'account': 'Cash - AC', 'debit': 0, 'credit': 25, 'exchange_rate': 1},
        ],
      );
      expect(result['name'], 'JV-REPEATED-001');
      final rows = payload?['accounts'] as List;
      expect(rows.where((row) => row['account'] == 'Expense - AC').length, 2);
    } finally {
      client.dispose();
      await server.close(force: true);
    }
  });

  test('creates a reversal draft with foreign-currency debit and credit sides swapped', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    core.Map<String, dynamic>? payload;
    server.listen((request) async {
      request.response.headers.contentType = ContentType.json;
      final segments = request.uri.pathSegments;
      if (request.method == 'GET' && segments.last == 'JV-ORIGINAL') {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Journal Entry', 'name': 'JV-ORIGINAL',
          'company': 'Company A', 'docstatus': 1,
          'voucher_type': 'Bank Entry', 'cheque_no': 'CHQ-ORIG',
          'cheque_date': '2026-11-09', 'is_opening': 'No',
          'accounts': [
            {
              'account': 'Foreign Receivable - AC',
              'debit_in_account_currency': 10,
              'credit_in_account_currency': 0,
              'debit': 25, 'credit': 0, 'exchange_rate': 2.5,
              'reference_due_date': '2026-12-01',
              'user_remark': 'Original line note',
              'is_advance': 'Yes',
            },
            {
              'account': 'Local Bank - AC',
              'debit_in_account_currency': 0,
              'credit_in_account_currency': 25,
              'debit': 0, 'credit': 25, 'exchange_rate': 1,
            },
          ],
        }}));
      } else if (request.method == 'GET' && segments.contains('Journal Entry')) {
        request.response.write(jsonEncode({'data': []}));
      } else if (request.method == 'GET' && segments.contains('Company')) {
        request.response.write(jsonEncode({'data': {
          'doctype': 'Company', 'name': 'Company A', 'default_currency': 'USD',
        }}));
      } else if (request.method == 'GET' && segments.contains('Account')) {
        final account = segments.last;
        request.response.write(jsonEncode({'data': {
          'doctype': 'Account', 'name': account, 'company': 'Company A',
          'is_group': 0, 'disabled': 0,
          'account_currency': account == 'Foreign Receivable - AC' ? 'EUR' : 'USD',
        }}));
      } else if (request.method == 'POST' && segments.contains('Journal Entry')) {
        payload = jsonDecode(await utf8.decoder.bind(request).join()) as core.Map<String, dynamic>;
        request.response.write(jsonEncode({'data': {
          'doctype': 'Journal Entry', 'name': 'JV-REVERSAL-001',
          'company': 'Company A', 'docstatus': 0,
        }}));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        request.response.write(jsonEncode({'message': 'Not found'}));
      }
      await request.response.close();
    });
    final client = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final result = await client.createJournalEntryReversalDraft(
        name: 'JV-ORIGINAL',
        company: 'Company A',
        postingDate: '2026-11-10',
      );
      expect(result['name'], 'JV-REVERSAL-001');
      expect(payload?['multi_currency'], 1);
      expect(payload?['voucher_type'], 'Bank Entry');
      expect(payload?['cheque_no'], 'CHQ-ORIG');
      expect(payload?['cheque_date'], '2026-11-09');
      final rows = payload?['accounts'] as List;
      expect(rows[0]['credit_in_account_currency'], 10);
      expect(rows[0]['debit_in_account_currency'], 0);
      expect(rows[0]['exchange_rate'], 2.5);
      expect(rows[0]['reference_due_date'], '2026-12-01');
      expect(rows[0]['user_remark'], 'Original line note');
      expect(rows[0]['is_advance'], 'Yes');
      expect(rows[1]['debit_in_account_currency'], 25);
      expect(rows[1]['credit_in_account_currency'], 0);
    } finally {
      client.dispose();
      await server.close(force: true);
    }
  });

  group('Journal Entry draft guards', () {
    test('requires a valid ISO posting date before network access', () async {
      await expectLater(
        api.saveJournalEntryDraft(
          company: 'Company A',
          postingDate: '09/11/2026',
          remark: '',
          accounts: const [
            {'account': 'Cash', 'debit': 10, 'credit': 0},
            {'account': 'Sales', 'debit': 0, 'credit': 10},
          ],
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('requires cheque number and date for Bank Entry before network access', () async {
      await expectLater(
        api.saveJournalEntryDraft(
          company: 'Company A',
          postingDate: '2026-11-09',
          remark: '',
          voucherType: 'Bank Entry',
          accounts: const [
            {'account': 'Cash', 'debit': 10, 'credit': 0},
            {'account': 'Sales', 'debit': 0, 'credit': 10},
          ],
        ),
        throwsA(isA<FormatException>()),
      );
    });

    test('requires at least two account rows before network access', () async {
      await expectLater(
        api.saveJournalEntryDraft(
          company: 'Company A',
          postingDate: '2026-11-09',
          remark: '',
          accounts: const [
            {'account': 'Cash', 'debit': 10, 'credit': 0},
          ],
        ),
        throwsA(isA<FormatException>()),
      );
    });
  });
  test('Journal Entry references use ERPNext get_against_jv permission query', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      expect(request.method, 'GET');
      expect(request.uri.path, '/api/method/frappe.desk.search.search_link');
      expect(request.uri.queryParameters['doctype'], 'Journal Entry');
      expect(
        request.uri.queryParameters['query'],
        'erpnext.accounts.doctype.journal_entry.journal_entry.get_against_jv',
      );
      expect(request.uri.queryParameters['txt'], 'JV');
      final filters = jsonDecode(request.uri.queryParameters['filters']!) as Map;
      expect(filters['account'], 'Debtors - Company A');
      expect(filters['party'], 'CUST-001');
      expect(request.uri.queryParameters['searchfield'], 'name');
      expect(int.parse(request.uri.queryParameters['page_length']!), greaterThan(0));
      expect(request.uri.queryParameters['start'], '0');
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'message': [
        {'value': 'JV-0001', 'description': '2026-11-09 • Opening entry'},
      ]}));
      await request.response.close();
    });
    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final rows = await api.fetchJournalEntryReferenceOptions(
        account: 'Debtors - Company A',
        party: 'CUST-001',
        search: 'JV',
      );
      expect(rows.single['name'], 'JV-0001');
      expect(rows.single['description'], '2026-11-09 • Opening entry');
    } finally {
      api.dispose();
      await server.close(force: true);
    }
  });

}
