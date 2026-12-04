// ignore_for_file: annotate_overrides, library_private_types_in_public_api, prefer_interpolation_to_compose_strings, prefer_const_constructors
part of 'frappe_api.dart';

mixin ReportsApiMixin on _FrappeApiCore {
  Future<List<core.Map<String, dynamic>>> fetchSalesDashboardInvoices({
      required String company,
      required String fromDate,
      required String toDate,
    }) async {
      final normalizedCompany = company.trim();
      final startDate = DateTime.tryParse(fromDate);
      final endDate = DateTime.tryParse(toDate);
      if (normalizedCompany.isEmpty || startDate == null || endDate == null ||
          startDate.isAfter(endDate)) {
        throw const FormatException('حدد الشركة وفترة زمنية صحيحة للوحة المبيعات.');
      }
      const maxRows = 10000;
      final rows = <core.Map<String, dynamic>>[];
      var start = 0;
      while (true) {
        final uri = FrappeApi.buildResourcePageUri(
          baseUrl: _baseUrl,
          resource: 'Sales Invoice',
          fields: const [
            'name', 'customer', 'customer_name', 'posting_date', 'currency',
            'grand_total', 'outstanding_amount', 'status',
          ],
          filters: [
            ['docstatus', '=', 1],
            ['is_return', '=', 0],
            ['company', '=', normalizedCompany],
            ['posting_date', 'between', [fromDate, toDate]],
          ],
          orderBy: 'posting_date desc, name desc',
          start: start,
        );
        final response = await _sendUri('GET', uri);
        final data = _decode(response.body);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception(_message(data, 'تعذر تحميل بيانات لوحة المبيعات. تحقق من صلاحية قراءة Sales Invoice.'));
        }
        final page = data['data'];
        if (page is! List) {
          throw Exception('استجابة لوحة المبيعات من ERPNext غير متوقعة.');
        }
        for (final row in page) {
          if (row is! core.Map<String, dynamic> ||
              row['name'] is! String ||
              row['customer'] is! String ||
              row['currency'] is! String) {
            throw const FormatException('تحتوي بيانات لوحة المبيعات على فاتورة غير مكتملة.');
          }
          final total = double.tryParse(row['grand_total']?.toString() ?? '');
          final outstanding = double.tryParse(row['outstanding_amount']?.toString() ?? '');
          if (total == null || !total.isFinite ||
              outstanding == null || !outstanding.isFinite ||
              outstanding < -0.01 || outstanding > total.abs() + 0.01) {
            throw const FormatException('تحتوي بيانات لوحة المبيعات على مبالغ غير صالحة.');
          }
          rows.add(row);
        }
        if (rows.length > maxRows) {
          throw const FormatException('تجاوزت لوحة المبيعات 10000 فاتورة؛ قلّص الفترة الزمنية.');
        }
        if (page.length < FrappeApi.pageSize) return rows;
        start += page.length;
      }
    }


  Future<core.Map<String, dynamic>> fetchSalesDashboardSummary({
      required String company,
      required String fromDate,
      required String toDate,
    }) async {
      final normalizedCompany = company.trim();
      final startDate = DateTime.tryParse(fromDate);
      final endDate = DateTime.tryParse(toDate);
      if (normalizedCompany.isEmpty || startDate == null || endDate == null ||
          startDate.isAfter(endDate) ||
          startDate.toIso8601String().substring(0, 10) != fromDate ||
          endDate.toIso8601String().substring(0, 10) != toDate) {
        throw const FormatException('حدد الشركة وفترة زمنية صحيحة للوحة المبيعات.');
      }
      final filters = <List<dynamic>>[
        ['docstatus', '=', 1],
        ['is_return', '=', 0],
        ['company', '=', normalizedCompany],
        ['posting_date', 'between', [fromDate, toDate]],
      ];
      Future<List<core.Map<String, dynamic>>> groupedRows({
        required List<dynamic> fields,
        required String groupBy,
        required String orderBy,
        List<List<dynamic>>? filtersOverride,
        int start = 0,
        int pageLength = 500,
      }) async {
        final uri = Uri.parse('$_baseUrl/api/method/frappe.client.get_list').replace(
          queryParameters: {
            'doctype': 'Sales Invoice',
            'fields': jsonEncode(fields),
            'filters': jsonEncode(filtersOverride ?? filters),
            'group_by': groupBy,
            'order_by': orderBy,
            'limit_start': start.toString(),
            'limit_page_length': pageLength.toString(),
          },
        );
        final response = await _sendUri('GET', uri);
        final data = _decode(response.body);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception(_message(data, 'تعذر تحميل التجميعات الخادمية للوحة المبيعات.'));
        }
        final rows = data['message'];
        if (rows is! List) throw const FormatException('استجابة تجميعات لوحة المبيعات غير متوقعة.');
        return rows.whereType<core.Map<String, dynamic>>()
            .map((row) => core.Map<String, dynamic>.from(row)).toList(growable: false);
      }

      final currencyRows = await groupedRows(
        fields: const [
          'currency',
          {'SUM': 'grand_total', 'as': 'total'},
          {'SUM': 'outstanding_amount', 'as': 'outstanding'},
          {'COUNT': 'name', 'as': 'invoice_count'},
        ],
        groupBy: 'currency',
        orderBy: 'currency asc',
        pageLength: 1000,
      );
      final totalsByCurrency = <String, core.Map<String, dynamic>>{};
      var invoiceCount = 0;
      for (final row in currencyRows) {
        final currency = row['currency']?.toString().trim() ?? '';
        final total = double.tryParse(row['total']?.toString() ?? '');
        final outstanding = double.tryParse(row['outstanding']?.toString() ?? '');
        final count = int.tryParse(row['invoice_count']?.toString() ?? '');
        if (currency.isEmpty || total == null || outstanding == null || count == null ||
            !total.isFinite || !outstanding.isFinite || count < 0 ||
            outstanding < -0.01 || outstanding > total.abs() + 0.01) {
          throw const FormatException('أعاد ERPNext إجماليات مبيعات أو أرصدة غير صالحة.');
        }
        invoiceCount += count;
        totalsByCurrency[currency] = {
          'currency': currency,
          'total': total,
          'outstanding': outstanding,
          'invoice_count': count,
          'return_total': 0.0,
          'return_invoice_count': 0,
          'net_total': total,
        };
      }
      final returnRows = await groupedRows(
        fields: const [
          'currency',
          {'SUM': 'grand_total', 'as': 'total'},
          {'COUNT': 'name', 'as': 'invoice_count'},
        ],
        groupBy: 'currency',
        orderBy: 'currency asc',
        filtersOverride: [
          ['docstatus', '=', 1],
          ['is_return', '=', 1],
          ['company', '=', normalizedCompany],
          ['posting_date', 'between', [fromDate, toDate]],
        ],
        pageLength: 1000,
      );
      for (final row in returnRows) {
        final currency = row['currency']?.toString().trim() ?? '';
        final rawTotal = double.tryParse(row['total']?.toString() ?? '');
        final count = int.tryParse(row['invoice_count']?.toString() ?? '');
        if (currency.isEmpty || rawTotal == null || !rawTotal.isFinite ||
            count == null || count < 0) {
          throw const FormatException('أعاد ERPNext إجماليات مرتجعات غير صالحة.');
        }
        final returnTotal = rawTotal.abs();
        final entry = totalsByCurrency.putIfAbsent(currency, () => {
          'currency': currency,
          'total': 0.0,
          'outstanding': 0.0,
          'invoice_count': 0,
          'return_total': 0.0,
          'return_invoice_count': 0,
          'net_total': 0.0,
        });
        entry['return_total'] = returnTotal;
        entry['return_invoice_count'] = count;
        entry['net_total'] = (entry['total'] as double) - returnTotal;
      }
      final currencyTotals = totalsByCurrency.values.toList()
        ..sort((a, b) => (a['currency'] as String).compareTo(b['currency'] as String));

      Future<List<core.Map<String, dynamic>>> fetchDailyTotals({
        required List<List<dynamic>> dailyFilters,
      }) async {
        final result = <core.Map<String, dynamic>>[];
        var offset = 0;
        while (true) {
          final page = await groupedRows(
            fields: const [
              'posting_date',
              'currency',
              {'SUM': 'grand_total', 'as': 'total'},
              {'COUNT': 'name', 'as': 'invoice_count'},
            ],
            groupBy: 'posting_date, currency',
            orderBy: 'posting_date asc, currency asc',
            filtersOverride: dailyFilters,
            start: offset,
            pageLength: 500,
          );
          result.addAll(page);
          if (result.length > 10000) {
            throw const FormatException('تجاوزت بيانات الاتجاه الشهري 10000 مجموعة؛ قلّص فترة التقرير.');
          }
          if (page.length < 500) break;
          offset += page.length;
        }
        return result;
      }

      final dailySales = await fetchDailyTotals(dailyFilters: filters);
      final dailyReturns = await fetchDailyTotals(dailyFilters: [
        ['docstatus', '=', 1],
        ['is_return', '=', 1],
        ['company', '=', normalizedCompany],
        ['posting_date', 'between', [fromDate, toDate]],
      ]);
      final monthlyByCurrency = <String, Map<String, core.Map<String, dynamic>>>{};
      void addMonthlyRows(List<core.Map<String, dynamic>> rows, {required bool isReturn}) {
        for (final row in rows) {
          final postingDate = row['posting_date']?.toString() ?? '';
          final currency = row['currency']?.toString().trim() ?? '';
          final rawAmount = double.tryParse(row['total']?.toString() ?? '');
          final count = int.tryParse(row['invoice_count']?.toString() ?? '');
          if (postingDate.length < 7 || DateTime.tryParse(postingDate) == null ||
              currency.isEmpty || rawAmount == null || !rawAmount.isFinite ||
              count == null || count < 0) {
            throw const FormatException('أعاد ERPNext تجميعاً يومياً غير صالح للوحة المبيعات.');
          }
          final month = postingDate.substring(0, 7);
          final months = monthlyByCurrency.putIfAbsent(currency, () => {});
          final entry = months.putIfAbsent(month, () => {
            'month': month,
            'total': 0.0,
            'return_total': 0.0,
            'net_total': 0.0,
            'invoice_count': 0,
            'return_invoice_count': 0,
          });
          if (isReturn) {
            entry['return_total'] = (entry['return_total'] as double) + rawAmount.abs();
            entry['return_invoice_count'] = (entry['return_invoice_count'] as int) + count;
          } else {
            entry['total'] = (entry['total'] as double) + rawAmount;
            entry['invoice_count'] = (entry['invoice_count'] as int) + count;
          }
          entry['net_total'] = (entry['total'] as double) - (entry['return_total'] as double);
        }
      }
      addMonthlyRows(dailySales, isReturn: false);
      addMonthlyRows(dailyReturns, isReturn: true);
      final monthlyTotalsByCurrency = <String, List<core.Map<String, dynamic>>>{
        for (final entry in monthlyByCurrency.entries)
          entry.key: entry.value.values.toList()
            ..sort((a, b) => (a['month'] as String).compareTo(b['month'] as String)),
      };

      final customerRows = <core.Map<String, dynamic>>[];
      var customerOffset = 0;
      while (true) {
        final page = await groupedRows(
          fields: const [
            'currency', 'customer', 'customer_name',
            {'SUM': 'grand_total', 'as': 'total'},
          ],
          groupBy: 'currency, customer, customer_name',
          orderBy: 'currency asc, customer asc',
          start: customerOffset,
          pageLength: 500,
        );
        customerRows.addAll(page);
        if (customerRows.length > 10000) {
          throw const FormatException('تجاوز عدد مجموعات العملاء 10000؛ قلّص فترة التقرير.');
        }
        if (page.length < 500) break;
        customerOffset += page.length;
      }

      final customersByCurrency = <String, List<core.Map<String, dynamic>>>{};
      for (final row in customerRows) {
        final currency = row['currency']?.toString().trim() ?? '';
        final customer = row['customer']?.toString().trim() ?? '';
        final total = double.tryParse(row['total']?.toString() ?? '');
        if (currency.isEmpty || customer.isEmpty || total == null || !total.isFinite) {
          throw const FormatException('أعاد ERPNext تجميع عملاء غير صالح للوحة المبيعات.');
        }
        customersByCurrency.putIfAbsent(currency, () => [])
            .add({
              'customer': customer,
              'customer_name': row['customer_name']?.toString().trim().isNotEmpty == true
                  ? row['customer_name'].toString()
                  : customer,
              'total': total,
            });
      }
      for (final rows in customersByCurrency.values) {
        rows.sort((a, b) => (b['total'] as double).compareTo(a['total'] as double));
      }
      return {
        'currency_totals': currencyTotals,
        'top_customers_by_currency': {
          for (final entry in customersByCurrency.entries)
            entry.key: entry.value.take(5).toList(growable: false),
        },
        'monthly_totals_by_currency': monthlyTotalsByCurrency,
        'total_invoices': invoiceCount,
      };
    }

  Future<List<core.Map<String, dynamic>>> fetchOutstandingInvoices({
      required bool receivable,
      String? company,
    }) async {
      const maxRows = 10000;
      final doctype = receivable ? 'Sales Invoice' : 'Purchase Invoice';
      final partyField = receivable ? 'customer' : 'supplier';
      final partyNameField = receivable ? 'customer_name' : 'supplier_name';
      final filters = <List<dynamic>>[
        ['docstatus', '=', 1],
        ['outstanding_amount', '>', 0],
        ['is_return', '=', 0],
        if (company != null && company.trim().isNotEmpty)
          ['company', '=', company.trim()],
      ];
      final rows = <core.Map<String, dynamic>>[];
      var start = 0;
      while (true) {
        final uri = FrappeApi.buildResourcePageUri(
          baseUrl: _baseUrl,
          resource: doctype,
          fields: [
            'name', partyField, partyNameField, 'company', 'posting_date',
            'due_date', 'currency', 'grand_total', 'outstanding_amount',
          ],
          filters: filters,
          orderBy: 'due_date asc, posting_date asc, name asc',
          start: start,
        );
        final response = await _sendUri('GET', uri);
        final data = _decode(response.body);
        if (response.statusCode < 200 || response.statusCode >= 300) {
          throw Exception(_message(
            data,
            receivable
                ? 'تعذر تحميل الفواتير المستحقة للعملاء.'
                : 'تعذر تحميل الفواتير المستحقة للموردين.',
          ));
        }
        final page = data['data'];
        if (page is! List) {
          throw Exception('استجابة تقرير الفواتير المستحقة غير متوقعة.');
        }
        final validRows = page.whereType<core.Map<String, dynamic>>().toList();
        rows.addAll(validRows);
        if (rows.length > maxRows) {
          throw const FormatException(
            'تجاوز التقرير 10000 فاتورة مستحقة؛ حدد شركة لتقليل نطاق التقرير.',
          );
        }
        if (page.length < FrappeApi.pageSize) return rows;
        start += page.length;
      }
    }



  // Standard ERPNext Script Reports commonly declare filters in their JS file.
  // Parse only static literals from get_script(); never execute server JS.
  List<String> _splitReportJsTopLevel(String source) {
    final parts = <String>[];
    var start = 0;
    var round = 0, square = 0, curly = 0;
    String? quote;
    var escaped = false;
    var lineComment = false, blockComment = false;
    for (var i = 0; i < source.length; i++) {
      final char = source[i];
      final next = i + 1 < source.length ? source[i + 1] : '';
      if (lineComment) { if (char == '\n') lineComment = false; continue; }
      if (blockComment) {
        if (char == '*' && next == '/') { blockComment = false; i++; }
        continue;
      }
      if (quote != null) {
        if (escaped) { escaped = false; continue; }
        if (char == '\\') { escaped = true; continue; }
        if (char == quote) quote = null;
        continue;
      }
      if (char == '/' && next == '/') { lineComment = true; i++; continue; }
      if (char == '/' && next == '*') { blockComment = true; i++; continue; }
      if (char == "'" || char == '"') { quote = char; continue; }
      if (char == '(') round++;
      if (char == ')' && round > 0) round--;
      if (char == '[') square++;
      if (char == ']' && square > 0) square--;
      if (char == '{') curly++;
      if (char == '}' && curly > 0) curly--;
      if (char == ',' && round == 0 && square == 0 && curly == 0) {
        parts.add(source.substring(start, i).trim());
        start = i + 1;
      }
    }
    final tail = source.substring(start).trim();
    if (tail.isNotEmpty) parts.add(tail);
    return parts;
  }

  int _reportJsMatchingDelimiter(String source, int opening, String left, String right) {
    var depth = 0;
    String? quote;
    var escaped = false;
    var lineComment = false, blockComment = false;
    for (var i = opening; i < source.length; i++) {
      final char = source[i];
      final next = i + 1 < source.length ? source[i + 1] : '';
      if (lineComment) { if (char == '\n') lineComment = false; continue; }
      if (blockComment) {
        if (char == '*' && next == '/') { blockComment = false; i++; }
        continue;
      }
      if (quote != null) {
        if (escaped) { escaped = false; continue; }
        if (char == '\\') { escaped = true; continue; }
        if (char == quote) quote = null;
        continue;
      }
      if (char == '/' && next == '/') { lineComment = true; i++; continue; }
      if (char == '/' && next == '*') { blockComment = true; i++; continue; }
      if (char == "'" || char == '"') { quote = char; continue; }
      if (char == left) depth++;
      if (char == right) {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }

  String? _reportJsString(String source) {
    final value = source.trim();
    if (value.length < 2 || !((value.startsWith("'") && value.endsWith("'")) ||
        (value.startsWith('"') && value.endsWith('"')))) return null;
    return value.substring(1, value.length - 1)
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\r', '\r')
        .replaceAll(r'\t', '\t')
        .replaceAll(r"\'", "'")
        .replaceAll(r'\"', '"')
        .replaceAll(r'\\', '\\');
  }

  int _reportJsTopLevelColon(String source) {
    var round = 0, square = 0, curly = 0;
    String? quote;
    var escaped = false;
    for (var i = 0; i < source.length; i++) {
      final char = source[i];
      if (quote != null) {
        if (escaped) { escaped = false; continue; }
        if (char == '\\') { escaped = true; continue; }
        if (char == quote) quote = null;
        continue;
      }
      if (char == "'" || char == '"') { quote = char; continue; }
      if (char == '(') round++;
      if (char == ')' && round > 0) round--;
      if (char == '[') square++;
      if (char == ']' && square > 0) square--;
      if (char == '{') curly++;
      if (char == '}' && curly > 0) curly--;
      if (char == ':' && round == 0 && square == 0 && curly == 0) return i;
    }
    return -1;
  }

  static const Object _reportJsUnparsed = Object();

  dynamic _parseStaticReportJsValue(String source) {
    final value = source.trim();
    final string = _reportJsString(value);
    if (string != null) return string;
    if (value == 'true') return true;
    if (value == 'false') return false;
    if (value == 'null') return null;
    final number = num.tryParse(value);
    if (number != null) return number;
    if (value.startsWith('__(') && value.endsWith(')')) {
      return _parseStaticReportJsValue(value.substring(3, value.length - 1));
    }
    if (value.startsWith('[') && value.endsWith(']')) {
      final body = value.substring(1, value.length - 1);
      return _splitReportJsTopLevel(body)
          .map(_parseStaticReportJsValue)
          .where((item) => !identical(item, _reportJsUnparsed))
          .toList(growable: false);
    }
    if (value.startsWith('{') && value.endsWith('}')) {
      final body = value.substring(1, value.length - 1);
      final result = <String, dynamic>{};
      for (final entry in _splitReportJsTopLevel(body)) {
        final colon = _reportJsTopLevelColon(entry);
        if (colon < 0) continue;
        final key = entry.substring(0, colon).trim().replaceAll(RegExp(r'''^['"]|['"]
    required String reportName,
  }) async {
    final name = reportName.trim();
    if (name.isEmpty) throw const FormatException('اسم التقرير غير صالح.');
    final uri = Uri.parse('$_baseUrl/api/method/frappe.desk.query_report.get_script')
        .replace(queryParameters: {'report_name': name});
    final response = await _sendUri('GET', uri);
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data, 'تعذر تحميل تعريف التقرير أو صلاحية الوصول إليه.'));
    }
    final message = data['message'];
    if (message is! core.Map) {
      throw const FormatException('استجابة تعريف التقرير غير متوقعة.');
    }
    final rawFilters = message['filters'];
    var filters = rawFilters is List
        ? rawFilters.whereType<core.Map>().map((row) =>
            core.Map<String, dynamic>.from(row)).toList(growable: false)
        : <core.Map<String, dynamic>>[];
    // Script Report filters are often declared in report JS, not Report.filters.
    // Recover static literals only; client scripts and callbacks are never run.
    if (filters.isEmpty && message['script'] is String) {
      final script = message['script'] as String;
      filters = _extractStaticReportFilters(script);
      // Stock Balance delegates its filter array to a shared ERPNext helper,
      // so get_script returns no inline literal to parse. Mirror only that
      // helper's declarative field metadata; no helper JavaScript is executed.
      if (filters.isEmpty && script.contains('get_stock_balance_report_settings()')) {
        filters = _stockBalanceReportFilters();
      }
    }
    return <String, dynamic>{'name': name, 'filters': filters};
  }

  Future<core.Map<String, dynamic>> runStandardReport({
      required String reportName,
      required core.Map<String, dynamic> filters,
    }) async {
      if (reportName.trim().isEmpty) {
        throw const FormatException('اسم التقرير غير صالح.');
      }
      final response = await _sendJson(
        'POST',
        '/api/method/frappe.desk.query_report.run',
        {
          'report_name': reportName,
          'filters': filters,
          'ignore_prepared_report': true,
        },
      );
      final data = _decode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(_message(data, 'تعذر تشغيل تقرير $reportName. تحقق من صلاحيات التقرير.'));
      }
      final message = data['message'];
      if (message is! core.Map) {
        throw Exception('استجابة تقرير $reportName من ERPNext غير متوقعة.');
      }
      final result = core.Map<String, dynamic>.from(message);
      if (result['columns'] is! List || result['result'] is! List) {
        throw Exception('لم يُرجع ERPNext أعمدة وبيانات صالحة لتقرير $reportName.');
      }
      return result;
    }
}
''), '');
        if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*
    required String reportName,
  }) async {
    final name = reportName.trim();
    if (name.isEmpty) throw const FormatException('اسم التقرير غير صالح.');
    final uri = Uri.parse('$_baseUrl/api/method/frappe.desk.query_report.get_script')
        .replace(queryParameters: {'report_name': name});
    final response = await _sendUri('GET', uri);
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data, 'تعذر تحميل تعريف التقرير أو صلاحية الوصول إليه.'));
    }
    final message = data['message'];
    if (message is! core.Map) {
      throw const FormatException('استجابة تعريف التقرير غير متوقعة.');
    }
    final rawFilters = message['filters'];
    final filters = rawFilters is List
        ? rawFilters.whereType<core.Map>().map((row) =>
            core.Map<String, dynamic>.from(row)).toList(growable: false)
        : <core.Map<String, dynamic>>[];
    return <String, dynamic>{
      'name': name,
      'filters': filters,
    };
  }

  Future<core.Map<String, dynamic>> runStandardReport({
      required String reportName,
      required core.Map<String, dynamic> filters,
    }) async {
      if (reportName.trim().isEmpty) {
        throw const FormatException('اسم التقرير غير صالح.');
      }
      final response = await _sendJson(
        'POST',
        '/api/method/frappe.desk.query_report.run',
        {
          'report_name': reportName,
          'filters': filters,
          'ignore_prepared_report': true,
        },
      );
      final data = _decode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(_message(data, 'تعذر تشغيل تقرير $reportName. تحقق من صلاحيات التقرير.'));
      }
      final message = data['message'];
      if (message is! core.Map) {
        throw Exception('استجابة تقرير $reportName من ERPNext غير متوقعة.');
      }
      final result = core.Map<String, dynamic>.from(message);
      if (result['columns'] is! List || result['result'] is! List) {
        throw Exception('لم يُرجع ERPNext أعمدة وبيانات صالحة لتقرير $reportName.');
      }
      return result;
    }
}
).hasMatch(key)) continue;
        final parsed = _parseStaticReportJsValue(entry.substring(colon + 1));
        if (!identical(parsed, _reportJsUnparsed)) result[key] = parsed;
      }
      return result;
    }
    return _reportJsUnparsed;
  }

  List<core.Map<String, dynamic>> _extractStaticReportFilters(String script) {
    final match = RegExp(r'\bfilters\s*:\s*\[').firstMatch(script);
    if (match == null) return const [];
    final opening = script.indexOf('[', match.start);
    final closing = _reportJsMatchingDelimiter(script, opening, '[', ']');
    if (closing < 0) return const [];
    final body = script.substring(opening + 1, closing);
    final filters = <core.Map<String, dynamic>>[];
    for (final entry in _splitReportJsTopLevel(body)) {
      if (!entry.startsWith('{') || !entry.endsWith('}')) continue;
      final parsed = _parseStaticReportJsValue(entry);
      if (parsed is! Map) continue;
      final filter = <String, dynamic>{};
      for (final key in const [
        'fieldname', 'label', 'fieldtype', 'options', 'reqd', 'default',
        'depends_on', 'mandatory_depends_on', 'read_only', 'read_only_depends_on',
        'hidden', 'description', 'placeholder',
      ]) {
        if (parsed.containsKey(key)) filter[key] = parsed[key];
      }
      if (filter['fieldtype'] == 'Break' ||
          (filter['fieldname'] is String && (filter['fieldname'] as String).isNotEmpty)) {
        filters.add(filter);
      }
    }
    return filters;
  }


  List<core.Map<String, dynamic>> _stockBalanceReportFilters() => [
    {'fieldname': 'company', 'label': 'Company', 'fieldtype': 'Link', 'options': 'Company'},
    {'fieldname': 'from_date', 'label': 'From Date', 'fieldtype': 'Date', 'reqd': 1},
    {'fieldname': 'to_date', 'label': 'To Date', 'fieldtype': 'Date', 'reqd': 1},
    {'fieldname': 'item_group', 'label': 'Item Group', 'fieldtype': 'Link', 'options': 'Item Group'},
    {'fieldname': 'item_code', 'label': 'Items', 'fieldtype': 'MultiSelectList', 'options': 'Item'},
    {'fieldname': 'warehouse', 'label': 'Warehouses', 'fieldtype': 'MultiSelectList', 'options': 'Warehouse'},
    {'fieldname': 'warehouse_type', 'label': 'Warehouse Type', 'fieldtype': 'Link', 'options': 'Warehouse Type'},
    {'fieldname': 'valuation_field_type', 'label': 'Valuation Field Type', 'fieldtype': 'Select', 'options': 'Currency\nFloat', 'default': 'Currency'},
    {'fieldname': 'include_uom', 'label': 'Include UOM', 'fieldtype': 'Link', 'options': 'UOM'},
    {'fieldname': 'show_alt_uom_balance', 'label': 'Show Alternate UOM Balance', 'fieldtype': 'Check', 'default': 0},
    {'fieldname': 'show_variant_attributes', 'label': 'Show Variant Attributes', 'fieldtype': 'Check'},
    {'fieldname': 'show_stock_ageing_data', 'label': 'Show Stock Ageing Data', 'fieldtype': 'Check'},
    {'fieldname': 'ignore_closing_balance', 'label': 'Ignore Closing Balance', 'fieldtype': 'Check', 'default': 0},
    {'fieldname': 'include_zero_stock_items', 'label': 'Include Zero Stock Items', 'fieldtype': 'Check', 'default': 1},
    {'fieldname': 'show_dimension_wise_stock', 'label': 'Show Dimension Wise Stock', 'fieldtype': 'Check', 'default': 0},
  ];

  Future<core.Map<String, dynamic>> fetchWorkspaceReportDefinition({
    required String reportName,
  }) async {
    final name = reportName.trim();
    if (name.isEmpty) throw const FormatException('اسم التقرير غير صالح.');
    final uri = Uri.parse('$_baseUrl/api/method/frappe.desk.query_report.get_script')
        .replace(queryParameters: {'report_name': name});
    final response = await _sendUri('GET', uri);
    final data = _decode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(_message(data, 'تعذر تحميل تعريف التقرير أو صلاحية الوصول إليه.'));
    }
    final message = data['message'];
    if (message is! core.Map) {
      throw const FormatException('استجابة تعريف التقرير غير متوقعة.');
    }
    final rawFilters = message['filters'];
    final filters = rawFilters is List
        ? rawFilters.whereType<core.Map>().map((row) =>
            core.Map<String, dynamic>.from(row)).toList(growable: false)
        : <core.Map<String, dynamic>>[];
    return <String, dynamic>{
      'name': name,
      'filters': filters,
    };
  }

  Future<core.Map<String, dynamic>> runStandardReport({
      required String reportName,
      required core.Map<String, dynamic> filters,
    }) async {
      if (reportName.trim().isEmpty) {
        throw const FormatException('اسم التقرير غير صالح.');
      }
      final response = await _sendJson(
        'POST',
        '/api/method/frappe.desk.query_report.run',
        {
          'report_name': reportName,
          'filters': filters,
          'ignore_prepared_report': true,
        },
      );
      final data = _decode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(_message(data, 'تعذر تشغيل تقرير $reportName. تحقق من صلاحيات التقرير.'));
      }
      final message = data['message'];
      if (message is! core.Map) {
        throw Exception('استجابة تقرير $reportName من ERPNext غير متوقعة.');
      }
      final result = core.Map<String, dynamic>.from(message);
      if (result['columns'] is! List || result['result'] is! List) {
        throw Exception('لم يُرجع ERPNext أعمدة وبيانات صالحة لتقرير $reportName.');
      }
      return result;
    }
}
