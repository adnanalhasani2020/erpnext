import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:erpnext_mobile/api/frappe_api.dart';

void main() {
  test('fetchWorkspaceDirectory uses the permission-filtered v16 Desk workspace list', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requestedPaths = <String>[];
    final serverTask = () async {
      await for (final request in server) {
        requestedPaths.add(request.uri.path);
        if (request.uri.path == '/api/method/frappe.sessions.get') {
          request.response.write(jsonEncode({
            'message': {
              'workspace_pages': {
                'pages': [
                  {'name': 'Selling', 'title': 'Selling', 'module': 'Selling'},
                ],
              },
              'module_sidebars': {
                'Selling': {
                  'name': 'Selling',
                  'module': 'Selling',
                  'items': [
                    {'type': 'Section Break', 'label': 'Reports'},
                    {'type': 'Link', 'link_type': 'report', 'link_to': 'Sales Person-wise Transaction Summary'},
                  ],
                },
              },
            },
          }));
        } else if (request.uri.path == '/api/resource/Workspace/Selling') {
          request.response.write(jsonEncode({
            'data': {
              'doctype': 'Workspace',
              'name': 'Selling',
              'title': 'Selling',
              'links': [
                {'type': 'Card Break', 'label': 'Orders'},
                {'type': 'Link', 'link_type': 'DocType', 'link_to': 'Sales Order'},
              ],
              'shortcuts': [
                {'type': 'DocType', 'link_to': 'Sales Invoice', 'label': 'Invoices'},
              ],
            },
          }));
        } else {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'Not found'}));
        }
        await request.response.close();
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    try {
      final workspaces = await api.fetchWorkspaceDirectory();
      expect(workspaces, hasLength(1));
      expect(workspaces.single['name'], 'Selling');
      expect(workspaces.single['links'], isA<List>());
      expect(workspaces.single['shortcuts'], isA<List>());
      expect(workspaces.single['sidebar_items'], isA<List>());
      expect(workspaces.single['sidebar_items'].last['link_to'],
          'Sales Person-wise Transaction Summary');
      expect(requestedPaths, [
        '/api/method/frappe.desk.desktop.get_workspace_sidebar_items',
        '/api/method/frappe.sessions.get',
        '/api/resource/Workspace/Selling',
      ]);
      expect(requestedPaths, isNot(contains('/api/resource/Workspace')));
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });

  test('fetchWorkspaceDirectory falls back to the v15 Desk workspace method', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requestedPaths = <String>[];
    final serverTask = () async {
      await for (final request in server) {
        requestedPaths.add(request.uri.path);
        if (request.uri.path == '/api/method/frappe.desk.desktop.get_workspace_sidebar_items') {
          request.response.write(jsonEncode({
            'message': {
              'pages': [
                {
                  'name': 'Stock',
                  'title': 'Stock',
                  'sidebar_items': [
                    {'type': 'Link', 'link_type': 'Report', 'link_to': 'Stock Ledger'},
                  ],
                },
              ],
            },
          }));
        } else {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'Not found'}));
        }
        await request.response.close();
      }
    }();

    final api = FrappeApi();
    api.configure('http://127.0.0.1:${server.port}');
    try {
      final workspaces = await api.fetchWorkspaceDirectory();
      expect(workspaces, hasLength(1));
      expect(workspaces.single['name'], 'Stock');
      expect(workspaces.single['sidebar_items'].single['link_to'], 'Stock Ledger');
      expect(requestedPaths, [
        '/api/method/frappe.desk.desktop.get_workspace_sidebar_items',
        '/api/resource/Workspace/Stock',
      ]);
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });
  test('fetchWorkspaceDirectory keeps workspace-specific sidebar ahead of module fallback', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final serverTask = () async {
      await for (final request in server) {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/method/frappe.desk.desktop.get_workspace_sidebar_items') {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'Not found'}));
        } else if (request.uri.path == '/api/method/frappe.sessions.get') {
          request.response.write(jsonEncode({
            'message': {
              'workspace_pages': {
                'pages': [
                  {'name': 'Selling', 'title': 'Selling', 'module': 'Selling'},
                  {'name': 'Financial Reports', 'title': 'Financial Reports', 'module': 'Accounts'},
                ],
              },
              'module_sidebars': {
                'Selling': {
                  'name': 'Selling',
                  'module': 'Selling',
                  'items': [
                    {'type': 'Link', 'link_type': 'report', 'link_to': 'Sales Person-wise Transaction Summary'},
                  ],
                },
                'Accounts': {
                  'name': 'Accounts',
                  'module': 'Accounts',
                  'items': [
                    {'type': 'Link', 'link_type': 'report', 'link_to': 'Module-level Accounts Report'},
                  ],
                },
              },
            },
          }));
        } else if (request.uri.path == '/api/resource/Workspace/Selling') {
          request.response.write(jsonEncode({
            'data': {'doctype': 'Workspace', 'name': 'Selling', 'title': 'Selling', 'module': 'Selling', 'links': []},
          }));
        } else if (request.uri.path == '/api/resource/Workspace/Financial%20Reports') {
          request.response.write(jsonEncode({
            'data': {
              'doctype': 'Workspace',
              'name': 'Financial Reports',
              'title': 'Financial Reports',
              'module': 'Accounts',
              'links': [],
              'sidebar_items': [
                {'type': 'Link', 'link_type': 'Report', 'link_to': 'Accounts Receivable'},
              ],
            },
          }));
        } else {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'Not found'}));
        }
        await request.response.close();
      }
    }();

    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final workspaces = await api.fetchWorkspaceDirectory();
      final selling = workspaces.firstWhere((row) => row['name'] == 'Selling');
      final financial = workspaces.firstWhere((row) => row['name'] == 'Financial Reports');
      expect(selling['sidebar_items'].single['link_to'],
          'Sales Person-wise Transaction Summary');
      expect(financial['sidebar_items'].single['link_to'], 'Accounts Receivable');
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });

  test('fetchWorkspaceQuickListRows applies interactive search with the saved Workspace filters', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requestedSearch = <String>[];
    final requestedBaseFilters = <String>[];
    final serverTask = () async {
      await for (final request in server) {
        request.response.headers.contentType = ContentType.json;
        if (request.uri.path == '/api/method/frappe.desk.form.load.getdoctype') {
          request.response.write(jsonEncode({
            'message': {
              'docs': [{
                'doctype': 'DocType',
                'name': 'Sales Order',
                'title_field': 'customer_name',
                'fields': [
                  {'fieldname': 'customer_name', 'fieldtype': 'Link', 'options': 'Customer'},
                  {'fieldname': 'status', 'fieldtype': 'Select'},
                ],
              }],
            },
          }));
        } else if (request.uri.path == '/api/resource/Sales Order') {
          final rawOrFilters = request.uri.queryParameters['or_filters'];
          final rawFilters = request.uri.queryParameters['filters'];
          if (rawOrFilters != null) requestedSearch.add(rawOrFilters);
          if (rawFilters != null) requestedBaseFilters.add(rawFilters);
          request.response.write(jsonEncode({
            'data': [{
              'name': 'SO-0001',
              'customer_name': 'Acme Trading',
              'status': 'To Deliver',
              'modified': '2026-12-04 10:00:00',
            }],
          }));
        } else {
          request.response.statusCode = HttpStatus.notFound;
          request.response.write(jsonEncode({'message': 'Not found'}));
        }
        await request.response.close();
      }
    }();

    final api = FrappeApi()..configure('http://127.0.0.1:${server.port}');
    try {
      final rows = await api.fetchWorkspaceQuickListRows({
        'document_type': 'Sales Order',
        'label': 'الطلبات',
        'quick_list_filter': jsonEncode([
          ['Sales Order', 'status', '=', 'To Deliver'],
        ]),
      }, search: 'Acme');
      expect(rows, hasLength(1));
      expect(rows.single['name'], 'SO-0001');
      expect(rows.single['_mobile_title'], 'Acme Trading');
      expect(requestedSearch, hasLength(1));
      expect(requestedBaseFilters, hasLength(1));
      final baseFilters = jsonDecode(requestedBaseFilters.single) as List;
      expect(baseFilters, contains(['status', '=', 'To Deliver']));
      final searchFilters = jsonDecode(requestedSearch.single) as List;
      expect(searchFilters, contains(['name', 'like', '%Acme%']));
      expect(searchFilters, contains(['customer_name', 'like', '%Acme%']));
    } finally {
      api.dispose();
      await server.close(force: true);
      await serverTask;
    }
  });

}
