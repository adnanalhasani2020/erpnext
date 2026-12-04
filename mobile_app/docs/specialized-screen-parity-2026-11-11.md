# Specialized Flutter screen parity audit — 2026-11-12

Repository: `adnanalhasani2020/erpnext`  
Branch: `feature/flutter-doctype-activity-parity`  
Audit basis: Flutter source, Frappe API calls and ERPNext workspace/DocType source available in this repository. This is a code-level comparison, not a live-site certification.

## Status definitions

- **Strong functional coverage**: the mobile page implements the central workflow and uses ERPNext APIs for persistence/lifecycle, but it is not a pixel- or control-level copy of Desk.
- **Partial**: the page covers a subset of the corresponding web form/list/report responsibilities.
- **Requires live ERPNext/HRMS**: the source code cannot prove server permissions, custom fields, workflow transitions, report availability, GL effects or stock effects.

## Screen-by-screen comparison

| Mobile screen | Corresponding ERPNext Web responsibility | Implemented in Flutter source | Remaining parity work |
|---|---|---|---|
| Master Data | ERPNext master DocType lists/forms | Company-scoped searchable and paginated master-data records; allow-listed quick create/edit operations with server re-read and identity/company checks for supported doctypes; direct route from each supported record to its full metadata-driven ERPNext DocType form | Quick forms remain intentionally compact. Client-script behaviors, specialized actions, advanced selectors, attachments/activity, bulk import/export and unsupported fields still require per-master parity work. |
| Item Catalog | Item list, Item form and item details | Search and filters by group/brand/status; image; barcode scan; create/edit; barcode rows; stock/serial/batch flags; prices and warehouse Bin balances; XLSX import/export; full Item metadata-driven form opened from item details, including supported child tables, custom fields, attachments, comments and Version activity | JavaScript client scripts, script-only dependencies, and specialized variant/template actions are not emulated by the generic editor and need installed-site comparison. Import is row-by-row and not an atomic preview/rollback transaction. |
| Chart of Accounts | Chart of Accounts tree and Account form | Company-scoped list; server search; disabled filter; root-type filter; paginated NestedSet tree; first-expansion server loading of each group's direct children; expand/collapse; quick create/edit leaf accounts; full metadata-driven Account form from account details; ERPNext-native account name/number update; enable/disable; parent/company/currency validation; leaf-account General Ledger drill-down with company/account preselected | Group Account names and permitted fields remain editable through the full metadata-driven Account form; its searchable Parent Account Link filters to active group accounts in the same company, allows selecting a new parent and ERPNext performs the NestedSet validation/reorganization. Group/subtree moves still require live-site validation. Account balances load from ERPNext's native Chart of Accounts balance method only when Accounts Settings enables Show Balance in Chart of Accounts and the user can read GL Entry; balances display in account and company currency where they differ. JavaScript-only Account form behaviors and custom scripts remain subject to installed-site comparison. Ledger filters and results remain governed by ERPNext report metadata and permissions. |
| Journal Entries | Journal Entry list, form and document lifecycle | Draft create/edit; multiple account rows; company-scoped Account selection; posting date/remark; debit/credit balancing in company currency; foreign-currency exchange rates; company-scoped Cost Center and Project selectors; Bank Account selector constrained to the selected ledger account and company; Party Type options loaded from Party Type records and filtered by Account Type (including Employee exception for Receivable/Payable); permission-filtered Party and reference-document selectors with ERPNext's submitted-document, outstanding-invoice, matching-ledger-account/cost-center/party and unbilled-order filters; Journal Entry references use ERPNext's `get_against_jv` search query; draft save re-reads the selected reference and validates submitted status, invoice outstanding amount, matching receivable/payable ledger and selected party; Reference Due Date, Is Advance and per-row User Remark; submit; cancel; reversal draft; paginated history with status/date/voucher-type filters sourced from DocType metadata | The composer loads voucher types from installed metadata and now exposes Bank Entry cheque number/date, bill number/date, due date, opening flag, Mode of Payment and Pay To/Received From. More specialized parent-level fields (for example tax withholding, write-off, periodic-accounting and inter-company controls) and installed custom fields remain available through the generic metadata-driven Journal Entry DocType form in the accounting directory. Attachments and activity are available in that generic form; Account/party/dimension list filters, print/PDF and bulk actions remain incomplete. Live GL validation remains required. |
| Bank Reconciliation | Bank Reconciliation Tool, Bank Statement Import and Bank Reconciliation Statement | Company-scoped bank-account selection; CSV/XLS/XLSX/MT940 import through ERPNext; preview/warnings; paginated import-document history; native import status refresh; Data Import Log row outcomes and exceptions; paginated bank transactions; linked voucher candidates; partial/full allocation; closing-balance audit record; report account selection restricted to active leaf Bank or Cash accounts from the selected company; Include POS Transactions checkbox; direct permission-checked native Bank Transaction editor for correcting imported transaction fields; drill-down to Cheques and Deposits Incorrectly cleared with company/account/date prefilled | Saved matching sessions, every matching heuristic and full report/drill-down parity remain incomplete and require comparison against the installed ERPNext version and bank mappings. |
| Process Payment Reconciliation | Process Payment Reconciliation form, background queue and Process Payment Reconciliation Log | Dedicated screen with company, party-type and native job-status filters; party/account/date criteria with ERPNext party-account and advance-account defaults; server-validated draft creation/editing; native submit with explicit confirmation; start/resume with server-confirmed Running status, pause and cancel actions; server progress; execution log and allocation-level completion details; the log DocType also has a separate paginated history/detail screen | Requires Accounts Settings auto-reconciliation, scheduler and background workers. Job status can remain Queued when scheduler is inactive. Live permissions, queue behavior, large-volume performance and final GL effects require a configured ERPNext site. |
| Payment Reconciliation | Payment Reconciliation Tool | Customer/Supplier/Employee, company and receivable/payable account selection; invoice/payment date and amount-range filters; bank/cash account, default advance account, cost center, project, invoice-name and payment-name filters; selectable invoice/payment rows; ERPNext FIFO allocation preview; editable allocation amounts; server-calculated exchange differences; difference account and gain/loss posting date; explicit reconcile action | One party per run; invoice and payment fetch limits offer 50, 100, 250, 500 or no limit, with the selected values sent to ERPNext. Process Payment Reconciliation background batches remain a separate workflow. Party and advanced Link filters now use metadata-driven server-search pickers; dynamic accounting-dimension fields are discovered from ERPNext, searched against their linked DocTypes and selected from server results. Receivable/payable account choices remain company- and party-type-scoped. Selected invoice/payment totals are displayed separately by currency, and individual suggested allocations can be removed from the preview. The background Process Payment Reconciliation screen separately exposes the persistent job log and allocation-level progress. Server-side permissions, available balances and final GL effects require live-site validation. |
| Payroll | Payroll Entry and Salary Slip workflows in HRMS | Company-scoped Payroll Entry draft; setup validation; eligible employee fill; persisted employee selection; submit Payroll Entry; inspect generated slips; submit slips; create configured bank entry | Payroll configuration screens (Salary Structure, Salary Structure Assignment, Payroll Settings, salary components and employee eligibility) are not implemented as dedicated workflows. Requires a live, version-matched HRMS site and role-specific permissions before payroll can be certified. |
| Warehouse Hierarchy | Warehouse tree and Warehouse form | Search; company filter; pagination; first-expansion server loading of each group's direct children; NestedSet parent hierarchy; expand/collapse; multi-select; bulk enable/disable; safe bulk parent move; create/edit through Master Data | The hierarchy view remains focused on tree operations; the full metadata-driven Warehouse form is reachable from the master-data record action. Bulk delete remains intentionally avoided; client-script behavior and any site-specific warehouse actions still require live-site parity review. |
| Sales Analytics | ERPNext Sales Analytics Query Report | Opens through the native metadata-driven Workspace Report screen; report filters, result rows, summary values and supported chart data are sourced from ERPNext | JavaScript-defined report filters and unsupported chart types/advanced chart controls remain incomplete; the removed custom Sales Dashboard is not presented as an equivalent. |
| Sales Pricing | Item Price and Selling Pricing Rule lists/forms | Price-list selection; paginated Item Price; create/edit price; advanced Pricing Rule scopes, discount/rate/free-item modes, conditions and disable action | Web's complete Pricing Rule form and evaluation precedence must be checked against the installed version. Promotional Schemes are a separate mobile page; combined-rule simulations and full server pricing previews are not part of this screen. |
| Promotional Schemes | Promotional Scheme list/form | Dedicated mobile workflow exists for selling promotional schemes and their item/group/brand slabs | Full parity for every ERPNext promotional condition, stacking rule, dates, customer/territory conditions and server calculation remains unverified. |
| Sales Person | Sales Person DocType | Opens its own native metadata-driven list/form, including commission_rate and the other fields returned by the installed ERPNext metadata | The custom commission-only page was removed because it was not the full Sales Person web form. Invoice-level Sales Team allocation remains in the Sales Invoice workflow; commission reports remain separate ERPNext reports. |
| Sales Invoice Composer | Sales Invoice form and lifecycle | Draft create/edit, item rows, taxes/discounts and payment/party details supported by the dedicated composer; submit and return creation through ERPNext mapper; Sales Team allocation and serial/batch support are present in the project | Every Sales Invoice custom/standard field, payment schedule, dimensions, tax edge case, print/PDF, attachments/timeline and all web actions are not certified. Cancellation/return constraints must be tested against linked documents on a live site. |
| Sales Workflow | Quotation, Sales Order and Delivery Note lists/forms | Separate DocType-specific flows; draft creation/edit; submit/cancel; conversion through ERPNext mappers; delivery tracking and source-row constraints | Still a reduced mobile form compared with each full Desk form: advanced fields, custom fields, attachments/timeline, all workflow buttons, print/PDF, list filters and bulk actions require per-DocType verification. |
| HR Workflows | Employee, Attendance, Leave Application, Expense Claim and Salary Slip in HRMS | Standalone route support; employee create/edit/status; attendance draft create/correct/submit; leave application draft/submit; leave types; multi-line Expense Claim and payment; salary slip details; server workflow transitions | Not full HRMS module coverage: Employee Checkin, Shift Type/Assignment, Leave Allocation, Appraisal, Recruitment, Training, payroll configuration and other HRMS workspaces still use generic routes or are absent. Corrections to submitted records and HR-specific reports require dedicated workflows. |
| ERPNext Reports | Individual Query Reports | Each visible Workspace Report opens its own native metadata-driven filter/result screen; supported charts, summaries and exports use ERPNext's report response | Saved report variants, arbitrary JavaScript filters, advanced chart interactions and report-specific client scripts remain incomplete. The signed-in report hub was removed. |

## Changes made in this audit batch

1. Journal Entry history now loads in 50-row pages, offers draft/submitted/canceled status filters and exposes a load-more action instead of silently stopping at the first page.
2. Chart of Accounts exposes a server-side Root Type filter and lazy-loads each group's direct child accounts on expansion, retaining ERPNext NestedSet order rather than limiting expansion to the first loaded page.
3. The custom Sales Dashboard was subsequently removed because its client-side net-sales aggregation was not the ERPNext Sales Analytics Query Report. Sales Analytics now opens as its own native Query Report.
4. Payment Reconciliation now allows per-allocation amount edits before confirmation, exposes invoice/payment fetch limits (50/100/250/500 up to the API cap of 500), and has a widget test verifying the 500/500 request values and the edited amount passed to ERPNext.
5. Payroll Entry history now supports server-side name search and document-status filters (draft/submitted/cancelled) while preserving pagination.
6. Item Catalog Excel import now validates required columns, missing mandatory row data and duplicate item codes before any writes; it asks for confirmation and explains that matching item codes update existing Items.
7. The DocType directory routes Account, Journal Entry, Payment Reconciliation, Process Payment Reconciliation and its dedicated log history, Bank Transaction, Bank Statement Import, Warehouse, Item Price, Pricing Rule and Sales Invoice to their dedicated Flutter workflows where implemented. Sales Person now opens its own metadata-driven DocType screen instead of a partial commission-only page.
8. The mobile CI analyzer command now uses `--no-fatal-infos`: info diagnostics remain visible, while actual warnings and errors still fail the job. Flutter SDK Material imports remain on the supported `package:flutter/material.dart` path.
9. Payment Reconciliation now displays selected invoice/payment totals by currency and allows removing individual suggested allocations before confirmation.
10. A dedicated Process Payment Reconciliation screen now creates and submits native background jobs, supports start/resume/pause/cancel, and reads persistent job progress and allocation logs.
11. Bank Reconciliation now lists prior Bank Statement Import documents and reads native row-level Data Import Logs.
12. Payment Reconciliation discovers custom accounting-dimension Link fields from ERPNext metadata, displays them in the mobile filter set, validates values against their linked DocTypes and company filters, and forwards them to the native reconciliation method.

## Native Workspace Quick List search — 2026-12-04

Workspace Quick Lists retain their ERPNext-defined base filter and four-row summary, and now expose a native search field inside the same list. Search is sent through the authenticated Frappe resource API and matches the document name plus available title/status fields on the server; it does not replace or weaken the saved Workspace filter. Empty searches preserve the original Quick List behavior. A focused API test verifies both the saved filter and server-side search clauses.

## Payment Reconciliation follow-up — 2026-11-11

The mobile screen passes native Payment Reconciliation filters and discovered accounting-dimension fields to the virtual DocType, validates and provides server-search selection for dynamic dimension Link values, supports selected invoice/payment rows and per-currency totals, allows removing or editing FIFO allocation rows, recalculates exchange differences through ERPNext, and captures difference-account and gain/loss posting-date details. The app still caps fetched rows at 500; dynamic accounting-dimension values now have server search and selection, while other Link fields are still typed as ERPNext names rather than selected through searchable Link pickers. Background Process Payment Reconciliation jobs are now handled by a separate mobile workflow. No live ERPNext site was available for acceptance testing.

## Important boundaries

- A dedicated route is not proof of complete web parity. Each corresponding Desk list, form, report and workspace shortcut must be compared for fields, filters, actions, lifecycle, permissions and details.
- The app uses ERPNext APIs; no direct database writes are used for these workflows.
- No live ERPNext/HRMS site was available for this audit. Server-side permissions, customizations, workflows, tax calculations, GL entries, payroll and stock effects remain unverified.
- CI was triggered for this branch after the changes. The latest Flutter analyze/test/Android debug-build job had not completed at the time this document was authored; do not treat the build as passed until GitHub Actions reports success.

## Code organization update — 2026-11-12

The following UI responsibilities have been extracted from the former app-shell and combined workflow files into dedicated Dart files without changing their business logic or Frappe API calls:

- Login form → `login_page.dart`; authentication and guest-mode orchestration remain in `main.dart`.
- Home dashboard → `dashboard_page.dart`; data loading and navigation callbacks remain in the app shell.
- Customer ledger, supplier ledger and customer profile editor → separate sheet files.
- Purchase workflow and stock workflow → `purchase_workflow_page.dart` and `stock_workflow_page.dart`. The former `purchase_inventory_workflows.dart` remains as a compatibility export so existing imports continue to resolve.
- The app shell imports the purchase and stock pages independently.

This is a structural separation pass, not a claim that every business domain is now a fully independent route. The app shell still contains the legacy inventory, transaction and navigation composition; HR workflows and the financial-report hub also contain multiple responsibilities and remain candidates for further decomposition. The extracted code must pass the mobile Flutter analyzer, widget tests and Android debug build before this batch is considered validated.


## Code organization update — 2026-11-12 (continued)

- ERPNext Workspace discovery and directory rendering now live in `doctype_workspace_directory_page.dart`; the metadata-driven individual DocType list/form editor now lives in `doctype_workspace_editor_page.dart`; `doctype_workspace_page.dart` is a compatibility export. The latter re-exports the directory API to preserve existing imports and routes.
- Guest-mode sample reports now live in `guest_reports_page.dart`, with the reusable guest-data banner in the same file. The app shell only selects the page and supplies the shared banner to the transaction overview.
- The app shell no longer owns the guest report layout. Its obsolete widget imports and unused error-card helper were removed after the extraction.
- The workspace directory continues to mirror the authenticated site's visible Workspace groups and DocType links. Dedicated mobile workflows remain mapped by DocType; generic metadata editing is only the fallback for DocTypes without a specialized workflow.
- The previous Flutter analyzer run failed on three unused imports and one unused helper in `main.dart`. Those warnings were removed in this batch. The latest analyze, focused/widget tests and Android debug build are still pending; no successful validation is claimed until the workflow completes.

- The primary bottom-navigation entry formerly labeled "المعاملات" now opens the authenticated ERPNext Workspace directory and uses its native workspace grouping. The former combined transaction overview remains reachable from the dashboard as a separate "ملخص المعاملات" route; guest mode keeps the local sample overview rather than showing server workspaces.
- The shared DocType definition model is isolated in `doctype_workspace_model.dart`, avoiding a directory/editor import cycle while preserving the old editor library's exports for existing callers.

- Workspace discovery calls the permission-aware Desk endpoint `frappe.desk.desktop.get_workspace_sidebar_items`, then falls back to `frappe.sessions.get` boot data for the v16 workspace pages. It no longer enumerates all Workspace records with a broad resource query, avoiding exposure of hidden or another user's private workspaces.
- Workspace detail links retain native Card Break sections; hidden cards are skipped, and DocType shortcuts are presented in a distinct "اختصارات" section. The API test covers v16 discovery and the v15 fallback.

- Sales Invoice, Customer and Supplier links now route to dedicated mobile list pages rather than opening the generic DocType editor or a combined overview. Search, pagination, refresh, invoice details, customer editing and party ledgers are retained.

- Every visible Workspace Report link and Report shortcut opens a native metadata-driven report screen using Frappe's permission-checked query-report endpoint. Page/Dashboard/Workspace links use native Flutter metadata views; external URL shortcuts are not opened in-app. Native report chart rendering, saved report variants, and JavaScript-defined report filters remain incomplete.


## Workspace/report split follow-up — 2026-11-12

The workspace directory preserves native route options so distinct links to one DocType (for example Credit Note and Debit Note) remain separate filtered list destinations. It prefers Workspace Card Break links when available and uses sidebar Section Breaks for sidebar-only workspaces. Workspace details render static Number Cards, supported Document Type charts and static-filter Quick Lists as native Flutter widgets.

The previous report allowlist has been removed for Workspace links. A standalone Flutter report page loads report filter definitions, supports standard field types and server-backed Link lookups, displays returned columns/rows and summary values, and exports CSV/Excel/PDF. It does not execute arbitrary report JavaScript; native report charts and JS-defined filters remain gaps. Page/Dashboard/Workspace destinations use native Flutter views only.


## Generic DocType and original Desk parity follow-up — 2026-11-12

The metadata-driven DocType list and document detail are native Flutter screens. The generic detail exposes File attachments, Comment timeline and Version history through the authenticated Frappe API. Native list bulk actions, DocType-specific buttons, attachment file opening, JS-defined report filters and native report charts remain gaps; no Desk fallback is embedded.

The Workspace directory now uses actual Workspace record identity for grouping/de-duplication and does not show the previous static 47-entry fallback when the permission-filtered Workspace API is unavailable. The static DocType catalog is retained only to provide Arabic label hints for server-returned links.

## Standalone Workspace route follow-up — 2026-11-12

The Item Price and Pricing Rule Workspace links now pass their exact DocType into the pricing screen. The segmented combined overview, margin-analysis shortcut and promotional-scheme shortcut are hidden in these standalone routes, leaving only the responsibility selected by the Workspace link. The general pricing overview remains unchanged for callers that do not specify a DocType.

The generic DocType activity view lists existing attachments, comments and Version history. Native attachment download/opening remains a gap. Workspace-only records with charts, quick lists, shortcuts or number cards remain visible; supported static charts and Quick Lists are rendered in Flutter, while unsupported widgets show an explicit unsupported state.

## Banking standalone route follow-up — 2026-11-12

Bank Transaction and Bank Statement Import no longer open an undifferentiated combined page from their Workspace links. The exact DocType is passed as the initial route: Bank Transaction focuses on transaction matching/reconciliation, while Bank Statement Import focuses on statement upload and import history. Both expose the corresponding native Flutter DocType list. The general banking reconciliation overview remains available without a specific DocType.

## Original Desk access from specialized workflows — 2026-11-12

The standalone sales, purchasing, stock and HR workflow pages provide direct navigation to the corresponding native Flutter DocType list for the selected responsibility. Controls not implemented in the focused mobile view remain explicit gaps; no Desk page is embedded.

Standalone Chart of Accounts, Journal Entry, Payment Reconciliation, Process Payment Reconciliation and Payroll Entry screens expose direct navigation to their corresponding native Flutter DocType lists.

The dedicated Item Catalog, Warehouse Hierarchy and Promotional Scheme pages expose direct links to their matching native Flutter DocType lists. Sales Person uses its own metadata-driven DocType list and form.

## Native-only navigation policy — 2026-11-12

ERPNext Desk is a behavioral and data reference only. The Flutter app must not embed Desk pages, use WebView, or use an embedded browser as a substitute for an incomplete mobile screen. DocType lists, document details, reports, workspace navigation and supported Number Cards are rendered with Flutter widgets and Frappe API calls. Page/Dashboard definitions that depend on server HTML or JavaScript are not considered complete until their behavior is implemented in native Flutter. External URL shortcuts are not opened in-app. Standard Document Type charts with static filters and Workspace Quick Lists with static filters are rendered natively. Report/custom/dynamic/heatmap charts, Quick List filter editing, and Page/Dashboard-specific interactions remain explicit gaps; they must be implemented from ERPNext metadata and APIs without executing server-provided JavaScript.


## Native Page parity follow-up — 2026-11-12

The ERPNext Page links for Stock Summary, Warehouse Capacity Summary and Visual Plant Floor now open dedicated Flutter screens. Stock Summary and Warehouse Capacity Summary use their original whitelisted ERPNext dashboard methods, preserving server-side permission filtering, calculations, filters and sort allowlists. Visual Plant Floor uses the original `get_workstations` method and renders the six Workstation statuses natively. Workstation status images now load through authenticated same-origin image requests. Real-time Workstation status subscription remains an explicit gap. No server-side Page JavaScript or embedded Desk page is used.


## Native attachment retrieval — 2026-11-12

The generic DocType activity panel now downloads an attachment through the authenticated Frappe session rather than attempting to open its URL in a browser. Before downloading, the API re-reads the canonical File document and verifies that its attached DocType and document name match the activity panel. The resolved file URL must remain on the configured ERPNext origin; session cookies are never sent to an external host. The returned bytes are handed to the Android share/open chooser using the native share API. The activity query also reads the file MIME type so the receiving application can select an appropriate handler.

This closes the generic DocType attachment retrieval gap for files the current ERPNext user is permitted to read. It does not add a browser or WebView fallback, and it does not change ERPNext file permissions.


## Payment Reconciliation Link field parity — 2026-11-12

The Payment Reconciliation screen now reads the virtual DocType's Link/Dynamic Link metadata from ERPNext and uses it to render server-search pickers for Party, bank/cash Account, default advance Account, Cost Center and Project. Invoice name and payment name remain text filters because ERPNext defines those source fields as Data, not Link. The picker resolves the Dynamic Link target from the selected party type, applies the static/company filters supplied by the field metadata, derives searchable display fields from the target DocType metadata, and selects only records returned by the authenticated Frappe resource API. Existing accounting-dimension pickers and the company-/party-scoped receivable/payable account selector remain in place. No local list of business records or hard-coded Link targets is used for the standard fields.


## Native-only destination correction — 2026-11-12

External Workspace URL shortcuts are now excluded from the mobile screen directory because they are not ERPNext DocType, Report, Workspace, Dashboard or native Page screens. Custom ERPNext Page destinations without an implemented Flutter counterpart now stop with an explicit unsupported-page state; they are no longer incorrectly fetched and displayed as generic Page DocType records. The three supported Page destinations continue to open their dedicated native Flutter screens. Dashboard records continue through their own native metadata-backed destination. No embedded browser or web screen is introduced.


## Mobile-only aggregate screen removal — 2026-11-12

The signed-in dashboard no longer links to a combined Sales/Purchase/Customer/Supplier transaction overview because ERPNext exposes those as separate Workspace responsibilities and the combined page is not a corresponding ERPNext screen. The pricing overview no longer links to the custom margin-estimate page; the estimate is not the native ERPNext Sales Analytics/profitability report and must not be presented as an equivalent. Existing specialized Sales Analytics and ERPNext report routes remain separate.


The standalone Sales Margin Analysis widget was removed from the mobile source after its only navigation entry was removed. It was a client-side estimate, not an ERPNext standard screen or report, and is therefore not counted as a supported mobile responsibility.


## Workspace nested-link routing correction — 2026-11-12

Opening a Workspace's own Flutter page now preserves the app-shell DocType route resolver for its nested DocType links and Number Card workspace shortcuts. A nested Sales Invoice, Customer, Supplier, Item, Account, Journal Entry, Bank Transaction, Payroll Entry or other specialized DocType therefore opens its existing dedicated Flutter workflow instead of silently falling back to the generic metadata editor. Report links remain on the native report screen; no web view is introduced.


## Native parity implementation follow-up — 2026-11-12

- The Account tree now fetches direct child accounts from the authenticated ERPNext Account resource when a group is first expanded. Results are merged by canonical account name and sorted by ERPNext NestedSet `lft` order; subsequent collapse/expand uses the loaded child rows. Company, root-type, disabled and search filters are preserved. This removes the previous loaded-page-only limitation for nested expansion.
- The generic DocType list now supports multi-select Submit and Cancel for metadata-marked submittable DocTypes. Each selected record is re-read and transitioned through ERPNext's canonical lifecycle endpoint. Failures are collected and reported per batch; no direct status writes are used. This is not a claim that every DocType-specific bulk action is implemented.
- Dashboard Chart Heatmap visualization now has a native Flutter cell-grid renderer in addition to the existing Bar, Line, Pie, Donut and Percentage renderers. Report-backed/custom charts and dynamic JavaScript filters remain unsupported.
- Item Catalog now exposes the complete metadata-driven Item form for editing an existing item and creating a new one. The specialized catalog remains the list/stock/price/barcode view; the metadata editor loads the installed Item DocType fields and child-table metadata from ERPNext. Arbitrary client scripts and unsupported field widgets remain outside the mobile implementation.
- Item Price and Pricing Rule now open as full-screen standalone Flutter routes. The prior pricing page was a bottom-sheet composition and is no longer used as a modal-only screen.
- The client-side margin estimate was removed because it was not an ERPNext standard screen or authoritative profitability report.

No manual tests were run for this follow-up. The repository's GitHub Actions checks must validate Dart analysis and Android compilation; a live ERPNext/HRMS site is still required for permissions, role-specific workflows, accounting and stock acceptance.


## Independent screen follow-up — 2026-11-12

- Warehouse Hierarchy now lazy-loads each group's direct children from the authenticated Warehouse resource on first expansion, preserves the selected company/search filters, merges by canonical Warehouse name and sorts by ERPNext NestedSet `lft`. Nested groups can be expanded independently instead of depending on the first paginated result set.
- The standalone Pricing Rule route no longer loads or requires Item Price lists. It fetches Pricing Rules independently, hides the Item Price list selector, and permits the ERPNext Pricing Rule's optional `for_price_list` to remain empty. The combined pricing overview still loads the list when opened without a focused Workspace DocType.


## Native report result and chart parity — 2026-12-04

The existing native Query Report page now supports case-insensitive search across returned report columns and ascending/descending sorting on each column. These are presentation-only operations over the permission-checked ERPNext result: source filters and rows are not modified, and CSV/Excel/PDF exports continue to include the full result rather than only the visible search subset. Native Percentage chart responses are rendered as proportional bars per series with both source values and percentages. A widget regression test covers report filter submission, Percentage chart rendering, result search and column sorting.

Remaining report limitations are explicit: arbitrary server JavaScript/client scripts are not executed in Flutter; saved report variants and advanced chart drill-down interactions are not yet implemented. No custom totals or locally reconstructed financial report data is substituted for ERPNext Query Report results.

## Native report chart follow-up — 2026-11-12

Workspace Query Report results now retain the chart object returned by ERPNext and render supported Bar, Line, Pie and Donut charts with native Flutter CustomPainter widgets. Report columns, rows and summary values remain sourced from the same permission-checked query-report response. Unsupported report chart types show an explicit unsupported state; the app does not execute report JavaScript or calculate chart data locally.


## Removal of non-parity Sales Dashboard — 2026-11-12

The custom Sales Dashboard route and its guest-overview shortcut were removed because the page aggregated custom totals and was not the ERPNext Sales Analytics report. The actual Sales Analytics Query Report remains accessible through the Workspace directory and runs through the native report API. No client-side summary is presented as a substitute for the ERPNext report.


## Report navigation alignment — 2026-11-12

The standalone financial-report hub was removed from signed-in bottom navigation because it combined many separate ERPNext Query Reports into one mobile-only screen. Each report remains available from its actual Workspace link and opens its own native metadata-driven report screen. Guest demo reports remain isolated to guest mode only.


## DocField attachment input — 2026-11-12

The generic metadata-driven form now recognizes ERPNext `Attach` and `Attach Image` fields. It uses the device file picker (image-only for Attach Image), stages the selected file until the document is saved, uploads through the authenticated ERPNext `upload_file` endpoint as private by default, and writes the returned `file_url` back to the exact field through the canonical document save method. A required Attach field on a brand-new document is explicitly blocked with an explanation because the document must exist before the attachment can be linked; the user can create the document first and add the required file in edit mode.


## Additional DocField control parity — 2026-11-12

The generic form now masks Password values and leaves a blank Password field unchanged when editing, matching ERPNext's password-field behavior. Text, Small Text, Long Text and Text Editor inputs use multiline mobile controls; Code fields use a multiline monospace editor. These remain plain data-entry controls and do not execute server-provided scripts.


The generic form also uses the native time picker for ERPNext `Time` fields and stores the selected value in Frappe's `HH:mm:ss` format.


## Sales Person screen alignment — 2026-11-12

The partial Sales Commission screen was removed. The Sales Person Workspace link now opens the native metadata-driven Sales Person DocType list/form, so commission_rate and all other installed DocType fields remain available without presenting a commission-only aggregate as if it were the ERPNext web screen.


## Commercial Script Report filter parity — 2026-12-04

The native Workspace Query Report route now recovers declarative filter definitions from the script returned by Frappe's frappe.desk.query_report.get_script when the Report document's filters child table is empty. This is required for standard ERPNext Script Reports whose filters are defined in their report JavaScript files. The mobile parser accepts only static literals (field name, label, field type, static options, required/hidden flags and dependency expressions); it does not evaluate server JavaScript, get_data, on_change, or dynamic default callbacks.

The native filter renderer now:
- supports MultiSelectList filters backed by a DocType through a searchable multi-select dialog that reads permitted records through the authenticated Frappe resource API;
- resolves a dynamic MultiSelectList target from another filter when the report declares it through options, and supports the standard Sales/Purchase Analytics entity target selected by tree_type;
- preserves selected values as arrays when submitting the original report filters to ERPNext;
- renders static Select option values and labels, hides metadata-marked hidden filters, and supplies conservative calendar defaults for common from_date, to_date, report_date and posting_date fields when their JavaScript defaults cannot be executed;
- presents the report identity, filter panel and result count in a more structured mobile layout while retaining one route per ERPNext Report link.

ERPNext remains authoritative for report execution, calculations, access permissions and result data. This does not reproduce arbitrary JavaScript callbacks, dependent query constraints embedded only in get_data/get_query, saved report variants, prepared-report lifecycle, or advanced chart drill-down. Such filters must remain visible as unsupported rather than silently executing untrusted script code. Regression coverage verifies safe static extraction and confirms dynamic callbacks/default expressions are not executed.


Stock Balance is a special case: its report script delegates the filter definition to ERPNext's shared get_stock_balance_report_settings helper, so get_script does not return an inline filters array. The mobile API now provides a narrow declarative metadata fallback for that exact standard helper, including its date, company, item, warehouse, valuation, UOM and stock-display filters. Warehouse, Cost Center and Account link selectors preserve the company scope; Stock Balance item selection additionally preserves its stock-item and selected item-group constraints. No helper code is executed.


The static filter parser is isolated in api/report_filter_parser.dart and imported by the existing Frappe API library. Common commercial report names and filter labels also receive Arabic display labels in the native report screen; the underlying report name, fieldname and submitted values remain unchanged for ERPNext.


The shared ERPNext Sales/Purchase Trends filter objects are also mirrored as declarative metadata when a trend report extends those helpers rather than defining an inline filter array. This restores period, grouping, basis, fiscal year and item selectors for Sales Invoice/Order/Quotation Trends and Purchase Invoice/Order/Receipt Trends without running the shared JavaScript.


For trend reports, the current Fiscal Year default is resolved from the ERPNext Fiscal Year records using the current date range, rather than approximating a fiscal calendar locally. If the user lacks permission to read Fiscal Year records, the selector remains available for manual selection.


The report runner also validates required MultiSelectList selections and retains explicitly hidden filter values in the server request while keeping those controls out of the visible filter panel. Filters hidden by a dependency expression remain omitted until their dependency becomes active.


Native report filter dependency callbacks for the common commercial reports are mirrored explicitly rather than executed: changing the Sales/Purchase Analytics tree type clears the previous entity and changes its label/target; Sales Order Analysis clears selected orders when its date range changes and keeps its two grouping toggles mutually exclusive; Stock Ledger updates its serial/batch bundle flag from the batch filter; General Ledger clears party details when party type changes and switches voucher categorization when a voucher number is entered; Accounts Receivable clears the party selection when party type changes and only shows Customer Group for Customer.


When both the Report document and report script declare filters, the native loader merges them by fieldname, keeps the script's display order, and lets the Report document's explicit metadata override duplicate fields. This avoids dropping either side of mixed custom/standard report definitions.


### Web-only commercial reports discovered and restored to mobile navigation — 2026-12-04

A source comparison of the ERPNext Selling, Buying, Stock, and Financial Reports workspace/sidebar definitions found a navigation parity gap: the mobile directory preferred the Workspace page's card links and discarded the parallel Desk module-sidebar navigation. On current Frappe payloads, the sidebar is returned separately as `module_sidebars` alongside `workspace_pages`; it is not a field on the Workspace resource document. The mobile API now accepts the map-shaped `workspace_pages.pages` payload, prefers a sidebar matching the workspace name/title, preserves workspace-specific sidebar rows, and uses a module-level sidebar only for that module's home workspace when no workspace-specific sidebar exists. The directory and native Workspace view merge card links with sidebar items in their original order and deduplicate equivalent destinations. Lowercase Desk link types such as `report` are normalized before routing.

A comparison across the seven Selling, Buying, Stock, Accounting, Financial Reports, Invoicing, and Payments workspaces found 119 distinct report links in workspace cards and 79 distinct report links in sidebar navigation. Most sidebar reports are already reachable through another workspace card; exactly three report names were sidebar-only across the compared workspaces and therefore missing from the mobile directory before this fix:
- Available Stock for Packing Items.
- Budget Variance Report.
- Pending SO Items For Purchase Request.

The fix also restores the correct per-workspace grouping for other sidebar links (for example, the Financial Reports, Invoicing, and Payments workspaces) without creating duplicate destinations.

These links now enter the same native WorkspaceReportPage route as the Workspace card links; they do not create duplicate report screens or a new app section. The server remains responsible for filtering the sidebar by user access, and the report runner continues to enforce report permissions.

Regression coverage now verifies module-keyed sidebar extraction from the Frappe v16 workspace payload, preservation of legacy sidebar items, and rendering of a sidebar-only Sales Register link in the native Workspace destination.


## ERPNext directory reference-field parity — 2026-12-04

A follow-up pass on the existing master-data directories replaces manually typed Link values with searchable selectors backed by permission-checked ERPNext resource reads. The selectors retain server-side pagination and only submit the selected ERPNext document name; they do not create or modify ERPNext DocTypes or schema.

Completed in this pass:
- Customer default currency now selects from Currency.
- Supplier country now selects from Country.
- Sales Person employee now selects an active Employee record.
- Price List currency now selects from Currency.
- Item reference fields now include searchable Brand, Country, UOM, Manufacturer, BOM, Quality Inspection Template, and Item selectors where those fields are exposed by the mobile item editor.
- Chart of Accounts parent account now selects an active group Account belonging to the selected company; account currency selects an enabled Currency. Account Type is a dropdown populated from Account Type values already present in the company's account records.
- Journal Entry Cost Center and Project now use company-scoped searchable ERPNext selectors; Cost Center options exclude group nodes.

The master-data directory cards now show more of the corresponding ERPNext record details and clearer record-count context. API regression tests cover the newly supported reference doctypes.

This is a staged parity pass, not a claim that every Link/Dynamic Link field in every mobile workflow is complete. The remaining screen audit must cover the sales, purchase, stock, HR, payroll, payment, and reconciliation composers and replace every remaining database-backed free-text reference with a permission-aware selector. Fields that are genuine Data, numeric, date, or free-text values remain editable text inputs. No changes are made to ERPNext core schema, DocTypes, fields, or server business rules.


Additional reference-field work in the same pass:
- HR workflows now use searchable Employee, Department, Designation, Leave Type, Account, and Cost Center selectors for employee, attendance, and expense references. Leave Type and Expense Claim Type fields already backed by ERPNext records remain dropdowns sourced from the server.
- Payroll currency is loaded from enabled Currency records and presented as a dropdown; the company default is preferred when available.
- Pricing Rule and Promotional Scheme forms now select Item, Item Group, Brand, Customer, Customer Group, Territory, Sales Partner, Campaign, Warehouse, Currency, Company, and UOM references from ERPNext records as applicable to the chosen rule scope.
- Bulk Payment Reconciliation task forms now select Customer/Supplier/Employee parties, company-scoped Receivable/Payable and Bank accounts, and leaf Cost Centers. Payment Reconciliation's currency-difference account also uses a company-scoped Account selector.
- Customer and Supplier directory API models now include additional contact, country, tax, currency, and price-list details so the mobile directory can show more of the fields returned by ERPNext.

The audit has also confirmed that Sales Invoice, Purchase, Stock Transfer/Delivery, Bank Reconciliation, and Payment Reconciliation already use ERPNext-backed dropdowns/search flows for their primary company, party, item, warehouse, and bank-account references. Remaining database-backed free-text fields still need a screen-by-screen pass; this section records completed replacements, not blanket completion.


Customer Profile Editor also now uses searchable ERPNext selectors for Customer Group, Territory, Currency, and Selling Price List, matching the reference behavior used by the master-data editor.


The metadata-driven native DocType editor now treats Link and Dynamic Link inputs as selection-only: Link values open the ERPNext permission-filtered record picker, and a Dynamic Link stays unavailable until its linked DocType is selected. Standard Link filters use the same record picker instead of accepting arbitrary typed values.


Stock-tracking references are also selection-only where stock already exists: Sales Invoice and Delivery Note serial/batch fields are read-only and use the existing available-serial/batch picker; Material Issue and Material Transfer now use that same picker against the source warehouse. Purchase Receipt and purchase-side serial/batch entry remain editable because those are new identifiers being received, not existing stock references.

## Directory and reference-field audit follow-up — 2026-12-04

The dedicated Attendance draft editor previously allowed the Leave Type Link field to be typed as arbitrary text, unlike Attendance creation and Leave Application forms. It now opens the same permission-checked, searchable ERPNext Leave Type picker and only submits the selected document name. This closes that identified free-text reference gap without changing any ERPNext DocType, field, schema, or business rule.

The directory surfaces remain separate native destinations: Chart of Accounts, Item Catalog, and the master-data directories (Items, Customers, Suppliers, Warehouses, Item Groups, Customer Groups, Territories, Sales Persons, UOMs, Supplier Groups and Price Lists). Reference-only doctypes such as Currency, Country, Brand, Manufacturer, BOM, Quality Inspection Template, Department, Designation, Leave Type, Cost Center, Project, Account, Company, Sales Partner and Campaign are exposed as searchable server-backed pickers where used; they are not exposed as writable master-data forms by this change.

This remains a source-level parity pass. A complete claim of one-to-one parity still requires checking every installed-site custom field, role permission, DocType action and live report result against the user's ERPNext Web instance. Fields that represent new values (names, descriptions, dates, quantities, prices, notes, and newly received serial/batch identifiers) remain editable; existing database references must be selected from ERPNext records. Existing-stock serial/batch values remain selection-only.
## Accounting and directory completion pass — 2026-12-04

- Bank Reconciliation Statement now uses a read-only, searchable picker backed by the selected company's ERPNext Account records. It offers only active leaf accounts whose Account Type is Bank or Cash; arbitrary account-name text is no longer accepted. A widget test verifies company scoping and exclusion of expense, group and disabled accounts.
- Chart of Accounts leaf-account details now include a direct General Ledger action. It opens the native metadata-driven ERPNext report screen with the current company and account preselected; report filters, permissions and results remain server-defined.
- The earlier tree-parity rows above have been corrected: Chart of Accounts and Warehouse Hierarchy both lazy-load direct child records from ERPNext on first expansion and preserve their applicable company/search/root-type/disabled filters. Their remaining limitations are now described separately from that implemented behavior.
- No ERPNext server DocType, field, database schema or business rule was changed. These are Flutter-only presentation, navigation and API-selection improvements.
## Accounting and directory completion follow-up — 2026-12-04
- Item master-data editing now reads the allowed values for `valuation_method` and `default_material_request_type` from the live Item DocType metadata and renders selection controls instead of free-text inputs. Existing values remain visible if a site-specific option has since been retired; the mobile app does not invent or evaluate option lists.
- Added a widget regression test that supplies ERPNext DocType metadata and verifies both item selectors expose those server-defined values.
- The generic metadata-driven DocType editor now keeps Select fields as dropdowns even when the server returns no options (disabled with an explicit explanation) and disables Link fields whose target DocType is missing. These cases no longer fall through to unrestricted text entry; a regression widget test covers both.
- Known company-bound Link fields (Account, Bank Account, Cost Center, Warehouse, Project, Employee and tax templates) now scope searches to the selected company. Hierarchical parent Link fields (Account, Warehouse, Cost Center, Item Group, Customer Group, Supplier Group, Territory and Sales Person) also apply group-only filters; the Account parent picker has a dedicated regression test.
- Every supported master-data directory row exposes a full metadata-driven ERPNext detail route, and both quick create/edit sheets offer a one-tap full form for creating or editing the same DocType. This makes standard/custom fields, attachment fields, child tables and DocType-specific metadata available without duplicating a second hand-maintained form; a widget test covers the Item full-form route.

- Unallocated Bank Transaction rows now expose a direct action to open the selected record in the native metadata-driven DocType editor. Corrections therefore use ERPNext field metadata, permissions and server validation rather than a second mobile-only copy of the Bank Transaction form.
- The Bank Reconciliation Statement report's Bank account filter is now selection-only. The picker reads Account records for the selected company and includes active leaf accounts whose Account Type is Bank or Cash, matching ERPNext's report filter. A widget regression test verifies the company scope, active/leaf constraints and Bank/Cash eligibility, and confirms the selected account is passed to the native ERPNext Query Report API.
- The Journal Entry voucher-type list filter now reads Select options from the installed Journal Entry DocType metadata instead of a fixed mobile list. Submitted and canceled entries open native read-only document details; generic document details now expand Table and Table MultiSelect rows using child DocType field labels, including Journal Entry account rows. A focused widget regression test covers child-table rendering.
- Journal Entry Account rows now expose the Bank Account, Party Type/Party, Reference Type/Reference Name, Reference Due Date, Is Advance and per-row User Remark fields. Party Type options are loaded from ERPNext Party Type records and filtered by the selected Account Type (including ERPNext's Employee exception for Receivable/Payable accounts); save revalidates the Party Type and party record. Company Bank Account choices are selected from active company-owned Bank Account records linked to the selected ledger Account; draft save re-reads and validates that exact association. Voucher Type and Is Opening options come from Journal Entry metadata; Reference Type and Is Advance options come from Journal Entry Account metadata. Reference documents are searched through the permission-filtered Frappe resource API with ERPNext-compatible submitted/outstanding/account/party constraints; Sales and Purchase references are re-read on save and must belong to the selected Customer or Supplier. No guessed fallback list is shown if the server does not expose those options. Existing Cost Center and Project selectors remain company-scoped.
- Account details now provide a direct General Ledger route prefiltered to the selected company and leaf account. The report itself continues to load filter definitions and results from ERPNext. They also expose the full metadata-driven Account form for standard/custom fields and native activity support, while retaining the quicker dedicated leaf-account editor.
- The accounting Workspace directory now has Arabic labels for common accounting master-data links (Fiscal Year, Budget, Bank Account, Mode of Payment, Payment Terms Template, tax templates and withholding categories/groups, Payment Request/Order, Period Closing Voucher, Exchange Rate Revaluation, Finance Book, Accounting Dimension and Journal Entry Template). Each remains its own metadata-driven DocType destination rather than being merged into an unrelated form.
- The Financial Reports selector now also exposes the standard Accounts Receivable, Accounts Payable and Budget Variance Report destinations. These reports open the native metadata-driven report screen with the selected company prefilled; filters, link targets, execution and permissions are loaded from ERPNext rather than approximated by fixed mobile date fields.
- No ERPNext server schema, DocType, field, permission or business rule was changed.
