class ReportFilterParser {
  static final Object _unparsed = Object();

  static List<String> _splitTopLevel(String source) {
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
      if (char == "'" || char == '"' || char == '`') { quote = char; continue; }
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

  static int _matchingDelimiter(String source, int opening, String left, String right) {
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
      if (char == "'" || char == '"' || char == '`') { quote = char; continue; }
      if (char == left) depth++;
      if (char == right) {
        depth--;
        if (depth == 0) return i;
      }
    }
    return -1;
  }

  static String? _readString(String source) {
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

  static int _topLevelColon(String source) {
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
      if (char == "'" || char == '"' || char == '`') { quote = char; continue; }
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

  static dynamic _parseStaticValue(String source) {
    final value = source.trim();
    final string = _readString(value);
    if (string != null) return string;
    if (value == 'true') return true;
    if (value == 'false') return false;
    if (value == 'null') return null;
    final number = num.tryParse(value);
    if (number != null) return number;
    if (value.startsWith('__(') && value.endsWith(')')) {
      return _parseStaticValue(value.substring(3, value.length - 1));
    }
    if (value.startsWith('[') && value.endsWith(']')) {
      final body = value.substring(1, value.length - 1);
      return _splitTopLevel(body)
          .map(_parseStaticValue)
          .where((item) => !identical(item, _unparsed))
          .toList(growable: false);
    }
    if (value.startsWith('{') && value.endsWith('}')) {
      final body = value.substring(1, value.length - 1);
      final result = <String, dynamic>{};
      for (final entry in _splitTopLevel(body)) {
        final colon = _topLevelColon(entry);
        if (colon < 0) continue;
        final key = entry.substring(0, colon).trim()
            .replaceAll(RegExp(r'''^['"]|['"]$'''), '');
        if (!RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(key)) continue;
        final parsed = _parseStaticValue(entry.substring(colon + 1));
        if (!identical(parsed, _unparsed)) result[key] = parsed;
      }
      return result;
    }
    return _unparsed;
  }

  static List<Map<String, dynamic>> extractStaticFilters(String script) {
    final match = RegExp(r'\bfilters\s*:\s*\[').firstMatch(script);
    if (match == null) return const [];
    final opening = script.indexOf('[', match.start);
    final closing = _matchingDelimiter(script, opening, '[', ']');
    if (closing < 0) return const [];
    final body = script.substring(opening + 1, closing);
    final filters = <Map<String, dynamic>>[];
    for (final entry in _splitTopLevel(body)) {
      if (!entry.startsWith('{') || !entry.endsWith('}')) continue;
      final parsed = _parseStaticValue(entry);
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

  static List<Map<String, dynamic>> salesTrendsFilters() => [
    {'fieldname': 'company', 'label': 'Company', 'fieldtype': 'Link', 'options': 'Company'},
    {'fieldname': 'period', 'label': 'Period', 'fieldtype': 'Select', 'options': [
      {'value': 'Monthly', 'label': 'Monthly'},
      {'value': 'Quarterly', 'label': 'Quarterly'},
      {'value': 'Half-Yearly', 'label': 'Half-Yearly'},
      {'value': 'Yearly', 'label': 'Yearly'},
    ], 'default': 'Monthly'},
    {'fieldname': 'based_on', 'label': 'Based On', 'fieldtype': 'Select', 'options': [
      {'value': 'Item', 'label': 'Item'},
      {'value': 'Item Group', 'label': 'Item Group'},
      {'value': 'Customer', 'label': 'Customer'},
      {'value': 'Customer Group', 'label': 'Customer Group'},
      {'value': 'Territory', 'label': 'Territory'},
      {'value': 'Project', 'label': 'Project'},
    ], 'default': 'Item'},
    {'fieldname': 'group_by', 'label': 'Group By', 'fieldtype': 'Select', 'options': [
      '', {'value': 'Item', 'label': 'Item'}, {'value': 'Customer', 'label': 'Customer'},
    ], 'default': ''},
    {'fieldname': 'fiscal_year', 'label': 'Fiscal Year', 'fieldtype': 'Link', 'options': 'Fiscal Year'},
    {'fieldname': 'item_code', 'label': 'Item', 'fieldtype': 'MultiSelectList', 'options': 'Item'},
  ];

  static List<Map<String, dynamic>> purchaseTrendsFilters() => [
    {'fieldname': 'company', 'label': 'Company', 'fieldtype': 'Link', 'options': 'Company', 'reqd': 1},
    {'fieldname': 'period', 'label': 'Period', 'fieldtype': 'Select', 'options': [
      {'value': 'Monthly', 'label': 'Monthly'},
      {'value': 'Quarterly', 'label': 'Quarterly'},
      {'value': 'Half-Yearly', 'label': 'Half-Yearly'},
      {'value': 'Yearly', 'label': 'Yearly'},
    ], 'default': 'Monthly'},
    {'fieldname': 'fiscal_year', 'label': 'Fiscal Year', 'fieldtype': 'Link', 'options': 'Fiscal Year'},
    {'fieldname': 'based_on', 'label': 'Based On', 'fieldtype': 'Select', 'options': [
      {'value': 'Item', 'label': 'Item'},
      {'value': 'Item Group', 'label': 'Item Group'},
      {'value': 'Supplier', 'label': 'Supplier'},
      {'value': 'Supplier Group', 'label': 'Supplier Group'},
      {'value': 'Project', 'label': 'Project'},
    ], 'default': 'Item'},
    {'fieldname': 'group_by', 'label': 'Group By', 'fieldtype': 'Select', 'options': [
      '', {'value': 'Item', 'label': 'Item'}, {'value': 'Supplier', 'label': 'Supplier'},
    ], 'default': ''},
    {'fieldname': 'item_code', 'label': 'Item', 'fieldtype': 'MultiSelectList', 'options': 'Item'},
  ];

  static List<Map<String, dynamic>> stockBalanceFilters() => [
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
}
