import 'dart:async';
import 'dart:core';
import 'dart:core' as core;
import 'package:flutter/material.dart';
import 'api/frappe_api.dart';
import 'workspace_native_destination_page.dart';
import 'workspace_report_page.dart';
import 'doctype_workspace_editor_page.dart';
import 'doctype_workspace_model.dart';
import 'models/erp_models.dart';

class ChartOfAccountsPage extends StatefulWidget {
  const ChartOfAccountsPage({super.key, required this.api, required this.companies});
  final FrappeApi api;
  final List<ErpCompany> companies;
  @override
  State<ChartOfAccountsPage> createState() => _ChartOfAccountsPageState();
}

class _ChartOfAccountsPageState extends State<ChartOfAccountsPage> {
  String? company;
  final search = TextEditingController();
  List<core.Map<String, dynamic>> rows = [];
  bool loading = false, loadingMore = false, hasMore = false;
  bool includeDisabled = false;
  String? _rootType;
  final Set<String> _collapsedGroups = <String>{};
  final Set<String> _loadedChildGroups = <String>{};
  final Set<String> _loadingChildGroups = <String>{};
  int _treeGeneration = 0;
  int _balanceRequestGeneration = 0;
  String? _balancesCompany;
  Map<String, core.Map<String, dynamic>> _accountBalances = {};
  bool _loadingBalances = false;
  String? _balanceError;
  int offset = 0;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.companies.isNotEmpty) {
      company = widget.companies.first.name;
      load();
    }
  }

  @override
  void dispose() { search.dispose(); super.dispose(); }

  Future<void> load({bool more = false}) async {
    if (company == null || loading || loadingMore || (more && !hasMore)) return;
    setState(() {
      if (more) {
        loadingMore = true;
      } else {
        loading = true;
        error = null;
        _treeGeneration++;
        _loadedChildGroups.clear();
        _loadingChildGroups.clear();
        _collapsedGroups.clear();
      }
    });
    try {
      final page = await widget.api.fetchAccountingAccounts(
        company: company!, search: search.text, start: more ? offset : 0,
        rootType: _rootType, includeDisabled: includeDisabled,
      );
      if (!mounted) return;
      setState(() {
        if (more) { rows.addAll(page); } else { rows = page; }
        offset = rows.length;
        hasMore = page.length == 200;
      });
      if (!more && _balancesCompany != company && !_loadingBalances) {
        unawaited(_loadAccountBalances(company!));
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() { loading = false; loadingMore = false; });
    }
  }

  Future<void> _loadAccountBalances(String selectedCompany) async {
    final generation = ++_balanceRequestGeneration;
    setState(() {
      _loadingBalances = true;
      _balanceError = null;
    });
    try {
      final balanceRows = await widget.api.fetchChartOfAccountsBalances(company: selectedCompany);
      if (!mounted || generation != _balanceRequestGeneration || company != selectedCompany) return;
      setState(() {
        _accountBalances = {
          for (final row in balanceRows)
            if (row['value']?.toString().isNotEmpty == true)
              row['value'].toString(): row,
        };
        _balancesCompany = selectedCompany;
      });
    } catch (e) {
      if (!mounted || generation != _balanceRequestGeneration || company != selectedCompany) return;
      setState(() {
        _accountBalances = {};
        _balancesCompany = selectedCompany;
        _balanceError = e.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted && generation == _balanceRequestGeneration) {
        setState(() => _loadingBalances = false);
      }
    }
  }

  String? _balanceLabel(core.Map<String, dynamic> row) {
    final name = row['name']?.toString() ?? '';
    final balance = _accountBalances[name];
    if (balance == null) return null;
    double number(dynamic value) => double.tryParse(value?.toString() ?? '') ?? 0;
    String formatted(double value, String currency) {
      final direction = value.abs() < 0.0000001 ? 'متوازن' : value > 0 ? 'مدين' : 'دائن';
      final amount = value.abs().toStringAsFixed(2);
      return currency.isEmpty ? '$amount $direction' : '$amount $currency $direction';
    }
    final companyCurrency = balance['company_currency']?.toString() ?? '';
    final companyBalance = number(balance['balance']);
    final isGroup = row['is_group'] == 1 || row['is_group'] == true;
    final accountCurrency = balance['account_currency']?.toString() ?? '';
    if (!isGroup && accountCurrency.isNotEmpty &&
        companyCurrency.isNotEmpty && accountCurrency != companyCurrency) {
      final accountBalance = number(balance['balance_in_account_currency']);
      return '${formatted(accountBalance, accountCurrency)} / ${formatted(companyBalance, companyCurrency)}';
    }
    return formatted(companyBalance, companyCurrency);
  }

  void _invalidateAccountBalances() {
    _balanceRequestGeneration++;
    _balancesCompany = null;
    _accountBalances = {};
    _loadingBalances = false;
    _balanceError = null;
  }

  Future<core.Map<String, dynamic>?> _chooseAccountParent({String? current}) async {
    final query = TextEditingController();
    final selected = await showModalBottomSheet<core.Map<String, dynamic>>(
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
            final page = await widget.api.fetchAccountingAccounts(
              company: company!,
              search: query.text,
              start: more ? offset : 0,
            );
            if (!sheetContext.mounted) return;
            refresh(() {
              final eligible = page.where((account) =>
                (account['is_group'] == 1 || account['is_group'] == true) &&
                account['disabled'] != 1 && account['disabled'] != true &&
                account['name']?.toString() != current
              ).toList(growable: false);
              if (more) {
                final known = results.map((account) => account['name']).toSet();
                results.addAll(eligible.where((account) => !known.contains(account['name'])));
              } else {
                results = eligible;
              }
              offset = more ? offset + page.length : page.length;
              hasMore = page.length == 200;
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
                Text('اختيار الحساب الأب التجميعي', style: Theme.of(context).textTheme.titleLarge),
                TextField(
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) { refresh(() { results = []; offset = 0; hasMore = false; }); load(refresh); },
                  decoration: InputDecoration(
                    labelText: 'ابحث باسم الحساب أو رقمه',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      onPressed: loading ? null : () { refresh(() { results = []; offset = 0; hasMore = false; }); load(refresh); },
                      icon: const Icon(Icons.search),
                    ),
                  ),
                ),
                if (loading) const LinearProgressIndicator(),
                if (loadError != null) ListTile(title: const Text('تعذر تحميل الحسابات'), subtitle: Text(loadError!)),
                Expanded(
                  child: results.isEmpty && !loading
                    ? const Center(child: Text('لا توجد حسابات تجميعية مطابقة'))
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final account = results[index];
                          final id = account['name']?.toString() ?? '';
                          return ListTile(
                            leading: const Icon(Icons.account_tree_outlined),
                            title: Text(account['account_name']?.toString() ?? id),
                            subtitle: Text([id, account['root_type'], account['account_currency']].where((v) => v != null && v.toString().isNotEmpty).join(' • ')),
                            onTap: id.isEmpty ? null : () => Navigator.pop(sheetContext, account),
                          );
                        },
                      ),
                ),
                if (hasMore) OutlinedButton.icon(
                  onPressed: loading ? null : () => load(refresh, more: true),
                  icon: const Icon(Icons.expand_more),
                  label: const Text('تحميل حسابات إضافية'),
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

  Future<String?> _chooseAccountCurrency({String? current}) async {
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
            final page = await widget.api.fetchMasterDataRows(
              doctype: 'Currency',
              search: query.text,
              start: more ? offset : 0,
            );
            if (!sheetContext.mounted) return;
            refresh(() {
              final eligible = page.where((currency) =>
                currency['enabled'] != 0 && currency['enabled'] != false
              ).toList(growable: false);
              if (more) {
                final known = results.map((currency) => currency['name']).toSet();
                results.addAll(eligible.where((currency) => !known.contains(currency['name'])));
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
                Text('اختيار عملة الحساب', style: Theme.of(context).textTheme.titleLarge),
                TextField(
                  controller: query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) { refresh(() { results = []; offset = 0; hasMore = false; }); load(refresh); },
                  decoration: const InputDecoration(labelText: 'ابحث برمز العملة أو اسمها', prefixIcon: Icon(Icons.search)),
                ),
                if (loading) const LinearProgressIndicator(),
                if (loadError != null) ListTile(title: const Text('تعذر تحميل العملات'), subtitle: Text(loadError!)),
                Expanded(
                  child: results.isEmpty && !loading
                    ? const Center(child: Text('لا توجد عملات مفعّلة مطابقة'))
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final currency = results[index];
                          final id = currency['name']?.toString() ?? '';
                          return ListTile(
                            leading: const Icon(Icons.currency_exchange),
                            title: Text(currency['currency_name']?.toString() ?? id),
                            subtitle: Text(id),
                            trailing: id == current ? const Icon(Icons.check_circle_outline) : null,
                            onTap: id.isEmpty ? null : () => Navigator.pop(sheetContext, id),
                          );
                        },
                      ),
                ),
                if (hasMore) OutlinedButton.icon(
                  onPressed: loading ? null : () => load(refresh, more: true),
                  icon: const Icon(Icons.expand_more),
                  label: const Text('تحميل عملات إضافية'),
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

  Future<void> showAccountEditor({core.Map<String, dynamic>? row}) async {
    final isEdit = row != null;
    final name = TextEditingController(text: row?['account_name']?.toString() ?? '');
    final parent = TextEditingController(text: row?['parent_account']?.toString() ?? '');
    final currency = TextEditingController(text: row?['account_currency']?.toString() ?? '');
    final accountType = TextEditingController(text: row?['account_type']?.toString() ?? '');
    final rootType = row?['root_type']?.toString() ?? '';
    var isGroup = row?['is_group'] == 1 || row?['is_group'] == true;
    var saving = false;
    final accountTypeValues = <String>{
      for (final account in rows)
        if (account['account_type']?.toString().trim().isNotEmpty == true)
          account['account_type'].toString().trim(),
    };
    try {
      final meta = await widget.api.fetchDocTypeMeta('Account');
      final accountTypeField = (meta['fields'] as List? ?? const [])
          .whereType<core.Map<String, dynamic>>()
          .where((field) => field['fieldname'] == 'account_type')
          .toList();
      if (accountTypeField.isNotEmpty) {
        accountTypeValues.addAll(
          (accountTypeField.first['options']?.toString() ?? '')
              .split('\n')
              .map((value) => value.trim())
              .where((value) => value.isNotEmpty),
        );
      }
    } catch (_) {
      // Existing Account records remain a safe fallback if metadata is unavailable.
    }
    if (accountType.text.trim().isNotEmpty) accountTypeValues.add(accountType.text.trim());
    final accountTypeOptions = accountTypeValues.toList()..sort();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: Text(isEdit ? 'تعديل الحساب' : 'إضافة حساب جديد'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'اسم الحساب *')),
              TextFormField(
                controller: parent,
                readOnly: true,
                enabled: !isEdit && !saving,
                onTap: isEdit || saving ? null : () async {
                  final selected = await _chooseAccountParent(current: row?['name']?.toString());
                  if (selected != null) {
                    refresh(() {
                      parent.text = selected['name']?.toString() ?? '';
                      final inheritedCurrency = selected['account_currency']?.toString() ?? '';
                      if (inheritedCurrency.isNotEmpty) currency.text = inheritedCurrency;
                    });
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'الحساب الأب التجميعي *',
                  hintText: 'ابحث واختر من حسابات الشركة',
                  suffixIcon: Icon(Icons.search),
                ),
                validator: (value) => value == null || value.trim().isEmpty ? 'اختر الحساب الأب من دليل الحسابات' : null,
              ),
              if (isEdit)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('التصنيف الرئيسي'),
                  subtitle: Text(rootType.isEmpty ? 'يحدده ERPNext' : rootType),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('سيُورث التصنيف الرئيسي ونوع التقرير تلقائياً من الحساب الأب في ERPNext.'),
                ),
              TextFormField(
                controller: currency,
                readOnly: true,
                enabled: !isEdit && !saving,
                onTap: isEdit || saving ? null : () async {
                  final selected = await _chooseAccountCurrency(current: currency.text);
                  if (selected != null) refresh(() => currency.text = selected);
                },
                decoration: const InputDecoration(
                  labelText: 'عملة الحساب *',
                  hintText: 'اختر العملة من ERPNext',
                  suffixIcon: Icon(Icons.search),
                ),
                validator: (value) => value == null || value.trim().isEmpty ? 'اختر عملة الحساب' : null,
              ),
              DropdownButtonFormField<String>(
                initialValue: accountType.text.isEmpty ? '' : accountType.text,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'نوع الحساب (اختياري)'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('بدون نوع حساب')),
                  ...accountTypeOptions.map((value) => DropdownMenuItem(value: value, child: Text(value))),
                ],
                onChanged: saving ? null : (value) => refresh(() => accountType.text = value ?? ''),
              ),
              if (!isEdit) CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: isGroup,
                title: const Text('حساب تجميعي'),
                onChanged: (v) => refresh(() => isGroup = v ?? false),
              ),
              if (isEdit) const Align(
                alignment: Alignment.centerRight,
                child: Text('يمكن تعديل الاسم ونوع الحساب فقط؛ تبقى هوية الحساب وتصنيفه ثابتين.',
                  style: TextStyle(fontSize: 12)),
              ),
            ],
          )),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء')),
            FilledButton(
              onPressed: saving ? null : () async {
                refresh(() => saving = true);
                try {
                  await widget.api.saveAccountingAccount(
                    name: row?['name']?.toString(),
                    accountName: name.text,
                    company: company!,
                    parentAccount: parent.text,
                    accountCurrency: currency.text,
                    isGroup: isGroup,
                    accountType: accountType.text,
                    disabled: row?['disabled'] == 1 || row?['disabled'] == true,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (e) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                    );
                    refresh(() => saving = false);
                  }
                }
              },
              child: Text(saving ? 'جارٍ الحفظ...' : 'حفظ'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    parent.dispose();
    currency.dispose();
    accountType.dispose();
    if (result == true && mounted) {
      _invalidateAccountBalances();
      await load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(isEdit ? 'تم تحديث الحساب.' : 'تم إنشاء الحساب.')),
        );
      }
    }
  }

  List<core.Map<String, dynamic>> get _visibleAccounts {
    final byName = <String, core.Map<String, dynamic>>{
      for (final row in rows)
        if (row['name']?.toString().isNotEmpty == true)
          row['name'].toString(): row,
    };
    return rows.where((row) {
      var parent = row['parent_account']?.toString() ?? '';
      final visited = <String>{};
      while (parent.isNotEmpty && visited.add(parent)) {
        if (_collapsedGroups.contains(parent)) return false;
        parent = byName[parent]?['parent_account']?.toString() ?? '';
      }
      return true;
    }).toList(growable: false);
  }

  Future<void> _toggleGroup(String name) async {
    if (_loadingChildGroups.contains(name)) return;
    if (!_loadedChildGroups.contains(name)) {
      final generation = _treeGeneration;
      setState(() => _loadingChildGroups.add(name));
      try {
        final children = <core.Map<String, dynamic>>[];
        var start = 0;
        while (true) {
          final page = await widget.api.fetchAccountingAccounts(
            company: company!,
            search: search.text,
            start: start,
            rootType: _rootType,
            includeDisabled: includeDisabled,
            parentAccount: name,
          );
          children.addAll(page);
          if (page.length < 200) break;
          start += page.length;
        }
        if (!mounted || generation != _treeGeneration) return;
        setState(() {
          final byName = <String, core.Map<String, dynamic>>{
            for (final row in rows)
              if (row['name']?.toString().isNotEmpty == true) row['name'].toString(): row,
          };
          for (final child in children) {
            final key = child['name']?.toString() ?? '';
            if (key.isNotEmpty) byName[key] = child;
          }
          rows = byName.values.toList()
            ..sort((left, right) {
              final leftOrder = (left['lft'] as num?)?.toInt() ?? 0;
              final rightOrder = (right['lft'] as num?)?.toInt() ?? 0;
              final order = leftOrder.compareTo(rightOrder);
              return order != 0 ? order : (left['name']?.toString() ?? '').compareTo(right['name']?.toString() ?? '');
            });
          offset = rows.length;
          _loadedChildGroups.add(name);
        });
      } catch (e) {
        if (mounted && generation == _treeGeneration) {
          setState(() => error = 'تعذر تحميل الحسابات الفرعية لـ $name: ${e.toString().replaceFirst('Exception: ', '')}');
        }
      } finally {
        if (mounted && generation == _treeGeneration) {
          setState(() => _loadingChildGroups.remove(name));
        }
      }
      return;
    }
    setState(() {
      if (!_collapsedGroups.add(name)) _collapsedGroups.remove(name);
    });
  }

  int _accountDepth(core.Map<String, dynamic> row) {
    final byName = <String, core.Map<String, dynamic>>{
      for (final item in rows)
        if (item['name']?.toString().isNotEmpty == true)
          item['name'].toString(): item,
    };
    var parent = row['parent_account']?.toString() ?? '';
    var depth = 0;
    final visited = <String>{row['name']?.toString() ?? ''};
    while (parent.isNotEmpty && depth < 12 && visited.add(parent)) {
      final parentRow = byName[parent];
      if (parentRow == null) break;
      depth++;
      parent = parentRow['parent_account']?.toString() ?? '';
    }
    return depth;
  }

  Future<void> _updateAccountNameAndNumber(core.Map<String, dynamic> row) async {
    final accountId = row['name']?.toString().trim() ?? '';
    if (accountId.isEmpty) return;
    final accountName = TextEditingController(text: row['account_name']?.toString() ?? '');
    final accountNumber = TextEditingController(text: row['account_number']?.toString() ?? '');
    var saving = false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, refresh) => AlertDialog(
          title: const Text('تحديث اسم الحساب أو رقمه'),
          content: SingleChildScrollView(child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: accountName,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'اسم الحساب *'),
              ),
              TextField(
                controller: accountNumber,
                enabled: !saving,
                decoration: const InputDecoration(labelText: 'رقم الحساب'),
              ),
              const SizedBox(height: 8),
              const Text(
                'سيستخدم التطبيق عملية ERPNext الرسمية لتحديث الاسم والرقم وإعادة بناء رمز الحساب مع الحفاظ على ارتباطاته.',
                style: TextStyle(fontSize: 12),
              ),
            ],
          )),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: saving ? null : () async {
                if (accountName.text.trim().isEmpty) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(content: Text('اسم الحساب مطلوب.')),
                  );
                  return;
                }
                refresh(() => saving = true);
                try {
                  await widget.api.updateAccountingAccountNameAndNumber(
                    name: accountId,
                    accountName: accountName.text,
                    accountNumber: accountNumber.text,
                  );
                  if (dialogContext.mounted) Navigator.pop(dialogContext, true);
                } catch (error) {
                  if (dialogContext.mounted) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(content: Text(error.toString().replaceFirst('Exception: ', ''))),
                    );
                    refresh(() => saving = false);
                  }
                }
              },
              child: Text(saving ? 'جارٍ التحديث...' : 'تحديث'),
            ),
          ],
        ),
      ),
    );
    accountName.dispose();
    accountNumber.dispose();
    if (saved == true && mounted) {
      _invalidateAccountBalances();
      await load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحديث اسم الحساب أو رقمه من خلال ERPNext.')),
        );
      }
    }
  }

  void showDetails(core.Map<String, dynamic> row) {
    showModalBottomSheet<void>(
      context: context, showDragHandle: true, useSafeArea: true,
      builder: (sheetContext) => Padding(
        padding: const EdgeInsets.all(20),
        child: ListView(shrinkWrap: true, children: [
          Text(row['account_name']?.toString() ?? row['name']?.toString() ?? 'الحساب',
            style: Theme.of(context).textTheme.titleLarge),
          ListTile(title: const Text('رمز الحساب'), subtitle: Text(row['name']?.toString() ?? '—')),
          ListTile(title: const Text('نوع الحساب'), subtitle: Text(row['account_type']?.toString() ?? '—')),
          ListTile(title: const Text('التصنيف الرئيسي'), subtitle: Text(row['root_type']?.toString() ?? '—')),
          ListTile(title: const Text('الحساب الأب'), subtitle: Text(row['parent_account']?.toString() ?? '—')),
          ListTile(title: const Text('العملة'), subtitle: Text(row['account_currency']?.toString() ?? '—')),
          ListTile(title: const Text('الشركة'), subtitle: Text(row['company']?.toString() ?? '—')),
          ListTile(title: const Text('النوع'), subtitle: Text((row['is_group'] == 1 || row['is_group'] == true) ? 'حساب تجميعي' : 'حساب حركة')),
          OutlinedButton.icon(
            onPressed: () {
              final accountName = row['name']?.toString() ?? '';
              Navigator.pop(sheetContext);
              if (accountName.isEmpty) return;
              Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => ErpDocTypeWorkspacePage(
                  api: widget.api,
                  definition: const ErpDocTypeDefinition(
                    'المحاسبة', 'الحسابات', 'Account', Icons.account_balance_outlined,
                  ),
                  initialDocumentName: accountName,
                ),
              ));
            },
            icon: const Icon(Icons.tune_outlined),
            label: const Text('فتح نموذج الحساب الكامل'),
          ),
          if (row['parent_account']?.toString().trim().isNotEmpty == true)
            OutlinedButton.icon(
              onPressed: () {
                Navigator.pop(sheetContext);
                _updateAccountNameAndNumber(row);
              },
              icon: const Icon(Icons.drive_file_rename_outline),
              label: const Text('تحديث اسم/رقم الحساب'),
            ),
          if (!(row['is_group'] == 1 || row['is_group'] == true))
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(sheetContext);
                showAccountEditor(row: row);
              },
              icon: const Icon(Icons.edit_outlined),
              label: const Text('تعديل الحساب'),
            ),
          if (!(row['is_group'] == 1 || row['is_group'] == true))
            OutlinedButton.icon(
              onPressed: () {
                final accountName = row['name']?.toString() ?? '';
                final selectedCompany = company;
                Navigator.pop(sheetContext);
                if (accountName.isEmpty || selectedCompany == null || selectedCompany.isEmpty) return;
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => WorkspaceReportPage(
                    api: widget.api,
                    companies: widget.companies,
                    reportName: 'General Ledger',
                    initialFilters: {
                      'company': selectedCompany,
                      'account': [accountName],
                    },
                  ),
                ));
              },
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('عرض دفتر الأستاذ لهذا الحساب'),
            ),
          if (!(row['is_group'] == 1 || row['is_group'] == true))
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(sheetContext);
                final currentlyDisabled = row['disabled'] == 1 || row['disabled'] == true;
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: Text(currentlyDisabled ? 'تفعيل الحساب' : 'تعطيل الحساب'),
                    content: Text(currentlyDisabled
                        ? 'سيُطلب من ERPNext إعادة تفعيل الحساب ${row['name']}.'
                        : 'سيُطلب من ERPNext تعطيل الحساب ${row['name']}. قد يرفض ERPNext ذلك إذا كانت هناك قيود أو ارتباطات تمنع التعطيل.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(dialogContext, false),
                        child: const Text('رجوع')),
                      FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
                        child: const Text('تأكيد')),
                    ],
                  ),
                );
                if (confirmed != true || !mounted) return;
                try {
                  await widget.api.saveAccountingAccount(
                    name: row['name']?.toString(),
                    company: company!,
                    accountName: row['account_name']?.toString() ?? row['name']?.toString() ?? '',
                    parentAccount: row['parent_account']?.toString() ?? '',
                    isGroup: false,
                    accountType: row['account_type']?.toString() ?? '',
                    accountCurrency: row['account_currency']?.toString() ?? '',
                    disabled: !currentlyDisabled,
                  );
                  _invalidateAccountBalances();
                  await load();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(currentlyDisabled ? 'تم تفعيل الحساب.' : 'تم تعطيل الحساب.')),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
                    );
                  }
                }
              },
              icon: Icon((row['disabled'] == 1 || row['disabled'] == true)
                  ? Icons.check_circle_outline : Icons.block_outlined),
              label: Text((row['disabled'] == 1 || row['disabled'] == true)
                  ? 'تفعيل الحساب' : 'تعطيل الحساب'),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('دليل الحسابات'), actions: [
      IconButton(tooltip: 'فتح قائمة الجوال', onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WorkspaceNativeDestinationPage(api: widget.api, title: 'Account', linkType: 'DocTypeList', target: 'Account'))), icon: const Icon(Icons.arrow_forward)),
      IconButton(onPressed: loading ? null : () {
         _invalidateAccountBalances();
         load();
       }, icon: const Icon(Icons.refresh)),
      IconButton(onPressed: company == null || loading || loadingMore ? null : () => showAccountEditor(),
        tooltip: 'إضافة حساب', icon: const Icon(Icons.add)),
    ]),
    body: Column(children: [
      Padding(padding: const EdgeInsets.all(12), child: DropdownButtonFormField<String>(
        initialValue: company,
        decoration: const InputDecoration(labelText: 'الشركة'),
        items: widget.companies.map((c) => DropdownMenuItem(value: c.name, child: Text(c.name))).toList(),
        onChanged: loading || loadingMore ? null : (v) {
          setState(() { company = v; rows = []; offset = 0; hasMore = false; error = null; });
          _invalidateAccountBalances();
          load();
        },
      )),
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: TextField(
        controller: search, enabled: !loading && !loadingMore, textInputAction: TextInputAction.search,
        onSubmitted: (_) { setState(() { rows = []; offset = 0; hasMore = false; }); load(); },
        decoration: InputDecoration(
          labelText: 'بحث باسم الحساب أو رمزه أو نوعه',
          prefixIcon: const Icon(Icons.search),
          suffixIcon: IconButton(onPressed: loading || loadingMore ? null : () { setState(() { rows = []; offset = 0; hasMore = false; }); load(); }, icon: const Icon(Icons.arrow_forward)),
        ),
      )),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: DropdownButtonFormField<String?>(
          initialValue: _rootType,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'التصنيف الرئيسي'),
          items: const [
            DropdownMenuItem<String?>(value: null, child: Text('كل التصنيفات')),
            DropdownMenuItem<String?>(value: 'Asset', child: Text('الأصول')),
            DropdownMenuItem<String?>(value: 'Liability', child: Text('الالتزامات')),
            DropdownMenuItem<String?>(value: 'Equity', child: Text('حقوق الملكية')),
            DropdownMenuItem<String?>(value: 'Income', child: Text('الإيرادات')),
            DropdownMenuItem<String?>(value: 'Expense', child: Text('المصروفات')),
          ],
          onChanged: loading || loadingMore ? null : (value) {
            setState(() { _rootType = value; rows = []; offset = 0; hasMore = false; });
            load();
          },
        ),
      ),
      SwitchListTile(
        dense: true,
        title: const Text('عرض الحسابات المعطلة'),
        value: includeDisabled,
        onChanged: loading || loadingMore ? null : (value) {
          setState(() { includeDisabled = value; rows = []; offset = 0; hasMore = false; });
          load();
        },
      ),
      if (loading) const LinearProgressIndicator(),
      if (error != null) ListTile(
        leading: const Icon(Icons.error_outline),
        title: const Text('تعذر تحميل دليل الحسابات'),
        subtitle: Text(error!),
        trailing: IconButton(onPressed: loading ? null : () => load(), icon: const Icon(Icons.refresh)),
      ),
      if (_loadingBalances) const LinearProgressIndicator(),
       if (_balanceError != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Card(
            color: Theme.of(context).colorScheme.errorContainer,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.info_outline),
              title: const Text('تعذر تحميل أرصدة الحسابات'),
              subtitle: Text(_balanceError!),
              trailing: IconButton(
                tooltip: 'إعادة تحميل الأرصدة',
                onPressed: loading || _loadingBalances || company == null
                    ? null : () => _loadAccountBalances(company!),
                icon: const Icon(Icons.refresh),
              ),
            ),
          ),
        ),
      Expanded(child: rows.isEmpty && !loading
        ? Center(child: Text(company == null ? 'لا توجد شركة متاحة للمستخدم.' : 'لا توجد حسابات ظاهرة أو لا تتوفر صلاحية القراءة.'))
        : ListView.separated(
          itemCount: _visibleAccounts.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, index) {
            final row = _visibleAccounts[index];
            final isGroup = row['is_group'] == 1 || row['is_group'] == true;
            final accountName = row['name']?.toString() ?? '';
            final isCollapsed = _collapsedGroups.contains(accountName);
            final balanceText = _balanceLabel(row);
            return Padding(
              padding: EdgeInsetsDirectional.only(start: _accountDepth(row) * 16.0),
              child: ListTile(
                leading: Icon(isGroup ? Icons.account_tree_outlined : Icons.account_balance_wallet_outlined),
                title: Text(row['account_name']?.toString() ?? row['name']?.toString() ?? ''),
                isThreeLine: balanceText != null,
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text([
                      row['name']?.toString() ?? '',
                      row['account_type']?.toString() ?? row['root_type']?.toString() ?? '',
                      row['parent_account']?.toString() ?? '',
                    ].where((v) => v.isNotEmpty).join(' • ')),
                    if (balanceText != null)
                      Text(
                        'الرصيد: $balanceText',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.secondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(row['account_currency']?.toString() ?? ''),
                    if (row['disabled'] == 1 || row['disabled'] == true)
                      const Text('معطل', style: TextStyle(fontSize: 11, color: Colors.red)),
                  ]),
                  if (isGroup)
                    IconButton(
                      tooltip: isCollapsed ? 'توسيع المجموعة' : 'طي المجموعة',
                      visualDensity: VisualDensity.compact,
                      onPressed: accountName.isEmpty ? null : () => _toggleGroup(accountName),
                      icon: _loadingChildGroups.contains(accountName)
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : Icon(isCollapsed ? Icons.chevron_right : Icons.expand_more),
                    ),
                ]),
                onTap: () => showDetails(row),
              ),
            );
          },
        ),
      ),
      if (hasMore || loadingMore) Padding(padding: const EdgeInsets.all(12), child: OutlinedButton(
        onPressed: loadingMore ? null : () => load(more: true),
        child: Text(loadingMore ? 'جارٍ التحميل...' : 'تحميل المزيد'),
      )),
    ]),
  );
}
