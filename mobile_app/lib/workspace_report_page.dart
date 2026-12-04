import 'dart:typed_data';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:excel/excel.dart';
import 'package:share_plus/share_plus.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'api/frappe_api.dart';
import 'models/erp_models.dart';

class WorkspaceReportPage extends StatefulWidget {
  const WorkspaceReportPage({
    super.key,
    required this.api,
    required this.reportName,
    required this.companies,
    this.initialFilters = const {},
  });

  final FrappeApi api;
  final String reportName;
  final List<ErpCompany> companies;
  final Map<String, dynamic> initialFilters;

  @override
  State<WorkspaceReportPage> createState() => _WorkspaceReportPageState();
}

class _WorkspaceReportPageState extends State<WorkspaceReportPage> {
  final _formKey = GlobalKey<FormState>();
  final Map<String, TextEditingController> _controllers = {};
  final Map<String, dynamic> _values = {};
  final TextEditingController _resultSearchController = TextEditingController();
  String _resultSearch = '';
  int? _sortColumnIndex;
  bool _sortAscending = true;
  List<Map<String, dynamic>> _filters = const [];
  List<dynamic> _columns = const [];
  List<dynamic> _summary = const [];
  Map<String, dynamic>? _chart;
  List<Map<String, dynamic>> _rows = const [];
  bool _loadingDefinition = true;
  bool _running = false;
  bool _linkSearchLoading = false;
  String? _error;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _loadDefinition();
  }

  @override
  void dispose() {
    _generation++;
    _resultSearchController.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _loadDefinition() async {
    final generation = ++_generation;
    setState(() {
      _loadingDefinition = true;
      _error = null;
    });
    try {
      final definition = await widget.api.fetchWorkspaceReportDefinition(
        reportName: widget.reportName,
      );
      if (!mounted || generation != _generation) return;
      final filters = (definition['filters'] as List? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList(growable: false);
      for (final filter in filters) {
        final fieldname = filter['fieldname']?.toString().trim() ?? '';
        if (fieldname.isEmpty) continue;
        final type = filter['fieldtype']?.toString() ?? 'Data';
        var initial = widget.initialFilters[fieldname] ?? filter['default'];
        if (initial is String &&
            (initial.startsWith('frappe.') || initial.startsWith('eval:') ||
             initial.contains('function('))) {
          initial = null;
        }
        if (initial == null || initial.toString().isEmpty) {
          if (fieldname == 'company' && widget.companies.isNotEmpty) {
            initial = widget.companies.first.name;
          } else if (fieldname == 'fiscal_year' && type == 'Link') {
            try {
              final today = _dateText(DateTime.now());
              final years = await widget.api.fetchDocTypeRows(
                doctype: 'Fiscal Year',
                fields: const ['year_start_date', 'year_end_date'],
                filters: [
                  ['year_start_date', '<=', today],
                  ['year_end_date', '>=', today],
                ],
                orderBy: 'year_start_date desc',
              );
              if (years.isNotEmpty) initial = years.first['name'];
            } catch (_) {
              // Keep the field selectable when the site does not expose fiscal-year reads.
            }
          } else if (type == 'Date' &&
              const {'to_date', 'report_date', 'posting_date'}.contains(fieldname)) {
            initial = _dateText(DateTime.now());
          } else if (type == 'Date' && fieldname == 'from_date') {
            final today = DateTime.now();
            final previousMonth = DateTime(today.year, today.month - 1, 1);
            final lastDay = DateTime(previousMonth.year, previousMonth.month + 1, 0).day;
            initial = _dateText(DateTime(previousMonth.year, previousMonth.month,
                today.day < lastDay ? today.day : lastDay));
          }
        }
        if (type == 'Check') {
          _values[fieldname] = initial == 1 || initial == true ||
              initial?.toString() == '1';
        } else if (type == 'MultiSelectList') {
          _values[fieldname] = initial is List
              ? initial.map((value) => value.toString()).toList()
              : <String>[];
        } else {
          final text = initial?.toString() ?? '';
          _values[fieldname] = text;
          _controllers[fieldname] = TextEditingController(text: text);
        }
      }
      setState(() {
        _filters = filters;
        _loadingDefinition = false;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _loadingDefinition = false;
      });
    }
  }

  bool _evaluateFilterDependency(String? expression) {
    var rule = expression?.trim() ?? '';
    if (rule.isEmpty) return true;
    if (rule.startsWith('eval:')) rule = rule.substring(5).trim();
    final orParts = rule.split('||');
    if (orParts.length > 1) {
      return orParts.any(_evaluateFilterDependency);
    }
    final andParts = rule.split('&&');
    if (andParts.length > 1) {
      return andParts.every(_evaluateFilterDependency);
    }
    String? comparisonOperator;
    var operatorIndex = -1;
    for (final candidate in const ['===', '!==', '==', '!=']) {
      final index = rule.indexOf(candidate);
      if (index >= 0) {
        comparisonOperator = candidate;
        operatorIndex = index;
        break;
      }
    }
    if (comparisonOperator != null) {
      var field = rule.substring(0, operatorIndex).trim();
      if (field.startsWith('doc.')) field = field.substring(4);
      var expected = rule.substring(operatorIndex + comparisonOperator.length).trim();
      if (expected.length >= 2 &&
          ((expected.startsWith("'") && expected.endsWith("'")) ||
           (expected.startsWith('"') && expected.endsWith('"')))) {
        expected = expected.substring(1, expected.length - 1);
      }
      final equal = _values[field]?.toString() == expected;
      return comparisonOperator.startsWith('!') ? !equal : equal;
    }
    var negate = false;
    if (rule.startsWith('!')) {
      negate = true;
      rule = rule.substring(1).trim();
    }
    if (rule.startsWith('doc.')) rule = rule.substring(4);
    if (rule.contains(' ')) return true;
    final value = _values[rule];
    final truthy = value != null && value != false && value != 0 &&
        value.toString().isNotEmpty && value.toString() != '0';
    return negate ? !truthy : truthy;
  }

  bool _isFilterVisible(Map<String, dynamic> filter) {
    if (filter['hidden'] == 1 || filter['hidden'] == true) return false;
    if (filter['fieldtype']?.toString() == 'Break') return false;
    final fieldname = _fieldname(filter);
    if (widget.reportName == 'Accounts Receivable' &&
        fieldname == 'customer_group' && _values['party_type']?.toString() != 'Customer') {
      return false;
    }
    if (widget.reportName == 'Sales Analytics' &&
        fieldname == 'entity' && _values['tree_type']?.toString() == 'Order Type') {
      return false;
    }
    return _evaluateFilterDependency(filter['depends_on']?.toString());
  }

  bool _isFilterRequired(Map<String, dynamic> filter) {
    final rule = filter['mandatory_depends_on']?.toString() ?? '';
    return filter['reqd'] == 1 || filter['reqd'] == true ||
        (rule.trim().isNotEmpty && _evaluateFilterDependency(rule));
  }

  bool _isFilterReadOnly(Map<String, dynamic> filter) {
    final rule = filter['read_only_depends_on']?.toString() ?? '';
    return filter['read_only'] == 1 || filter['read_only'] == true ||
        (rule.trim().isNotEmpty && _evaluateFilterDependency(rule));
  }

  List<String> _options(Map<String, dynamic> filter) {
    final raw = filter['options'];
    if (raw is List) {
      return raw.map((value) {
        if (value is Map) return (value['value'] ?? value['label'] ?? '').toString();
        return value.toString();
      }).where((value) => value.isNotEmpty).toList();
    }
    if (raw is String && raw.contains('\n')) {
      return raw.split('\n').map((value) => value.trim()).where((value) => value.isNotEmpty).toList();
    }
    return const [];
  }

  String _optionLabel(Map<String, dynamic> filter, String option) {
    final raw = filter['options'];
    if (raw is List) {
      for (final entry in raw.whereType<Map>()) {
        if ((entry['value'] ?? entry['label'])?.toString() == option) {
          return (entry['label'] ?? entry['value'] ?? option).toString();
        }
      }
    }
    return option;
  }

  String _fieldname(Map<String, dynamic> filter) =>
      filter['fieldname']?.toString() ?? '';

  String _label(Map<String, dynamic> filter) {
    var source = filter['label']?.toString() ?? _fieldname(filter);
    if (_fieldname(filter) == 'entity' && _values['tree_type']?.toString().isNotEmpty == true) {
      source = _values['tree_type'].toString();
    }
    const translations = <String, String>{
      'Company': 'الشركة',
      'From Date': 'من تاريخ',
      'To Date': 'إلى تاريخ',
      'Report Date': 'تاريخ التقرير',
      'Posting Date': 'تاريخ الترحيل',
      'Customer': 'العميل',
      'Supplier': 'المورد',
      'Customer Group': 'مجموعة العملاء',
      'Supplier Group': 'مجموعة الموردين',
      'Item': 'الصنف',
      'Items': 'الأصناف',
      'Item Group': 'مجموعة الأصناف',
      'Warehouse': 'المستودع',
      'Warehouses': 'المستودعات',
      'Warehouse Type': 'نوع المستودع',
      'Brand': 'العلامة التجارية',
      'Brands': 'العلامات التجارية',
      'Cost Center': 'مركز التكلفة',
      'Project': 'المشروع',
      'Territory': 'المنطقة',
      'Sales Person': 'مندوب المبيعات',
      'Sales Partner': 'شريك المبيعات',
      'Mode of Payment': 'طريقة الدفع',
      'Owner': 'المستخدم',
      'Account': 'الحساب',
      'Accounts': 'الحسابات',
      'Party Type': 'نوع الطرف',
      'Party': 'الطرف',
      'Finance Book': 'دفتر الحسابات المالية',
      'Ageing Based On': 'أساس احتساب الأعمار',
      'Age as on': 'العمر حتى تاريخ',
      'Ageing Range': 'نطاق الأعمار',
      'Valuation Field Type': 'نوع حقل التقييم',
      'Include UOM': 'تضمين وحدة القياس',
      'Show Alternate UOM Balance': 'إظهار رصيد وحدة القياس البديلة',
      'Show Variant Attributes': 'إظهار خصائص المتغيرات',
      'Show Stock Ageing Data': 'إظهار بيانات أعمار المخزون',
      'Include Zero Stock Items': 'تضمين الأصناف ذات الرصيد الصفري',
      'Show Dimension Wise Stock': 'عرض المخزون حسب الأبعاد',
      'Ignore Closing Balance': 'تجاهل الرصيد الختامي',
      'Categorize by': 'تصنيف حسب',
      'Tree Type': 'نوع الشجرة',
      'Period': 'الفترة',
      'Based On': 'بناءً على',
      'Group By': 'تجميع حسب',
      'Fiscal Year': 'السنة المالية',
      'Entity': 'العنصر',
      'Value Or Qty': 'القيمة أو الكمية',
      'Document Type': 'نوع المستند',
      'Status': 'الحالة',
      'Group by Sales Order': 'تجميع حسب أمر البيع',
      'Group by Item': 'تجميع حسب الصنف',
      'Show Ledger View': 'عرض دفتر الأستاذ',
    };
    return translations[source] ?? source;
  }

  String get _displayReportTitle {
    const titles = <String, String>{
      'Sales Register': 'سجل المبيعات',
      'Sales Analytics': 'تحليل المبيعات',
      'Sales Order Analysis': 'تحليل أوامر البيع',
      'Sales Order Trends': 'اتجاهات أوامر البيع',
      'Sales Invoice Trends': 'اتجاهات فواتير المبيعات',
      'Item-wise Sales Register': 'سجل المبيعات حسب الصنف',
      'Purchase Register': 'سجل المشتريات',
      'Purchase Analytics': 'تحليل المشتريات',
      'Purchase Order Analysis': 'تحليل أوامر الشراء',
      'Purchase Order Trends': 'اتجاهات أوامر الشراء',
      'Purchase Invoice Trends': 'اتجاهات فواتير المشتريات',
      'Procurement Tracker': 'متابعة التوريد',
      'Stock Balance': 'رصيد المخزون',
      'Stock Ledger': 'دفتر حركة المخزون',
      'Stock Analytics': 'تحليل المخزون',
      'Stock Ageing': 'أعمار المخزون',
      'Warehouse Wise Stock Balance': 'أرصدة المخزون حسب المستودع',
      'Item Shortage Report': 'تقرير نقص الأصناف',
      'Accounts Receivable': 'الذمم المدينة',
      'Accounts Payable': 'الذمم الدائنة',
      'General Ledger': 'دفتر الأستاذ العام',
      'Trial Balance': 'ميزان المراجعة',
      'Gross Profit': 'إجمالي الربح',
      'Profitability Analysis': 'تحليل الربحية',
    };
    return titles[widget.reportName] ?? widget.reportName;
  }

  String _dateText(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate(String fieldname, {bool dateTime = false}) async {
    final current = DateTime.tryParse(_controllers[fieldname]?.text ?? '') ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200),
    );
    if (date == null || !mounted) return;
    var value = _dateText(date);
    if (dateTime) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(current),
      );
      if (time == null || !mounted) return;
      value += ' ${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}:00';
    }
    _controllers[fieldname]?.text = value;
    _setFilterValue(fieldname, value);
  }

  List<List<dynamic>> _reportLinkFilters(String target) {
    final filters = <List<dynamic>>[];
    final company = _values['company']?.toString().trim() ?? '';
    if (company.isNotEmpty && const {'Warehouse', 'Cost Center', 'Account', 'Project'}.contains(target)) {
      filters.add(['company', '=', company]);
    }
    if (target == 'Warehouse') {
      final warehouseType = _values['warehouse_type']?.toString().trim() ?? '';
      if (warehouseType.isNotEmpty) filters.add(['warehouse_type', '=', warehouseType]);
    }
    if (target == 'Item' && widget.reportName == 'Stock Balance') {
      filters.add(['is_stock_item', '=', 1]);
      final itemGroup = _values['item_group']?.toString().trim() ?? '';
      if (itemGroup.isNotEmpty) filters.add(['item_group', '=', itemGroup]);
    }
    return filters;
  }

  Future<String?> _pickLinkValue(String target) async {
    if (target.trim().isEmpty) return null;
    final query = TextEditingController();
    List<Map<String, dynamic>> rows = [];
    List<String> displayFields = const [];
    bool loading = false;
    bool dialogOpen = true;
    String? error;
    Future<void> search(StateSetter refresh) async {
      refresh(() { loading = true; error = null; });
      try {
        final meta = await widget.api.fetchDocTypeMeta(target);
        final fields = (meta['fields'] as List? ?? const [])
            .whereType<Map<String, dynamic>>();
        displayFields = fields.where((field) =>
          field['fieldname'] is String &&
          (field['in_list_view'] == 1 || field['reqd'] == 1))
          .map((field) => field['fieldname'].toString())
          .where((field) => field != 'name').take(4).toList();
        rows = await widget.api.fetchDocTypeRows(
          doctype: target,
          fields: displayFields,
          search: query.text.trim(),
          searchFields: displayFields,
          filters: _reportLinkFilters(target),
        );
      } catch (exception) {
        error = exception.toString().replaceFirst('Exception: ', '');
      }
      if (dialogOpen && mounted) refresh(() => loading = false);
    }

    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text('اختيار سجل من $target'),
          content: SizedBox(
            width: 520,
            height: 420,
            child: Column(
              children: [
                TextField(
                  controller: query,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => search(refresh),
                  decoration: InputDecoration(
                    labelText: 'ابحث في $target',
                    suffixIcon: IconButton(
                      onPressed: loading ? null : () => search(refresh),
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
                if (loading) const LinearProgressIndicator(),
                if (error != null) Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(error!),
                ),
                Expanded(
                  child: ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, index) {
                      final row = rows[index];
                      final name = row['name']?.toString() ?? '';
                      final subtitle = displayFields
                          .where((field) => row[field] != null)
                          .map((field) => row[field].toString())
                          .join(' • ');
                      return ListTile(
                        title: Text(name),
                        subtitle: subtitle.isEmpty ? null : Text(subtitle),
                        onTap: name.isEmpty ? null : () {
                          dialogOpen = false;
                          Navigator.pop(dialogContext, name);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                dialogOpen = false;
                Navigator.pop(dialogContext);
              },
              child: const Text('إغلاق'),
            ),
          ],
        ),
      ),
    );
    dialogOpen = false;
    query.dispose();
    return selected;
  }


  Future<List<String>?> _pickLinkValues(
    String target, {
    List<String> selectedValues = const [],
  }) async {
    if (target.trim().isEmpty) return null;
    final query = TextEditingController();
    var selected = <String>{...selectedValues};
    var rows = <Map<String, dynamic>>[];
    var displayFields = <String>[];
    var loading = false;
    var dialogOpen = true;
    var initialSearchStarted = false;
    String? error;

    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, refresh) {
          Future<void> search() async {
            refresh(() { loading = true; error = null; });
            try {
              final meta = await widget.api.fetchDocTypeMeta(target);
              final fields = (meta['fields'] as List? ?? const []).whereType<Map>();
              displayFields = fields.where((field) =>
                field['fieldname'] is String &&
                (field['in_list_view'] == 1 || field['reqd'] == 1))
                .map((field) => field['fieldname'].toString())
                .where((field) => field != 'name').take(4).toList();
              rows = await widget.api.fetchDocTypeRows(
                doctype: target,
                fields: displayFields,
                search: query.text.trim(),
                searchFields: displayFields,
                filters: _reportLinkFilters(target),
              );
            } catch (exception) {
              error = exception.toString().replaceFirst('Exception: ', '');
            }
            if (dialogOpen && mounted) refresh(() => loading = false);
          }

          if (!initialSearchStarted) {
            initialSearchStarted = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (dialogOpen && mounted) search();
            });
          }
          return AlertDialog(
            title: Text('اختيار من $target'),
            content: SizedBox(
              width: 520,
              height: 440,
              child: Column(
                children: [
                  TextField(
                    controller: query,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => search(),
                    decoration: InputDecoration(
                      labelText: 'ابحث في $target',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(
                        onPressed: loading ? null : search,
                        icon: const Icon(Icons.search),
                      ),
                    ),
                  ),
                  if (loading) const LinearProgressIndicator(),
                  if (error != null) Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text('المحدد: ' + selected.length.toString()),
                  ),
                  Expanded(
                    child: rows.isEmpty && !loading
                      ? const Center(child: Text('لا توجد سجلات مطابقة.'))
                      : ListView.builder(
                          itemCount: rows.length,
                          itemBuilder: (_, index) {
                            final row = rows[index];
                            final name = row['name']?.toString() ?? '';
                            if (name.isEmpty) return const SizedBox.shrink();
                            final subtitle = displayFields
                              .where((field) => row[field] != null)
                              .map((field) => row[field].toString()).join(' • ');
                            return CheckboxListTile(
                              value: selected.contains(name),
                              title: Text(name),
                              subtitle: subtitle.isEmpty ? null : Text(subtitle),
                              onChanged: (checked) => refresh(() {
                                if (checked == true) { selected.add(name); }
                                else { selected.remove(name); }
                              }),
                            );
                          },
                        ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () { dialogOpen = false; Navigator.pop(dialogContext); },
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () {
                  dialogOpen = false;
                  Navigator.pop(dialogContext, selected.toList()..sort());
                },
                child: const Text('اعتماد الاختيار'),
              ),
            ],
          );
        },
      ),
    );
    dialogOpen = false;
    query.dispose();
    return result;
  }


  void _setFilterValue(String fieldname, dynamic value) {
    setState(() {
      _values[fieldname] = value;
      if (fieldname == 'tree_type' &&
          const {'Sales Analytics', 'Purchase Analytics'}.contains(widget.reportName)) {
        _values['entity'] = <String>[];
      }
      if (widget.reportName == 'Sales Order Analysis' &&
          const {'from_date', 'to_date'}.contains(fieldname)) {
        _values['sales_order'] = <String>[];
      }
      if (fieldname == 'group_by_so' && value == true) {
        _values['group_by_item'] = false;
      }
      if (fieldname == 'group_by_item' && value == true) {
        _values['group_by_so'] = false;
      }
      if (widget.reportName == 'Stock Ledger' && fieldname == 'batch_no') {
        _values['segregate_serial_batch_bundle'] =
            value != null && value.toString().trim().isNotEmpty;
      }
      if (widget.reportName == 'General Ledger' && fieldname == 'voucher_no' &&
          value != null && value.toString().trim().isNotEmpty) {
        _values['categorize_by'] = 'Categorize by Voucher (Consolidated)';
      }
      if (fieldname == 'party_type' &&
          const {'General Ledger', 'Accounts Receivable'}.contains(widget.reportName)) {
        _values['party'] = <String>[];
        if (widget.reportName == 'General Ledger') {
          _values['party_name'] = '';
          _values['tax_id'] = '';
          _controllers['party_name']?.clear();
          _controllers['tax_id']?.clear();
        }
      }
    });
  }

  Widget _buildFilter(Map<String, dynamic> filter) {
    final fieldname = _fieldname(filter);
    if (fieldname.isEmpty) return const SizedBox.shrink();
    final label = _label(filter);
    final type = filter['fieldtype']?.toString() ?? 'Data';
    final requiredField = _isFilterRequired(filter);
    final readOnlyNow = _isFilterReadOnly(filter);

    if (type == 'Check') {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: _values[fieldname] == true,
        onChanged: readOnlyNow ? null : (value) => _setFilterValue(fieldname, value ?? false),
      );
    }

    if (type == 'MultiSelectList') {
      final staticOptions = _options(filter);
      final selected = (_values[fieldname] as List? ?? const [])
          .map((value) => value.toString()).toSet();
      if (staticOptions.isNotEmpty) {
        return InputDecorator(
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final option in staticOptions)
                FilterChip(
                  label: Text(_optionLabel(filter, option)),
                  selected: selected.contains(option),
                  onSelected: readOnlyNow ? null : (checked) {
                    final next = Set<String>.from(selected);
                    if (checked) { next.add(option); } else { next.remove(option); }
                    _setFilterValue(fieldname, next.toList());
                  },
                ),
            ],
          ),
        );
      }
      final rawTarget = filter['options']?.toString() ?? '';
      var linkTarget = _values.containsKey(rawTarget)
          ? _values[rawTarget]?.toString() ?? ''
          : rawTarget;
      // Sales and Purchase Analytics use the selected tree_type as the
      // dynamic entity DocType while their get_data callback remains server JS.
      if (linkTarget.isEmpty && fieldname == 'entity') {
        final treeType = _values['tree_type']?.toString() ?? '';
        if (const {
          'Customer Group', 'Customer', 'Item Group', 'Item', 'Territory',
          'Supplier Group', 'Supplier',
        }.contains(treeType)) {
          linkTarget = treeType;
        }
      }
      return InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          helperText: linkTarget.isEmpty ? 'حدد نوع السجل أولاً' : null,
        ),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final value in selected)
              InputChip(
                label: Text(value),
                onDeleted: readOnlyNow ? null : () {
                  final next = Set<String>.from(selected)..remove(value);
                  _setFilterValue(fieldname, next.toList());
                },
              ),
            OutlinedButton.icon(
              onPressed: readOnlyNow || linkTarget.isEmpty ? null : () async {
                final values = await _pickLinkValues(linkTarget, selectedValues: selected.toList());
                if (values != null && mounted) _setFilterValue(fieldname, values);
              },
              icon: const Icon(Icons.search),
              label: Text(selected.isEmpty ? 'اختيار سجلات' : 'تعديل الاختيار'),
            ),
          ],
        ),
      );
    }

    if ((type == 'Select' || type == 'Autocomplete') && _options(filter).isNotEmpty) {
      final options = _options(filter);
      final current = _values[fieldname]?.toString();
      return DropdownButtonFormField<String>(
        value: options.contains(current) ? current : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: options.map((option) => DropdownMenuItem(
          value: option,
          child: Text(_optionLabel(filter, option)),
        )).toList(),
        validator: requiredField
            ? (value) => value == null || value.isEmpty ? 'هذا الحقل مطلوب' : null
            : null,
        onChanged: readOnlyNow ? null : (value) => _setFilterValue(fieldname, value ?? ''),
      );
    }

    if (type == 'Date' || type == 'Datetime') {
      return TextFormField(
        controller: _controllers[fieldname],
        readOnly: true,
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(Icons.calendar_today_outlined),
        ),
        validator: requiredField
            ? (value) => value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null
            : null,
        onTap: readOnlyNow ? null : () => _pickDate(fieldname, dateTime: type == 'Datetime'),
      );
    }

    final isLink = type == 'Link' || type == 'Dynamic Link';
    final linkTarget = type == 'Dynamic Link'
        ? (_values[filter['options']?.toString()]?.toString() ?? '')
        : (filter['options']?.toString() ?? '');
    return TextFormField(
      controller: _controllers[fieldname],
      readOnly: readOnlyNow,
      keyboardType: const {
        'Int', 'Float', 'Currency', 'Percent', 'Rating'
      }.contains(type) ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        helperText: isLink && linkTarget.isEmpty
            ? 'حدد نوع المرجع أولاً'
            : isLink ? linkTarget : null,
        suffixIcon: isLink ? IconButton(
          tooltip: 'اختيار سجل',
          onPressed: readOnlyNow || _linkSearchLoading || linkTarget.isEmpty ? null : () async {
            setState(() => _linkSearchLoading = true);
            try {
              final selected = await _pickLinkValue(linkTarget);
              if (selected != null && mounted) {
                _controllers[fieldname]?.text = selected;
                _setFilterValue(fieldname, selected);
              }
            } finally {
              if (mounted) setState(() => _linkSearchLoading = false);
            }
          },
          icon: _linkSearchLoading
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.search),
        ) : null,
      ),
      validator: requiredField
          ? (value) => value == null || value.trim().isEmpty ? 'هذا الحقل مطلوب' : null
          : null,
      onChanged: (value) => _setFilterValue(fieldname, value),
    );
  }

  dynamic _normalizedFilterValue(Map<String, dynamic> filter) {
    final fieldname = _fieldname(filter);
    final type = filter['fieldtype']?.toString() ?? '';
    final value = _values[fieldname];
    if (type == 'Check') return value == true ? 1 : 0;
    if (type == 'MultiSelectList') {
      final selected = (value as List? ?? const []).where((item) => item.toString().isNotEmpty).toList();
      return selected.isEmpty ? null : selected;
    }
    if (value == null || value.toString().trim().isEmpty) return null;
    if (type == 'Int') return int.tryParse(value.toString());
    if (const {'Float', 'Currency', 'Percent', 'Rating'}.contains(type)) {
      return num.tryParse(value.toString());
    }
    return value.toString().trim();
  }

  Future<void> _runReport() async {
    if (_filters.isNotEmpty && !(_formKey.currentState?.validate() ?? false)) return;
    for (final filter in _filters.where(_isFilterVisible)) {
      final fieldname = _fieldname(filter);
      final requiredField = _isFilterRequired(filter);
      final type = filter['fieldtype']?.toString() ?? '';
      if (requiredField && type == 'Check' && _values[fieldname] != true) {
        setState(() => _error = 'الحقل ${_label(filter)} مطلوب.');
        return;
      }
      if (requiredField && type == 'MultiSelectList' &&
          (_values[fieldname] as List? ?? const []).isEmpty) {
        setState(() => _error = 'اختر قيمة واحدة على الأقل في ${_label(filter)}.');
        return;
      }
    }
    final generation = ++_generation;
    final filters = <String, dynamic>{};
    for (final filter in _filters) {
      final fieldname = _fieldname(filter);
      if (fieldname.isEmpty || filter['fieldtype']?.toString() == 'Break') continue;
      final explicitlyHidden = filter['hidden'] == 1 || filter['hidden'] == true;
      if (!_isFilterVisible(filter) && !explicitlyHidden) continue;
      final value = _normalizedFilterValue(filter);
      if (value != null) filters[fieldname] = value;
    }
    setState(() {
      _running = true;
      _error = null;
      _rows = const [];
      _columns = const [];
      _summary = const [];
      _chart = null;
    });
    try {
      final result = await widget.api.runStandardReport(
        reportName: widget.reportName,
        filters: filters,
      );
      if (!mounted || generation != _generation) return;
      final columns = result['columns'] as List? ?? const [];
      final rawRows = result['result'] as List? ?? const [];
      final rows = <Map<String, dynamic>>[];
      for (final raw in rawRows) {
        if (raw is Map) {
          rows.add(Map<String, dynamic>.from(raw));
        } else if (raw is List) {
          final row = <String, dynamic>{};
          for (var index = 0; index < columns.length && index < raw.length; index++) {
            final column = columns[index];
            final key = column is Map
                ? (column['fieldname'] ?? column['label'] ?? 'column_$index').toString()
                : column.toString();
            row[key] = raw[index];
          }
          rows.add(row);
        }
      }
      setState(() {
        _columns = columns;
        _rows = rows;
        _summary = result['report_summary'] is List ? result['report_summary'] as List : const [];
        _chart = result['chart'] is Map
            ? Map<String, dynamic>.from(result['chart'] as Map)
            : null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted && generation == _generation) setState(() => _running = false);
    }
  }

  Future<void> _copyReportCsv() async {
    if (_columns.isEmpty || _rows.isEmpty) return;
    String cell(dynamic value) => '"' + (value?.toString() ?? '').replaceAll('"', '""') + '"';
    final headers = List.generate(_columns.length, (index) =>
      cell(_columnLabel(_columns[index], index))).join(',');
    final lines = <String>[headers];
    for (final row in _rows) {
      lines.add(List.generate(_columns.length, (index) =>
        cell(row[_columnKey(_columns[index], index)])).join(','));
    }
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم نسخ التقرير كاملاً: ${_rows.length} صف.')),
    );
  }

  Future<void> _shareReportXlsx() async {
    if (_columns.isEmpty || _rows.isEmpty) return;
    try {
      final workbook = Excel.createExcel();
      final sheet = workbook['Report'];
      sheet.appendRow(List.generate(_columns.length, (index) =>
        TextCellValue(_columnLabel(_columns[index], index))));
      for (final row in _rows) {
        sheet.appendRow(List.generate(_columns.length, (index) =>
          TextCellValue(row[_columnKey(_columns[index], index)]?.toString() ?? '')));
      }
      for (var index = 0; index < _columns.length; index++) {
        sheet.setColumnAutoFit(index);
      }
      final bytes = workbook.encode();
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('تعذر إنشاء ملف Excel من بيانات التقرير.');
      }
      final safeName = widget.reportName.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
      await Share.shareXFiles(
        [XFile.fromData(Uint8List.fromList(bytes),
          mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          name: '$safeName.xlsx')],
        fileNameOverrides: ['$safeName.xlsx'],
        subject: 'ERPNext • ${widget.reportName}',
        text: 'تقرير ${widget.reportName} • ${_rows.length} صف',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصدير Excel: ${error.toString().replaceFirst('Exception: ', '')}')),
      );
    }
  }

  Future<void> _shareReportPdf() async {
    if (_columns.isEmpty || _rows.isEmpty) return;
    if (_rows.length > 3000) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('التقرير كبير لملف PDF؛ استخدم تصدير Excel لجميع الصفوف.')),
      );
      return;
    }
    try {
      final arabicFont = await PdfGoogleFonts.notoNaskhArabicRegular();
      final arabicBold = await PdfGoogleFonts.notoNaskhArabicBold();
      final document = pw.Document();
      document.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicBold),
        build: (_) => [
          pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                pw.Text(_displayReportTitle, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 10),
                ..._rows.asMap().entries.map((entry) {
                  final values = <String>[];
                  for (var index = 0; index < _columns.length; index++) {
                    final value = entry.value[_columnKey(_columns[index], index)];
                    if (value != null && value.toString().trim().isNotEmpty) {
                      values.add('${_columnLabel(_columns[index], index)}: ${value.toString()}');
                    }
                  }
                  return pw.Container(
                    width: double.infinity,
                    padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 3),
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.4)),
                    ),
                    child: pw.Text('${entry.key + 1}. ${values.join('   •   ')}',
                      style: const pw.TextStyle(fontSize: 9)),
                  );
                }),
              ],
            ),
          ),
        ],
      ));
      final bytes = await document.save();
      final safeName = widget.reportName.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_');
      await Share.shareXFiles(
        [XFile.fromData(Uint8List.fromList(bytes), mimeType: 'application/pdf', name: '$safeName.pdf')],
        fileNameOverrides: ['$safeName.pdf'],
        subject: 'ERPNext • ${widget.reportName}',
        text: 'تقرير ${widget.reportName} • ${_rows.length} صف',
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصدير PDF: ${error.toString().replaceFirst('Exception: ', '')}')),
      );
    }
  }

  List<Map<String, dynamic>> _visibleRows() {
    final query = _resultSearch.trim().toLowerCase();
    final rows = _rows.where((row) {
      if (query.isEmpty) return true;
      return _columns.asMap().entries.any((entry) {
        final value = row[_columnKey(entry.value, entry.key)];
        return value != null && value.toString().toLowerCase().contains(query);
      });
    }).toList(growable: false);
    final sortIndex = _sortColumnIndex;
    if (sortIndex == null || sortIndex < 0 || sortIndex >= _columns.length) return rows;
    final key = _columnKey(_columns[sortIndex], sortIndex);
    return rows.toList()..sort((left, right) {
      final a = left[key];
      final b = right[key];
      final aNumber = num.tryParse(a?.toString() ?? '');
      final bNumber = num.tryParse(b?.toString() ?? '');
      final comparison = aNumber != null && bNumber != null
          ? aNumber.compareTo(bNumber)
          : (a?.toString() ?? '').toLowerCase().compareTo(
              (b?.toString() ?? '').toLowerCase());
      return _sortAscending ? comparison : -comparison;
    });
  }

  String _columnKey(dynamic column, int index) {
    if (column is Map) {
      return (column['fieldname'] ?? column['label'] ?? 'column_$index').toString();
    }
    return column.toString();
  }

  String _columnLabel(dynamic column, int index) {
    if (column is Map) {
      return (column['label'] ?? column['fieldname'] ?? 'عمود ${index + 1}').toString();
    }
    return column.toString();
  }

  @override
  Widget build(BuildContext context) {
    final visibleRows = _visibleRows();
    return Scaffold(
      appBar: AppBar(
        title: Text(_displayReportTitle),
        actions: [
          IconButton(
            tooltip: 'تحديث تعريف التقرير',
            onPressed: _loadingDefinition || _running ? null : _loadDefinition,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loadingDefinition
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  elevation: 0,
                  color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: .42),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: Theme.of(context).colorScheme.primary,
                          foregroundColor: Theme.of(context).colorScheme.onPrimary,
                          child: const Icon(Icons.assessment_outlined),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_displayReportTitle,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                              const SizedBox(height: 3),
                              Text('تقرير ERPNext الأصلي • تُنفذ الفلاتر والصلاحيات على الخادم',
                                style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_error != null)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.error_outline),
                      title: const Text('تعذر تحميل التقرير'),
                      subtitle: Text(_error!),
                    ),
                  ),
                if (_filters.isNotEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.tune),
                                const SizedBox(width: 8),
                                Expanded(child: Text('معايير التقرير',
                                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
                                Text(_filters.where(_isFilterVisible).length.toString() + ' فلتر',
                                  style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                            const SizedBox(height: 12),
                            for (final filter in _filters.where(_isFilterVisible))
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _buildFilter(filter),
                              ),
                            const SizedBox(height: 4),
                            FilledButton.icon(
                          onPressed: _running ? null : _runReport,
                          icon: _running
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.play_arrow),
                          label: const Text('تشغيل التقرير'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else ...[
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text('لا توجد فلاتر معرفة لهذا التقرير'),
                      subtitle: Text('يمكن تشغيل التقرير مباشرة وفق إعدادات ERPNext وصلاحيات المستخدم.'),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _running ? null : _runReport,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('تشغيل التقرير'),
                  ),
                ],
                if (_running) const LinearProgressIndicator(),
                if (_summary.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in _summary.whereType<Map>())
                        SizedBox(
                          width: 160,
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item['label']?.toString() ?? ''),
                                  const SizedBox(height: 6),
                                  Text(
                                    item['value']?.toString() ?? '',
                                    style: Theme.of(context).textTheme.titleMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (_chart != null) ...[
                  const SizedBox(height: 16),
                  _ReportChartPanel(chart: _chart!),
                ],
                if (_rows.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const Icon(Icons.table_chart_outlined),
                          const SizedBox(width: 8),
                          Expanded(child: Text('نتائج التقرير',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))),
                          Text(visibleRows.length.toString() + ' / ' + _rows.length.toString(),
                            style: Theme.of(context).textTheme.labelLarge),
                        ],
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const Spacer(),
                      IconButton(tooltip: 'نسخ CSV', onPressed: _copyReportCsv, icon: const Icon(Icons.copy_all)),
                      IconButton(tooltip: 'Excel', onPressed: _shareReportXlsx, icon: const Icon(Icons.table_view_outlined)),
                      IconButton(tooltip: 'PDF', onPressed: _shareReportPdf, icon: const Icon(Icons.picture_as_pdf_outlined)),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextField(
                      controller: _resultSearchController,
                      onChanged: (value) => setState(() => _resultSearch = value),
                      decoration: InputDecoration(
                        labelText: 'بحث داخل نتائج التقرير',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _resultSearch.isEmpty ? null : IconButton(
                          tooltip: 'مسح البحث',
                          onPressed: () {
                            _resultSearchController.clear();
                            setState(() => _resultSearch = '');
                          },
                          icon: const Icon(Icons.clear),
                        ),
                      ),
                    ),
                  ),
                  if (visibleRows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('لا توجد صفوف تطابق البحث الحالي. التصدير يحتفظ بكامل نتائج الخادم.'),
                    ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      sortColumnIndex: _sortColumnIndex,
                      sortAscending: _sortAscending,
                      columns: [
                        for (var index = 0; index < _columns.length; index++)
                          DataColumn(
                            label: Text(_columnLabel(_columns[index], index)),
                            onSort: (columnIndex, ascending) => setState(() {
                              _sortColumnIndex = columnIndex;
                              _sortAscending = ascending;
                            }),
                          ),
                      ],
                      rows: [
                        for (final row in visibleRows)
                          DataRow(cells: [
                            for (var index = 0; index < _columns.length; index++)
                              DataCell(ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 220),
                                child: Text(
                                  row[_columnKey(_columns[index], index)]?.toString() ?? '',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )),
                          ]),
                      ],
                    ),
                  ),
                ] else if (!_running && _columns.isNotEmpty)
                  const Card(child: ListTile(title: Text('لا توجد نتائج مطابقة للفلاتر.'))),
              ],
            ),
    );
  }
}


class _ReportChartPanel extends StatelessWidget {
  const _ReportChartPanel({required this.chart});
  final Map<String, dynamic> chart;

  @override
  Widget build(BuildContext context) {
    final data = chart['data'] is Map ? Map<String, dynamic>.from(chart['data'] as Map) : <String, dynamic>{};
    final labels = (data['labels'] as List? ?? const []).map((value) => value.toString()).toList();
    final datasets = (data['datasets'] as List? ?? const []).whereType<Map>().map((raw) {
      final row = Map<String, dynamic>.from(raw);
      final values = (row['values'] as List? ?? const []).map((value) {
        final number = value is num ? value.toDouble() : double.tryParse(value?.toString() ?? '');
        return number != null && number.isFinite ? number : 0.0;
      }).toList();
      return _ReportChartSeries(row['name']?.toString() ?? '', values);
    }).where((series) => series.values.isNotEmpty).toList();
    final type = (chart['type'] ?? chart['chart_type'] ?? '').toString().toLowerCase();
    final supported = const {'bar', 'line', 'pie', 'donut', 'percentage'}.contains(type);
    if (!supported || labels.isEmpty || datasets.isEmpty) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.insert_chart_outlined),
          title: Text(chart['title']?.toString() ?? 'مخطط التقرير'),
          subtitle: const Text('نوع المخطط أو بياناته لا يدعمان العرض الأصلي حالياً.'),
        ),
      );
    }
    if (type == 'percentage' && labels.isNotEmpty && datasets.isNotEmpty) {
      final sections = <Widget>[];
      for (final series in datasets) {
        final values = List<double>.generate(
          labels.length,
          (index) => index < series.values.length ? series.values[index] : 0,
        );
        final total = values.fold<double>(0, (sum, value) => sum + value.abs());
        sections.add(Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(series.name.isEmpty ? 'النسب' : series.name,
              style: Theme.of(context).textTheme.titleSmall),
        ));
        for (var index = 0; index < labels.length; index++) {
          final value = values[index];
          final share = total == 0 ? 0.0 : value.abs() / total;
          sections.add(Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: Text(labels[index])),
                  Text('${(share * 100).toStringAsFixed(1)}% • ${value.toStringAsFixed(2)}'),
                ]),
                const SizedBox(height: 4),
                LinearProgressIndicator(value: share),
              ],
            ),
          ));
        }
      }
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(chart['title']?.toString() ?? 'مخطط النسب',
                  style: Theme.of(context).textTheme.titleMedium),
              ...sections,
            ],
          ),
        ),
      );
    }
    final colors = <Color>[
      Theme.of(context).colorScheme.primary,
      Theme.of(context).colorScheme.secondary,
      Theme.of(context).colorScheme.tertiary,
      Theme.of(context).colorScheme.error,
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(chart['title']?.toString() ?? 'مخطط التقرير', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            width: double.infinity,
            child: CustomPaint(
              painter: _ReportChartPainter(type: type, labels: labels, series: datasets, colors: colors,
                surface: Theme.of(context).colorScheme.surface, outline: Theme.of(context).colorScheme.outlineVariant),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              for (var index = 0; index < datasets.length; index++)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: colors[index % colors.length], shape: BoxShape.circle)),
                  const SizedBox(width: 5),
                  Text(datasets[index].name.isEmpty ? 'السلسلة ${index + 1}' : datasets[index].name,
                    style: Theme.of(context).textTheme.bodySmall),
                ]),
            ],
          ),
        ]),
      ),
    );
  }
}

class _ReportChartSeries {
  const _ReportChartSeries(this.name, this.values);
  final String name;
  final List<double> values;
}

class _ReportChartPainter extends CustomPainter {
  const _ReportChartPainter({
    required this.type,
    required this.labels,
    required this.series,
    required this.colors,
    required this.surface,
    required this.outline,
  });
  final String type;
  final List<String> labels;
  final List<_ReportChartSeries> series;
  final List<Color> colors;
  final Color surface;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || series.isEmpty) return;
    if (type == 'pie' || type == 'donut') {
      final values = series.first.values.take(labels.length).map((value) => math.max(0.0, value).toDouble()).toList();
      final total = values.fold<double>(0, (sum, value) => sum + value);
      if (total <= 0) return;
      final diameter = math.min(size.width, size.height).toDouble() * .88;
      final rect = Rect.fromCenter(center: Offset(size.width / 2, size.height / 2),
        width: diameter, height: diameter);
      var start = -math.pi / 2;
      for (var index = 0; index < values.length; index++) {
        final sweep = values[index] / total * math.pi * 2;
        canvas.drawArc(rect, start, sweep, true, Paint()..color = colors[index % colors.length]);
        start += sweep;
      }
      if (type == 'donut') canvas.drawCircle(rect.center, diameter * .24, Paint()..color = surface);
      return;
    }
    final values = series.expand((row) => row.values.take(labels.length)).toList();
    if (values.isEmpty) return;
    final minimum = math.min(0.0, values.reduce((a, b) => a < b ? a : b)).toDouble();
    final maximum = math.max(0.0, values.reduce((a, b) => a > b ? a : b)).toDouble();
    final range = maximum - minimum;
    if (range <= 0) return;
    double yFor(double value) => size.height - ((value - minimum) / range) * (size.height - 8) - 4;
    final zeroY = yFor(0);
    canvas.drawLine(Offset(0, zeroY), Offset(size.width, zeroY), Paint()..color = outline..strokeWidth = 1);
    final count = labels.length;
    final slot = size.width / count;
    if (type == 'bar') {
      final groupWidth = slot * .78;
      final barWidth = groupWidth / series.length;
      for (var seriesIndex = 0; seriesIndex < series.length; seriesIndex++) {
        final row = series[seriesIndex];
        for (var index = 0; index < count && index < row.values.length; index++) {
          final valueY = yFor(row.values[index]);
          final left = index * slot + (slot - groupWidth) / 2 + seriesIndex * barWidth;
          final top = math.min(valueY, zeroY).toDouble();
          final height = (valueY - zeroY).abs();
          canvas.drawRRect(RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, barWidth * .88, height), const Radius.circular(3)),
            Paint()..color = colors[seriesIndex % colors.length]);
        }
      }
      return;
    }
    for (var seriesIndex = 0; seriesIndex < series.length; seriesIndex++) {
      final row = series[seriesIndex];
      if (row.values.isEmpty) continue;
      final path = Path();
      for (var index = 0; index < row.values.length && index < count; index++) {
        final point = Offset(count <= 1 ? size.width / 2 : index / (count - 1) * size.width, yFor(row.values[index]));
        if (index == 0) { path.moveTo(point.dx, point.dy); } else { path.lineTo(point.dx, point.dy); }
        canvas.drawCircle(point, 3, Paint()..color = colors[seriesIndex % colors.length]);
      }
      canvas.drawPath(path, Paint()..color = colors[seriesIndex % colors.length]
        ..strokeWidth = 2.5..style = PaintingStyle.stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _ReportChartPainter oldDelegate) =>
      oldDelegate.type != type || oldDelegate.labels != labels || oldDelegate.series != series ||
      oldDelegate.colors != colors || oldDelegate.surface != surface || oldDelegate.outline != outline;
}
