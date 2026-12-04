import 'dart:core';
import 'dart:core' as core;
import 'package:flutter/material.dart';
import 'api/frappe_api.dart';
import 'workspace_native_destination_page.dart';
import 'models/erp_models.dart';

class JournalEntriesPage extends StatefulWidget {
  const JournalEntriesPage({super.key, required this.api, required this.companies});
  final FrappeApi api;
  final List<ErpCompany> companies;
  @override
  State<JournalEntriesPage> createState() => _JournalEntriesPageState();
}

class _JournalEntriesPageState extends State<JournalEntriesPage> {
  String? _company;
  final _date = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
  final _remark = TextEditingController();
  final _search = TextEditingController();
  final _postingFrom = TextEditingController();
  final _postingTo = TextEditingController();
  final _accountSearch = TextEditingController();
  final _chequeNo = TextEditingController();
  final _chequeDate = TextEditingController();
  final _billNo = TextEditingController();
  final _billDate = TextEditingController();
  final _dueDate = TextEditingController();
  final _modeOfPayment = TextEditingController();
  final _payToReceivedFrom = TextEditingController();
  String _entryVoucherType = 'Journal Entry';
  String _isOpening = 'No';
  String? _voucherType;
  List<String> _voucherTypes = const [];
  List<String> _openingOptions = const [];
  List<String> _advanceOptions = const [];
  bool _voucherTypesLoading = false;
  List<core.Map<String, dynamic>> _accountOptions = [];
  List<String> _referenceTypes = const [];
  List<core.Map<String, dynamic>> _partyTypeRows = const [];
  bool _referenceTypesLoading = false;
  bool _accountsLoading = false;
  String? _accountError;
  int _accountRequestId = 0;
  final List<_JournalLine> _lines = [_JournalLine(), _JournalLine()];
  List<core.Map<String, dynamic>> _drafts = [];
  String? _editing;
  String? _error;
  int? _docStatus;
  bool _loading = false, _loadingMore = false, _hasMore = false;
  bool _saving = false, _submitting = false;
  int _offset = 0;

  @override
  void initState() {
    super.initState();
    _company = widget.companies.isEmpty ? null : widget.companies.first.name;
    _loadAccounts();
    _loadReferenceTypes();
    _loadPartyTypes();
    _loadVoucherTypes();
    _load();
  }

  @override
  void dispose() {
    _accountRequestId++;
    _date.dispose(); _remark.dispose(); _search.dispose();
    _postingFrom.dispose(); _postingTo.dispose(); _accountSearch.dispose();
    _chequeNo.dispose(); _chequeDate.dispose(); _billNo.dispose();
    _billDate.dispose(); _dueDate.dispose(); _modeOfPayment.dispose();
    _payToReceivedFrom.dispose();
    for (final line in _lines) { line.dispose(); }
    super.dispose();
  }

  String _postingDateString(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  Future<void> _pickParentDate(TextEditingController controller) async {
    final initial = DateTime.tryParse(controller.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => controller.text = _postingDateString(picked));
  }

  Future<void> _pickPostingDate() async {
    final initial = DateTime.tryParse(_date.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date.text = _postingDateString(picked);
      _error = null;
    });
  }


  Future<void> _loadVoucherTypes() async {
    setState(() => _voucherTypesLoading = true);
    try {
      final meta = await widget.api.fetchDocTypeMeta('Journal Entry');
      final fields = (meta['fields'] as List? ?? const []).whereType<core.Map>();
      String optionsFor(String fieldname) => fields
          .where((field) => field['fieldname'] == fieldname)
          .map((field) => field['options']?.toString() ?? '')
          .firstWhere((value) => value.isNotEmpty, orElse: () => '');
      List<String> parseOptions(String raw) => raw.split('\n')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList(growable: false);
      final options = parseOptions(optionsFor('voucher_type'));
      final openingOptions = parseOptions(optionsFor('is_opening'));
      if (mounted) setState(() {
        _voucherTypes = options;
        _openingOptions = openingOptions;
        if (!_voucherTypes.contains(_entryVoucherType)) {
          _entryVoucherType = _voucherTypes.contains('Journal Entry')
              ? 'Journal Entry'
              : (_voucherTypes.isEmpty ? 'Journal Entry' : _voucherTypes.first);
        }
        if (_voucherType != null && !_voucherTypes.contains(_voucherType)) {
          _voucherType = null;
        }
      });
    } catch (_) {
      if (mounted) setState(() {
        _voucherTypes = const [];
        _openingOptions = const [];
      });
    } finally {
      if (mounted) setState(() => _voucherTypesLoading = false);
    }
  }

  Future<void> _loadReferenceTypes() async {
    setState(() => _referenceTypesLoading = true);
    try {
      final meta = await widget.api.fetchDocTypeMeta('Journal Entry Account');
      final fields = (meta['fields'] as List? ?? const [])
          .whereType<core.Map>()
          .toList(growable: false);
      String optionsFor(String fieldname) => fields
          .where((field) => field['fieldname'] == fieldname)
          .map((field) => field['options']?.toString() ?? '')
          .firstWhere((value) => value.isNotEmpty, orElse: () => '');
      List<String> parseOptions(String raw) => raw.split('\n')
          .map((value) => value.trim())
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList(growable: false);
      final references = parseOptions(optionsFor('reference_type'));
      final advanceOptions = parseOptions(optionsFor('is_advance'));
      if (mounted) setState(() {
        _referenceTypes = references;
        _advanceOptions = advanceOptions;
      });
    } catch (_) {
      if (mounted) setState(() {
        _referenceTypes = const [];
        _advanceOptions = const [];
      });
    } finally {
      if (mounted) setState(() => _referenceTypesLoading = false);
    }
  }

  Future<void> _loadPartyTypes() async {
    try {
      final rows = await widget.api.fetchDocTypeRows(
        doctype: 'Party Type',
        fields: const ['name', 'account_type'],
        searchFields: const ['name'],
      );
      if (!mounted) return;
      setState(() => _partyTypeRows = rows);
    } catch (_) {
      if (mounted) setState(() => _partyTypeRows = const []);
    }
  }

  List<String> _partyTypesFor(_JournalLine line) {
    final account = _accountOptions.where(
      (row) => row['name']?.toString() == line.account.text.trim(),
    );
    if (account.isEmpty) return const [];
    final accountType = account.first['account_type']?.toString() ?? '';
    if (accountType.isEmpty) return const [];
    return _partyTypeRows.where((row) {
      final partyAccountType = row['account_type']?.toString() ?? '';
      return partyAccountType == accountType ||
          (row['name'] == 'Employee' &&
              const {'Receivable', 'Payable'}.contains(accountType));
    }).map((row) => row['name']?.toString() ?? '')
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
  }

  Future<void> _loadAccounts() async {
    final company = _company;
    final requestId = ++_accountRequestId;
    if (company == null || company.trim().isEmpty) {
      if (mounted) setState(() => _accountOptions = []);
      return;
    }
    setState(() {
      _accountsLoading = true;
      _accountError = null;
      _accountOptions = [];
    });
    try {
      final rows = await widget.api.fetchAccountingAccounts(
        company: company,
        search: _accountSearch.text.trim(),
      );
      if (!mounted || requestId != _accountRequestId || company != _company) return;
      setState(() {
        _accountOptions = rows.whereType<Map<String, dynamic>>().where((row) =>
          row['is_group'] != 1 && row['is_group'] != true &&
          row['disabled'] != 1 && row['disabled'] != true
        ).toList(growable: false);
      });
    } catch (error) {
      if (mounted && requestId == _accountRequestId) {
        setState(() => _accountError = error.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted && requestId == _accountRequestId) {
        setState(() => _accountsLoading = false);
      }
    }
  }

  double _amount(String value) => double.tryParse(value.trim()) ?? 0;
  double get _debit => _lines.fold(0, (v, e) => v + _amount(e.debit.text) * _amount(e.exchangeRate.text));
  double get _credit => _lines.fold(0, (v, e) => v + _amount(e.credit.text) * _amount(e.exchangeRate.text));

  Future<void> _pickFilterDate(TextEditingController controller) async {
    final initial = DateTime.tryParse(controller.text.trim()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => controller.text = _postingDateString(picked));
  }

  Future<void> _load({bool more = false}) async {
    final company = _company;
    if (company == null || _loading || _loadingMore || (more && !_hasMore)) return;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    try {
      final rows = await widget.api.fetchJournalEntryDrafts(
        company: company,
        search: _search.text,
        docStatus: _docStatus,
        fromDate: _postingFrom.text.trim(),
        toDate: _postingTo.text.trim(),
        voucherType: _voucherType,
        start: more ? _offset : 0,
      );
      if (!mounted || company != _company) return;
      setState(() {
        if (more) {
          final existing = _drafts.map((row) => row['name']?.toString()).toSet();
          _drafts.addAll(rows.where((row) => !existing.contains(row['name']?.toString())));
        } else {
          _drafts = rows;
        }
        _offset = _drafts.length;
        _hasMore = rows.length == 50;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() {
        _loading = false;
        _loadingMore = false;
      });
    }
  }

  void _resetForm() {
    for (final line in _lines) { line.dispose(); }
    _lines..clear()..addAll([_JournalLine(), _JournalLine()]);
    _editing = null; _remark.clear();
    _entryVoucherType = 'Journal Entry';
    _isOpening = 'No';
    _chequeNo.clear(); _chequeDate.clear(); _billNo.clear();
    _billDate.clear(); _dueDate.clear(); _modeOfPayment.clear();
    _payToReceivedFrom.clear();
    _date.text = DateTime.now().toIso8601String().substring(0, 10);
    setState(() {});
  }

  Future<void> _edit(core.Map<String, dynamic> row) async {
    setState(() { _loading = true; _error = null; });
    try {
      final doc = await widget.api.fetchJournalEntryDocument(row['name'].toString());
      if (!mounted) return;
      if (doc['docstatus'] != 0 || doc['company'] != _company) throw const FormatException('المستند لم يعد مسودة لهذه الشركة.');
      for (final line in _lines) { line.dispose(); }
      _lines.clear();
      final raw = doc['accounts'];
      if (raw is List) {
        for (final item in raw.whereType<core.Map>()) {
          _lines.add(_JournalLine(
            account: item['account']?.toString() ?? '',
            debit: (item['debit_in_account_currency'] ?? item['debit'] ?? '').toString(),
            credit: (item['credit_in_account_currency'] ?? item['credit'] ?? '').toString(),
            exchangeRate: (item['exchange_rate'] ?? '1').toString(),
            costCenter: item['cost_center']?.toString() ?? '',
            project: item['project']?.toString() ?? '',
            bankAccount: item['bank_account']?.toString() ?? '',
            referenceDueDate: item['reference_due_date']?.toString() ?? '',
            isAdvance: item['is_advance']?.toString() ?? 'No',
            userRemark: item['user_remark']?.toString() ?? '',
            partyType: item['party_type']?.toString() ?? '',
            party: item['party']?.toString() ?? '',
            referenceType: item['reference_type']?.toString() ?? '',
            referenceName: item['reference_name']?.toString() ?? '',
          ));
        }
      }
      while (_lines.length < 2) { _lines.add(_JournalLine()); }
      setState(() {
        _editing = doc['name'].toString();
        _date.text = doc['posting_date']?.toString() ?? _date.text;
        _remark.text = doc['user_remark']?.toString() ?? '';
        _entryVoucherType = doc['voucher_type']?.toString() ?? 'Journal Entry';
        _chequeNo.text = doc['cheque_no']?.toString() ?? '';
        _chequeDate.text = doc['cheque_date']?.toString() ?? '';
        _billNo.text = doc['bill_no']?.toString() ?? '';
        _billDate.text = doc['bill_date']?.toString() ?? '';
        _dueDate.text = doc['due_date']?.toString() ?? '';
        _modeOfPayment.text = doc['mode_of_payment']?.toString() ?? '';
        _payToReceivedFrom.text = doc['pay_to_recd_from']?.toString() ?? '';
        _isOpening = doc['is_opening']?.toString() ?? 'No';
      });
    } catch (e) { if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _save() async {
    if (_saving || _company == null) return;
    setState(() { _saving = true; _error = null; });
    try {
      final result = await widget.api.saveJournalEntryDraft(
        name: _editing, company: _company!, postingDate: _date.text.trim(),
        remark: _remark.text, voucherType: _entryVoucherType,
        chequeNo: _chequeNo.text, chequeDate: _chequeDate.text,
        billNo: _billNo.text, billDate: _billDate.text, dueDate: _dueDate.text,
        isOpening: _isOpening, modeOfPayment: _modeOfPayment.text,
        payToReceivedFrom: _payToReceivedFrom.text,
        accounts: _lines.map((e) => {
          'account': e.account.text, 'debit': _amount(e.debit.text), 'credit': _amount(e.credit.text),
          'cost_center': e.costCenter.text, 'project': e.project.text,
          'bank_account': e.bankAccount.text,
          'reference_due_date': e.referenceDueDate.text,
          'is_advance': e.isAdvance,
          'user_remark': e.userRemark.text,
          'exchange_rate': _amount(e.exchangeRate.text),
          'party_type': e.partyType, 'party': e.party.text,
          'reference_type': e.referenceType, 'reference_name': e.referenceName.text,
        }).toList(),
      );
      if (!mounted) return;
      _resetForm();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم حفظ المسودة: ${result['name']}')));
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => _saving = false); }
  }

  void _openJournalEntryDetails(core.Map<String, dynamic> row) {
    final name = row['name']?.toString().trim() ?? '';
    if (name.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WorkspaceNativeDestinationPage(
        api: widget.api,
        title: 'القيد • $name',
        linkType: 'DocTypeDocument',
        target: 'Journal Entry|$name',
      ),
    ));
  }

  Future<void> _submit(core.Map<String, dynamic> row) async {
    if (_submitting) return;
    final name = row['name']?.toString() ?? '';
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('ترحيل القيد اليومي'),
      content: Text('سيتم ترحيل القيد $name نهائياً عبر ERPNext، وقد ينشئ قيوداً محاسبية مؤثرة. راجع التاريخ والحسابات والتوازن قبل المتابعة.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ترحيل')),
      ],
    ));
    if (confirmed != true || !mounted) return;
    setState(() { _submitting = true; _error = null; });
    try {
      await widget.api.submitJournalEntry(name, company: _company!);
      if (!mounted) return;
      if (_editing == name) _resetForm();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أكد ERPNext ترحيل القيد.')));
      await _load();
    } catch (e) { if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', '')); }
    finally { if (mounted) setState(() => _submitting = false); }
  }


  Future<void> _cancel(core.Map<String, dynamic> row) async {
    final name = row['name']?.toString() ?? '';
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('تأكيد إلغاء القيد'),
      content: Text('سيُرسل طلب إلغاء القيد المرحّل $name إلى ERPNext. قد يرفض النظام الإلغاء إذا وُجدت قيود أو مستندات مرتبطة.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إلغاء القيد')),
      ],
    ));
    if (confirmed != true || !mounted || _submitting) return;
    setState(() { _submitting = true; _error = null; });
    try {
      await widget.api.cancelJournalEntry(name, company: _company ?? '');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('أكد ERPNext إلغاء القيد $name.')));
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _reverse(core.Map<String, dynamic> row) async {
    final name = row['name']?.toString() ?? '';
    final date = TextEditingController(text: DateTime.now().toIso8601String().substring(0, 10));
    final confirmed = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('إنشاء قيد عكسي'),
      content: TextField(controller: date, decoration: const InputDecoration(labelText: 'تاريخ القيد العكسي YYYY-MM-DD')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('رجوع')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('إنشاء مسودة عكس')),
      ],
    ));
    if (confirmed != true || !mounted || _submitting) { date.dispose(); return; }
    setState(() { _submitting = true; _error = null; });
    try {
      final reversal = await widget.api.createJournalEntryReversalDraft(
        name: name, company: _company ?? '', postingDate: date.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تم إنشاء مسودة القيد العكسي: ${reversal['name']}')));
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      date.dispose();
      if (mounted) setState(() => _submitting = false);
    }
  }

  List<List<dynamic>> _journalReferenceFilters(_JournalLine line) {
    final doctype = line.referenceType;
    final filters = <List<dynamic>>[
      ['docstatus', '=', 1],
    ];
    if (doctype == 'Sales Invoice' || doctype == 'Purchase Invoice') {
      filters.add(['outstanding_amount', '!=', 0]);
      if (line.costCenter.text.trim().isNotEmpty) {
        filters.add(['cost_center', 'in', ['', line.costCenter.text.trim()]]);
      }
      filters.add([
        doctype == 'Sales Invoice' ? 'debit_to' : 'credit_to',
        '=',
        line.account.text.trim(),
      ]);
    } else if (doctype == 'Sales Order' || doctype == 'Purchase Order') {
      filters.add(['per_billed', '<', 100]);
    }
    if (line.partyType.isNotEmpty && line.party.text.trim().isNotEmpty) {
      if (doctype.startsWith('Sales')) {
        filters.add(['customer', '=', line.party.text.trim()]);
      } else if (doctype.startsWith('Purchase')) {
        filters.add(['supplier', '=', line.party.text.trim()]);
      }
    }
    return filters;
  }

  Future<void> _pickJournalLineDate(_JournalLine line) async {
    final current = DateTime.tryParse(line.referenceDueDate.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => line.referenceDueDate.text = _postingDateString(picked));
  }

  Future<String?> _chooseJournalReference({
    required String doctype,
    required String label,
    String? current,
    String? account,
    String? party,
    List<List<dynamic>> additionalFilters = const [],
  }) async {
    final isMasterReference = const {
      'Cost Center', 'Project', 'Customer', 'Supplier', 'Employee',
    }.contains(doctype);
    var referenceHasCompany = false;
    var referenceHasDisabled = false;
    var referenceHasEnabled = false;
    var referenceHasGroup = false;
    var referenceHasStatus = false;
    if (!isMasterReference) {
      try {
        final meta = await widget.api.fetchDocTypeMeta(doctype);
        final metadataFields = (meta['fields'] as List? ?? const [])
            .whereType<core.Map>()
            .map((field) => field['fieldname']?.toString() ?? '')
            .toSet();
        referenceHasCompany = metadataFields.contains('company');
        referenceHasDisabled = metadataFields.contains('disabled');
        referenceHasEnabled = metadataFields.contains('enabled');
        referenceHasGroup = metadataFields.contains('is_group');
        referenceHasStatus = metadataFields.contains('status');
      } catch (_) {
        // Keep the safe name-only search when metadata is not readable.
      }
    }
    final query = TextEditingController();
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        var results = <core.Map<String, dynamic>>[];
        var offset = 0;
        var loading = false;
        var started = false;
        var hasMore = false;
        String? loadError;
        Future<void> load(StateSetter refresh, {bool more = false}) async {
          if (loading || (more && !hasMore)) return;
          refresh(() { loading = true; loadError = null; });
          try {
            final page = doctype == 'Journal Entry'
                ? await widget.api.fetchJournalEntryReferenceOptions(
                    account: account ?? '',
                    party: party,
                    search: query.text,
                    start: more ? offset : 0,
                  )
                : isMasterReference
                    ? await widget.api.fetchMasterDataRows(
                        doctype: doctype,
                        search: query.text,
                        start: more ? offset : 0,
                      )
                    : await widget.api.fetchDocTypeRows(
                    doctype: doctype,
                    fields: doctype == 'Bank Account'
                        ? const ['name', 'company', 'account', 'is_company_account', 'disabled', 'account_name', 'bank']
                        : [
                            'name',
                            if (referenceHasCompany) 'company',
                            if (referenceHasDisabled) 'disabled',
                            if (referenceHasEnabled) 'enabled',
                            if (referenceHasGroup) 'is_group',
                            if (referenceHasStatus) 'status',
                          ],
                    search: query.text,
                    searchFields: doctype == 'Bank Account'
                        ? const ['name', 'account_name', 'bank']
                        : const ['name'],
                    filters: [
                      if (referenceHasCompany && _company != null)
                        ['company', '=', _company],
                      ...additionalFilters,
                      if (doctype == 'Bank Account') ...[
                        ['account', '=', account ?? ''],
                        ['is_company_account', '=', 1],
                        ['disabled', '=', 0],
                      ] else ...[
                        if (referenceHasDisabled) ['disabled', '=', 0],
                        if (referenceHasEnabled) ['enabled', '=', 1],
                      ],
                    ],
                    start: more ? offset : 0,
                  );
            if (!sheetContext.mounted) return;
            refresh(() {
              final eligible = page.where((row) =>
                (row['company'] == null || row['company']?.toString() == _company) &&
                row['disabled'] != 1 && row['disabled'] != true &&
                row['enabled'] != 0 && row['enabled'] != false &&
                (doctype != 'Cost Center' || (row['is_group'] != 1 && row['is_group'] != true)) &&
                (doctype != 'Employee' || row['status'] == null || row['status'] == 'Active') &&
                (doctype != 'Bank Account' ||
                    ((row['is_company_account'] == 1 || row['is_company_account'] == true) &&
                     row['account']?.toString() == account))
              ).toList(growable: false);
              if (more) {
                final known = results.map((row) => row['name']).toSet();
                results.addAll(eligible.where((row) => !known.contains(row['name'])));
              } else {
                results = eligible;
              }
              offset = more ? offset + page.length : page.length;
              hasMore = page.length == FrappeApi.pageSize;
            });
          } catch (error) {
            if (sheetContext.mounted) refresh(() => loadError = error.toString().replaceFirst('Exception: ', ''));
          } finally {
            if (sheetContext.mounted) refresh(() => loading = false);
          }
        }
        return StatefulBuilder(builder: (context, refresh) {
          if (!started) {
            started = true;
            WidgetsBinding.instance.addPostFrameCallback((_) { if (sheetContext.mounted) load(refresh); });
          }
          return Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.of(context).viewInsets.bottom + 16),
            child: SizedBox(
              height: MediaQuery.of(context).size.height * .72,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('اختيار $label', style: Theme.of(context).textTheme.titleLarge),
                TextField(
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) { refresh(() { results = []; offset = 0; hasMore = false; }); load(refresh); },
                  decoration: InputDecoration(labelText: 'ابحث في $label', prefixIcon: const Icon(Icons.search)),
                ),
                if (loading) const LinearProgressIndicator(),
                if (loadError != null) ListTile(title: const Text('تعذر تحميل البيانات'), subtitle: Text(loadError!)),
                Expanded(
                  child: results.isEmpty && !loading
                    ? const Center(child: Text('لا توجد نتائج ضمن الشركة المحددة'))
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final row = results[index];
                          final id = row['name']?.toString() ?? '';
                          final display = (row['description'] ?? row['cost_center_name'] ?? row['project_name'] ?? id).toString();
                          return ListTile(
                            title: Text(display),
                            subtitle: Text(id),
                            trailing: current == id ? const Icon(Icons.check_circle_outline) : null,
                            onTap: id.isEmpty ? null : () => Navigator.pop(sheetContext, id),
                          );
                        },
                      ),
                ),
                if (hasMore) OutlinedButton.icon(
                  onPressed: loading ? null : () => load(refresh, more: true),
                  icon: const Icon(Icons.expand_more),
                  label: const Text('تحميل نتائج إضافية'),
                ),
              ]),
            ),
          );
        });
      },
    );
    query.dispose();
    return selected;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('القيود اليومية'), actions: [
      IconButton(tooltip: 'فتح قائمة الجوال', onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkspaceNativeDestinationPage(api: widget.api, title: 'Journal Entry', linkType: 'DocTypeList', target: 'Journal Entry'))), icon: const Icon(Icons.arrow_forward)),
    ]),
    body: ListView(padding: const EdgeInsets.all(14), children: [
      DropdownButtonFormField<String>(
        initialValue: _company, isExpanded: true,
        decoration: const InputDecoration(labelText: 'الشركة'),
        items: widget.companies.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
        onChanged: _loading || _saving || _submitting ? null : (v) { setState(() { _company = v; _drafts = []; _offset = 0; _hasMore = false; }); _accountSearch.clear(); _resetForm(); _loadAccounts(); _load(); },
      ),
      const SizedBox(height: 12),
      Text(_editing == null ? 'إنشاء قيد جديد' : 'تعديل المسودة $_editing', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(
        key: ValueKey('journal-entry-voucher-type-' + _entryVoucherType + '-' + _voucherTypes.join('|')),
        initialValue: _voucherTypes.contains(_entryVoucherType) ? _entryVoucherType : null,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'نوع القيد'),
        items: _voucherTypes.map((value) => DropdownMenuItem(
          value: value,
          child: Text(value, overflow: TextOverflow.ellipsis),
        )).toList(),
        onChanged: _saving || _submitting || _voucherTypesLoading
            ? null
            : (value) {
                if (value != null) setState(() => _entryVoucherType = value);
              },
      ),
      if (_entryVoucherType == 'Bank Entry') ...[
        TextField(
          controller: _chequeNo,
          enabled: !_saving && !_submitting,
          decoration: const InputDecoration(labelText: 'رقم الشيك / المرجع البنكي *'),
        ),
        TextField(
          controller: _chequeDate,
          readOnly: true,
          enabled: !_saving && !_submitting,
          onTap: _saving || _submitting ? null : () => _pickParentDate(_chequeDate),
          decoration: const InputDecoration(
            labelText: 'تاريخ الشيك *',
            suffixIcon: Icon(Icons.calendar_today),
          ),
        ),
      ],
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('تفاصيل القيد الإضافية'),
        subtitle: Text([
          if (_billNo.text.isNotEmpty) 'فاتورة: ' + _billNo.text,
          if (_modeOfPayment.text.isNotEmpty) 'طريقة الدفع: ' + _modeOfPayment.text,
        ].join(' • ')),
        children: [
          TextField(
            controller: _billNo,
            enabled: !_saving && !_submitting,
            decoration: const InputDecoration(labelText: 'رقم الفاتورة / المستند'),
          ),
          TextField(
            controller: _billDate,
            readOnly: true,
            enabled: !_saving && !_submitting,
            onTap: _saving || _submitting ? null : () => _pickParentDate(_billDate),
            decoration: const InputDecoration(labelText: 'تاريخ الفاتورة', suffixIcon: Icon(Icons.calendar_today)),
          ),
          TextField(
            controller: _dueDate,
            readOnly: true,
            enabled: !_saving && !_submitting,
            onTap: _saving || _submitting ? null : () => _pickParentDate(_dueDate),
            decoration: const InputDecoration(labelText: 'تاريخ الاستحقاق', suffixIcon: Icon(Icons.calendar_today)),
          ),
          DropdownButtonFormField<String>(
            key: ValueKey('journal-is-opening-$_isOpening-${_openingOptions.join('|')}'),
            initialValue: _openingOptions.contains(_isOpening) ? _isOpening : null,
            decoration: InputDecoration(
              labelText: 'قيد افتتاحي؟',
              helperText: _openingOptions.isEmpty
                  ? 'خيارات القيد الافتتاحي غير متاحة من تعريف ERPNext.'
                  : null,
            ),
            items: _openingOptions.map((value) => DropdownMenuItem(
              value: value,
              child: Text(value == 'Yes' ? 'نعم' : value == 'No' ? 'لا' : value),
            )).toList(),
            onChanged: _saving || _submitting || _openingOptions.isEmpty
                ? null
                : (value) {
                    if (value != null) setState(() => _isOpening = value);
                  },
          ),
          TextFormField(
            controller: _modeOfPayment,
            readOnly: true,
            enabled: !_saving && !_submitting,
            onTap: _saving || _submitting ? null : () async {
              final selected = await _chooseJournalReference(
                doctype: 'Mode of Payment',
                label: 'طريقة الدفع',
                current: _modeOfPayment.text,
              );
              if (selected != null && mounted) setState(() => _modeOfPayment.text = selected);
            },
            decoration: const InputDecoration(labelText: 'طريقة الدفع', suffixIcon: Icon(Icons.search)),
          ),
          TextField(
            controller: _payToReceivedFrom,
            enabled: !_saving && !_submitting,
            decoration: const InputDecoration(labelText: 'الدفع إلى / الاستلام من'),
          ),
        ],
      ),
      TextField(
        controller: _accountSearch,
        enabled: !_accountsLoading && !_saving && !_submitting,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _loadAccounts(),
        decoration: InputDecoration(
          labelText: 'ابحث عن حساب الحركة',
          hintText: 'اسم الحساب أو رمزه أو نوعه',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(
            tooltip: 'بحث في دليل الحسابات',
            onPressed: _accountsLoading || _saving || _submitting ? null : _loadAccounts,
            icon: const Icon(Icons.search),
          ),
        ),
      ),
      if (_accountsLoading) const LinearProgressIndicator(),
      if (_accountError != null)
        Card(
          child: ListTile(
            leading: const Icon(Icons.error_outline),
            title: const Text('تعذر تحميل الحسابات'),
            subtitle: Text(_accountError!),
            trailing: IconButton(
              tooltip: 'إعادة المحاولة',
              onPressed: _accountsLoading ? null : _loadAccounts,
              icon: const Icon(Icons.refresh),
            ),
          ),
        ),
      if (!_accountsLoading && _accountError == null && _accountOptions.isEmpty)
        const Text('لا توجد حسابات حركة مطابقة. ابحث بالاسم أو الرمز، وتأكد من صلاحية قراءة Account.'),
      const SizedBox(height: 8),
      TextField(
        controller: _date,
        readOnly: true,
        enabled: !_saving && !_submitting,
        onTap: _saving || _submitting ? null : _pickPostingDate,
        decoration: const InputDecoration(
          labelText: 'تاريخ القيد',
          hintText: 'YYYY-MM-DD',
          suffixIcon: Icon(Icons.calendar_today_outlined),
        ),
      ),
      const SizedBox(height: 8),
      TextField(controller: _remark, enabled: !_saving && !_submitting, decoration: const InputDecoration(labelText: 'البيان / شرح القيد')),
      const SizedBox(height: 12),
      ...List.generate(_lines.length, (i) {
        final line = _lines[i];
        final selectedAccount = line.account.text.trim();
        final selectedAccountFound = _accountOptions.any((row) => row['name']?.toString() == selectedAccount);
        return Card(child: Padding(padding: const EdgeInsets.all(10), child: Column(children: [
          Row(children: [
            Expanded(child: Text('السطر ${i + 1}', style: const TextStyle(fontWeight: FontWeight.bold))),
            if (_lines.length > 2) IconButton(onPressed: _saving || _submitting ? null : () { setState(() { _lines.removeAt(i).dispose(); }); }, icon: const Icon(Icons.delete_outline)),
          ]),
          DropdownButtonFormField<String>(
            key: ValueKey('journal-account-$i-$selectedAccount'),
            initialValue: selectedAccount.isEmpty ? null : selectedAccount,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'حساب الحركة'),
            items: [
              ..._accountOptions.map((account) {
                final id = account['name']?.toString() ?? '';
                final name = account['account_name']?.toString() ?? id;
                final currency = account['account_currency']?.toString() ?? '';
                return DropdownMenuItem(
                  value: id,
                  child: Text('$name • $id${currency.isEmpty ? '' : ' • $currency'}', overflow: TextOverflow.ellipsis),
                );
              }),
              if (selectedAccount.isNotEmpty && !selectedAccountFound)
                DropdownMenuItem(
                  value: selectedAccount,
                  child: Text('$selectedAccount • غير موجود في نتائج البحث الحالية', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _saving || _submitting || _accountsLoading ? null : (value) {
              if (value == null) return;
              setState(() {
                line.account.text = value;
               line.partyType = '';
               line.party.clear();
                line.bankAccount.clear();
                line.referenceType = '';
                line.referenceName.clear();
                line.referenceDueDate.clear();
                final selected = _accountOptions.firstWhere(
                  (row) => row['name']?.toString() == value,
                  orElse: () => <String, dynamic>{},
                );
                final accountCurrency = selected['account_currency']?.toString().trim() ?? '';
                final matchingCompanies = widget.companies
                    .where((company) => company.name == _company);
                final companyCurrency = matchingCompanies.isEmpty
                    ? null
                    : matchingCompanies.first.defaultCurrency;
                // Local-currency accounts use 1; foreign-currency accounts
                // require an explicit exchange rate instead of silently assuming 1.
                line.exchangeRate.text = accountCurrency.isEmpty ||
                        companyCurrency == null || accountCurrency == companyCurrency
                    ? '1'
                    : '';
              });
            },
            validator: (value) => value == null || value.trim().isEmpty ? 'اختر حساب حركة من دليل الشركة.' : null,
          ),
          const SizedBox(height: 8),
          TextField(controller: line.exchangeRate, enabled: !_saving && !_submitting, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'سعر تحويل عملة الحساب إلى عملة الشركة (1 للحسابات المحلية)')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: line.debit, enabled: !_saving && !_submitting, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'مدين بعملة الحساب'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: line.credit, enabled: !_saving && !_submitting, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'دائن بعملة الحساب'))),
          ]),
          const SizedBox(height: 8),
          TextFormField(
            controller: line.costCenter,
            readOnly: true,
            enabled: !_saving && !_submitting,
            onTap: _saving || _submitting ? null : () async {
              final selected = await _chooseJournalReference(
                doctype: 'Cost Center',
                label: 'مركز التكلفة',
                current: line.costCenter.text,
              );
              if (selected != null && mounted) setState(() {
                 line.costCenter.text = selected;
                 line.referenceName.clear();
                 line.referenceDueDate.clear();
               });
            },
            decoration: const InputDecoration(labelText: 'مركز التكلفة (اختياري)', hintText: 'ابحث واختر من مراكز الشركة', suffixIcon: Icon(Icons.search)),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: line.project,
            readOnly: true,
            enabled: !_saving && !_submitting,
            onTap: _saving || _submitting ? null : () async {
              final selected = await _chooseJournalReference(
                doctype: 'Project',
                label: 'المشروع',
                current: line.project.text,
              );
              if (selected != null && mounted) setState(() => line.project.text = selected);
            },
            decoration: const InputDecoration(labelText: 'المشروع (اختياري)', hintText: 'ابحث واختر من مشاريع الشركة', suffixIcon: Icon(Icons.search)),
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: line.partyType.isNotEmpty || line.referenceType.isNotEmpty ||
                line.bankAccount.text.isNotEmpty || line.referenceDueDate.text.isNotEmpty ||
                line.userRemark.text.isNotEmpty || line.isAdvance == 'Yes',
            title: const Text('تفاصيل الطرف والمرجع'),
            subtitle: Text(
              [
                if (line.party.text.isNotEmpty) line.party.text,
                if (line.referenceName.text.isNotEmpty) line.referenceName.text,
              ].join(' • '),
            ),
            children: [
              TextFormField(
                key: ValueKey('journal-bank-account-$i-${line.bankAccount.text}'),
                controller: line.bankAccount,
                readOnly: true,
                enabled: !_saving && !_submitting,
                onTap: _saving || _submitting ? null : () async {
                  final selected = await _chooseJournalReference(
                    doctype: 'Bank Account',
                    label: 'حساب البنك',
                    current: line.bankAccount.text,
                    account: line.account.text,
                  );
                  if (selected != null && mounted) setState(() => line.bankAccount.text = selected);
                },
                decoration: const InputDecoration(
                  labelText: 'حساب البنك (اختياري)',
                  hintText: 'اختر حساب بنك الشركة',
                  suffixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('journal-is-advance-$i-${line.isAdvance}-${_advanceOptions.join('|')}'),
                initialValue: _advanceOptions.contains(line.isAdvance) ? line.isAdvance : null,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'هل هذا السطر سلفة؟',
                  helperText: _advanceOptions.isEmpty
                      ? 'خيارات السلفة غير متاحة من تعريف ERPNext.'
                      : null,
                ),
                items: _advanceOptions.map((value) => DropdownMenuItem(
                  value: value,
                  child: Text(value == 'No' ? 'لا' : value == 'Yes' ? 'نعم' : value),
                )).toList(),
                onChanged: _saving || _submitting || _advanceOptions.isEmpty
                    ? null
                    : (value) {
                        if (value != null) setState(() => line.isAdvance = value);
                      },
              ),
              TextFormField(
                key: ValueKey('journal-reference-due-date-$i-${line.referenceDueDate.text}'),
                controller: line.referenceDueDate,
                readOnly: true,
                enabled: !_saving && !_submitting && line.referenceType.isNotEmpty,
                onTap: _saving || _submitting || line.referenceType.isEmpty
                    ? null : () => _pickJournalLineDate(line),
                decoration: const InputDecoration(
                  labelText: 'تاريخ استحقاق المرجع (اختياري)',
                  suffixIcon: Icon(Icons.calendar_today),
                ),
              ),
              TextFormField(
                controller: line.userRemark,
                enabled: !_saving && !_submitting,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'ملاحظة السطر (اختياري)'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('journal-party-type-$i-${line.partyType}'),
                initialValue: line.partyType,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'نوع الطرف (اختياري)'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('بدون طرف')),
                  ...{
                    ..._partyTypesFor(line),
                    if (line.partyType.isNotEmpty) line.partyType,
                  }.map((value) => DropdownMenuItem(
                    value: value,
                    child: Text(switch (value) {
                      'Customer' => 'عميل',
                      'Supplier' => 'مورد',
                      'Employee' => 'موظف',
                      'Shareholder' => 'مساهم',
                      _ => value,
                    }),
                  )),
                ],
                onChanged: _saving || _submitting ? null : (value) {
                  if (value == null) return;
                  setState(() {
                    line.partyType = value;
                    line.party.clear();
                    line.referenceType = '';
                    line.referenceName.clear();
                    line.referenceDueDate.clear();
                  });
                },
              ),
              if (line.partyType.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextFormField(
                    key: ValueKey('journal-party-$i-${line.partyType}-${line.party.text}'),
                    controller: line.party,
                    readOnly: true,
                    enabled: !_saving && !_submitting,
                    onTap: _saving || _submitting ? null : () async {
                      final selected = await _chooseJournalReference(
                        doctype: line.partyType,
                        label: line.partyType == 'Customer' ? 'العميل'
                            : line.partyType == 'Supplier' ? 'المورد'
                            : line.partyType == 'Employee' ? 'الموظف' : 'المساهم',
                        current: line.party.text,
                      );
                      if (selected != null && mounted) setState(() {
                         line.party.text = selected;
                         line.referenceName.clear();
                         line.referenceDueDate.clear();
                       });
                    },
                    decoration: const InputDecoration(
                      labelText: 'الطرف',
                      hintText: 'ابحث واختر الطرف من ERPNext',
                      suffixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('journal-reference-type-$i-${line.referenceType}'),
                initialValue: line.referenceType.isEmpty ? '' : line.referenceType,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'نوع المرجع (اختياري)',
                  helperText: _referenceTypesLoading
                      ? 'جارٍ تحميل الخيارات من ERPNext...'
                      : _referenceTypes.isEmpty
                          ? 'خيارات نوع المرجع غير متاحة من تعريف ERPNext.'
                          : null,
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('بدون مرجع')),
                  ...{
                    ..._referenceTypes,
                    if (line.referenceType.isNotEmpty) line.referenceType,
                  }.map((value) => DropdownMenuItem(value: value, child: Text(value))),
                ],
                onChanged: _saving || _submitting || _referenceTypesLoading ? null : (value) {
                  if (value == null) return;
                  setState(() {
                    line.referenceType = value;
                    line.referenceName.clear();
                    line.referenceDueDate.clear();
                  });
                },
              ),
              if (line.referenceType.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TextFormField(
                    key: ValueKey('journal-reference-name-$i-${line.referenceType}-${line.referenceName.text}'),
                    controller: line.referenceName,
                    readOnly: true,
                    enabled: !_saving && !_submitting,
                    onTap: _saving || _submitting ? null : () async {
                      if ((line.referenceType.startsWith('Sales') ||
                           line.referenceType.startsWith('Purchase')) &&
                          (line.partyType.isEmpty || line.party.text.trim().isEmpty)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('حدد نوع الطرف والطرف أولاً لاختيار مستند البيع أو الشراء.')),
                        );
                        return;
                      }
                      final selected = await _chooseJournalReference(
                        doctype: line.referenceType,
                        label: 'المستند المرجعي',
                        current: line.referenceName.text,
                        account: line.account.text,
                        party: line.party.text.trim().isEmpty ? null : line.party.text.trim(),
                        additionalFilters: _journalReferenceFilters(line),
                      );
                      if (selected != null && mounted) setState(() => line.referenceName.text = selected);
                    },
                    decoration: const InputDecoration(
                      labelText: 'رقم المرجع',
                      hintText: 'ابحث واختر المستند المرجعي',
                      suffixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
  
            ],
          ),
        ])));
      }),
      OutlinedButton.icon(onPressed: _saving || _submitting ? null : () => setState(() => _lines.add(_JournalLine())), icon: const Icon(Icons.add), label: const Text('إضافة سطر')),
      const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('يحوّل التطبيق مبالغ كل حساب إلى عملة الشركة بسعر التحويل المحدد، ويشترط توازن إجمالي المدين والدائن بعملة الشركة.')),
      Card(child: ListTile(
        title: Text('المدين: ${_debit.toStringAsFixed(2)}'),
        subtitle: Text('الدائن: ${_credit.toStringAsFixed(2)}'),
        trailing: Icon((_debit > 0 && (_debit - _credit).abs() <= 0.005) ? Icons.check_circle : Icons.balance,
          color: (_debit > 0 && (_debit - _credit).abs() <= 0.005) ? Colors.green : null),
      )),
      FilledButton.icon(onPressed: _saving || _loading || _submitting ? null : _save, icon: const Icon(Icons.save_outlined), label: Text(_saving ? 'جارٍ الحفظ...' : 'حفظ المسودة')),
      if (_editing != null) TextButton(onPressed: _saving || _submitting ? null : _resetForm, child: const Text('إلغاء التعديل')),
      const Divider(height: 30),
      Text('سجل القيود اليومية', style: Theme.of(context).textTheme.titleLarge),
      DropdownButtonFormField<int?>(
        initialValue: _docStatus,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'حالة القيد'),
        items: const [
          DropdownMenuItem<int?>(value: null, child: Text('المسودات والقيود المرحلة')),
          DropdownMenuItem<int?>(value: 0, child: Text('المسودات فقط')),
          DropdownMenuItem<int?>(value: 1, child: Text('القيود المرحلة فقط')),
          DropdownMenuItem<int?>(value: 2, child: Text('القيود الملغاة فقط')),
        ],
        onChanged: _loading || _loadingMore || _saving || _submitting ? null : (value) {
          setState(() { _docStatus = value; _drafts = []; _offset = 0; _hasMore = false; });
          _load();
        },
      ),
      DropdownButtonFormField<String?>(
        initialValue: _voucherType,
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'نوع القيد'),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('كل أنواع القيود')),
          ..._voucherTypes.map((value) => DropdownMenuItem<String?>(
            value: value, child: Text(value, overflow: TextOverflow.ellipsis),
          )),
        ],
        onChanged: _loading || _loadingMore || _saving || _submitting || _voucherTypesLoading ? null : (value) {
          setState(() { _voucherType = value; _drafts = []; _offset = 0; _hasMore = false; });
          _load();
        },
      ),
      ExpansionTile(
        title: const Text('فترة تاريخ القيد'),
        children: [
          TextField(
            controller: _postingFrom,
            readOnly: true,
            decoration: const InputDecoration(labelText: 'من تاريخ', suffixIcon: Icon(Icons.calendar_today_outlined)),
            onTap: () => _pickFilterDate(_postingFrom),
          ),
          TextField(
            controller: _postingTo,
            readOnly: true,
            decoration: const InputDecoration(labelText: 'إلى تاريخ', suffixIcon: Icon(Icons.calendar_today_outlined)),
            onTap: () => _pickFilterDate(_postingTo),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Wrap(spacing: 8, children: [
              TextButton(
                onPressed: _loading || _loadingMore ? null : () {
                  setState(() {
                    _postingFrom.clear();
                    _postingTo.clear();
                    _drafts = [];
                    _offset = 0;
                    _hasMore = false;
                  });
                  _load();
                },
                child: const Text('مسح الفترة'),
              ),
              FilledButton.tonal(
                onPressed: _loading || _loadingMore ? null : () {
                  setState(() { _drafts = []; _offset = 0; _hasMore = false; });
                  _load();
                },
                child: const Text('تطبيق الفترة'),
              ),
            ]),
          ),
        ],
      ),
      TextField(controller: _search, enabled: !_loading && !_loadingMore && !_saving && !_submitting, textInputAction: TextInputAction.search, onSubmitted: (_) => _load(),
        decoration: InputDecoration(labelText: 'بحث برقم القيد أو البيان', suffixIcon: IconButton(onPressed: _loading || _loadingMore || _saving || _submitting ? null : _load, icon: const Icon(Icons.search)))),
      if (_loading) const LinearProgressIndicator(),
      if (_error != null) Card(color: Theme.of(context).colorScheme.errorContainer, child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!))),
      if (_drafts.isEmpty && !_loading) const ListTile(title: Text('لا توجد قيود مطابقة للفلاتر أو لا تتوفر صلاحية القراءة.')),
      ..._drafts.map((row) => Card(child: ListTile(
        title: Text('${row['name']?.toString() ?? ''} • ${row['docstatus'] == 1 ? 'مرحّل' : row['docstatus'] == 2 ? 'ملغى' : 'مسودة'}'),
        subtitle: Text('${row['posting_date'] ?? ''} • مدين ${row['total_debit'] ?? '—'} • دائن ${row['total_credit'] ?? '—'}'),
        onTap: _loading || _loadingMore || _saving || _submitting
            ? null
            : row['docstatus'] == 0
                ? () => _edit(row)
                : () => _openJournalEntryDetails(row),
        trailing: row['docstatus'] == 0
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: 'التفاصيل والحقول المتقدمة',
                onPressed: _loading || _loadingMore || _saving || _submitting
                    ? null : () => _openJournalEntryDetails(row),
                icon: const Icon(Icons.open_in_new),
              ),
              IconButton(
                tooltip: 'ترحيل',
                onPressed: _submitting ? null : () => _submit(row),
                icon: const Icon(Icons.publish),
              ),
            ])
          : row['docstatus'] == 1
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(tooltip: 'إنشاء قيد عكسي', onPressed: _submitting ? null : () => _reverse(row), icon: const Icon(Icons.swap_horiz)),
                  IconButton(tooltip: 'إلغاء القيد', onPressed: _submitting ? null : () => _cancel(row), icon: const Icon(Icons.cancel_outlined)),
                ])
              : const Icon(Icons.block_outlined, color: Colors.grey),
      ))),
      if (_hasMore || _loadingMore)
        OutlinedButton.icon(
          onPressed: _loadingMore || _loading ? null : () => _load(more: true),
          icon: _loadingMore
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.expand_more),
          label: Text(_loadingMore ? 'جارٍ تحميل المزيد...' : 'تحميل قيود إضافية'),
        ),
      const SizedBox(height: 20),
    ]),
  );
}

class _JournalLine {
  _JournalLine({
    String account = '',
    String debit = '',
    String credit = '',
    String exchangeRate = '1',
    String costCenter = '',
    String project = '',
    String bankAccount = '',
    String referenceDueDate = '',
    this.isAdvance = 'No',
    String userRemark = '',
    this.partyType = '',
    String party = '',
    this.referenceType = '',
    String referenceName = '',
  })  : account = TextEditingController(text: account),
        debit = TextEditingController(text: debit),
        credit = TextEditingController(text: credit),
        exchangeRate = TextEditingController(text: exchangeRate),
        costCenter = TextEditingController(text: costCenter),
        project = TextEditingController(text: project),
        bankAccount = TextEditingController(text: bankAccount),
        referenceDueDate = TextEditingController(text: referenceDueDate),
        userRemark = TextEditingController(text: userRemark),
        party = TextEditingController(text: party),
        referenceName = TextEditingController(text: referenceName);
  final TextEditingController account, debit, credit, exchangeRate, costCenter, project,
      bankAccount, referenceDueDate, userRemark, party, referenceName;
  String isAdvance;
  String partyType;
  String referenceType;
  void dispose() {
    account.dispose();
    debit.dispose();
    credit.dispose();
    exchangeRate.dispose();
    costCenter.dispose();
    project.dispose();
    bankAccount.dispose();
    referenceDueDate.dispose();
    userRemark.dispose();
    party.dispose();
    referenceName.dispose();
  }
}
