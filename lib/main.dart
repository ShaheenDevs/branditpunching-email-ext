import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'search_screen.dart';

@JS('brandit.extractCurrentPage')
external JSPromise<JSString> extractCurrentPage();
@JS('brandit.getSavedEmails')
external JSPromise<JSString> getSavedEmails();
@JS('brandit.saveEmails')
external JSPromise<JSString> saveEmails(JSString raw);
@JS('brandit.removeSavedEmail')
external JSPromise<JSString> removeSavedEmail(JSString email);
@JS('brandit.clearSavedEmails')
external JSPromise<JSString> clearSavedEmails();
@JS('brandit.copyText')
external JSPromise<JSString> copyText(JSString value);
@JS('brandit.exportCsv')
external JSPromise<JSString> exportCsv(JSString raw);
@JS('brandit.bulkScan')
external JSPromise<JSString> bulkScan(JSString raw);

const accent = Color(0xFF27C8B5);
const canvas = Color(0xFF0B1115);
const panel = Color(0xFF121C22);

void main() => runApp(const BranditPunchingApp());

class BranditPunchingApp extends StatelessWidget {
  const BranditPunchingApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Brandit Punching',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark),
          scaffoldBackgroundColor: canvas,
          cardColor: panel,
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: panel,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Colors.white10)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: accent)),
            hintStyle: const TextStyle(color: Colors.white30, fontSize: 12),
            contentPadding: const EdgeInsets.all(13),
          ),
        ),
        home: const WorkspaceScreen(),
      );
}

class WorkspaceScreen extends StatefulWidget {
  const WorkspaceScreen({super.key});
  @override
  State<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends State<WorkspaceScreen> {
  int _tab = 0;
  bool _loading = false;
  String _status = 'Scan this page to find publicly visible email addresses.';
  String _pageTitle = '';
  String _pageUrl = '';
  String _scannedAt = '';
  String _query = '';
  List<EmailRecord> _current = [];
  List<EmailRecord> _saved = [];
  List<EmailRecord> _bulkResults = [];
  List<Map<String, dynamic>> _bulkErrors = [];
  final _searchController = TextEditingController();
  final _bulkSearchController = TextEditingController();
  final _savedSearchController = TextEditingController();
  final _bulkController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadSaved();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _bulkSearchController.dispose();
    _savedSearchController.dispose();
    _bulkController.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    try {
      final raw = (await getSavedEmails().toDart).toDart;
      final list = jsonDecode(raw) as List<dynamic>;
      if (mounted) setState(() => _saved = list.map((e) => EmailRecord.fromJson(e as Map<String, dynamic>)).toList());
    } catch (error) {
      if (mounted) _notify('Could not load saved contacts: $error', isError: true);
    }
  }

  Future<void> _scanCurrentPage() async {
    setState(() {
      _loading = true;
      _status = 'Reading visible page text and mailto links…';
      _current = [];
      _pageTitle = '';
      _pageUrl = '';
    });
    try {
      final raw = (await extractCurrentPage().toDart).toDart;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final results = (data['emails'] as List<dynamic>? ?? [])
          .map((e) => EmailRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        _pageTitle = data['title'] as String? ?? '';
        _pageUrl = data['url'] as String? ?? '';
        _scannedAt = data['scannedAt'] as String? ?? '';
        _current = results.map((e) => e.copyWith(pageTitle: _pageTitle, pageUrl: _pageUrl, pageTitles: [_pageTitle], pageUrls: [_pageUrl], scannedAt: _scannedAt)).toList();
        _status = results.isEmpty ? 'No email addresses found on this page.' : 'Found ${results.length} unique address${results.length == 1 ? '' : 'es'}.';
      });
    } catch (error) {
      if (mounted) setState(() => _status = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveRecords(List<EmailRecord> records) async {
    if (records.isEmpty) return;
    try {
      final raw = jsonEncode(records.map((e) => e.toJson()).toList());
      await saveEmails(raw.toJS).toDart;
      await _loadSaved();
      if (mounted) _notify('Saved to your local collection.');
    } catch (error) {
      if (mounted) _notify('Could not save contacts: ${_friendlyError(error)}', isError: true);
    }
  }

  Future<void> _copyRecords(List<EmailRecord> records) async {
    if (records.isEmpty) return;
    try {
      await copyText(records.map((e) => e.email).join('\n').toJS).toDart;
      if (mounted) _notify('Copied ${records.length} email address${records.length == 1 ? '' : 'es'}.');
    } catch (error) {
      if (mounted) _notify('Copy failed: ${_friendlyError(error)}', isError: true);
    }
  }

  Future<void> _exportSaved() => _exportRecords(_saved);

  Future<void> _exportRecords(List<EmailRecord> records) async {
    if (records.isEmpty) {
      _notify('There are no contacts to export.', isError: true);
      return;
    }
    try {
      await exportCsv(jsonEncode(records.map((e) => e.toJson()).toList()).toJS).toDart;
      if (mounted) _notify('CSV export started for ${records.length} contacts.');
    } catch (error) {
      if (mounted) _notify('Export failed: ${_friendlyError(error)}', isError: true);
    }
  }

  Future<void> _removeSaved(EmailRecord item) async {
    try {
      await removeSavedEmail(item.email.toJS).toDart;
      await _loadSaved();
      if (mounted) _notify('Removed ${item.email}.');
    } catch (error) {
      if (mounted) _notify('Could not remove contact: $error', isError: true);
    }
  }

  Future<void> _clearSaved() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear saved contacts?'),
        content: const Text('This permanently removes the saved collection from this browser.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Clear all')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await clearSavedEmails().toDart;
      if (mounted) setState(() => _saved = []);
      if (mounted) _notify('Saved collection cleared.');
    } catch (error) {
      if (mounted) _notify('Could not clear collection: $error', isError: true);
    }
  }

  Future<void> _runBulkScan() async {
    final urls = _bulkController.text.split(RegExp(r'[\r\n]+')).map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    if (urls.isEmpty) {
      _notify('Add one or more webpage URLs first.', isError: true);
      return;
    }
    if (urls.length > 20) {
      _notify('The limit is 20 URLs per batch.', isError: true);
      return;
    }
    setState(() {
      _loading = true;
      _bulkResults = [];
      _bulkErrors = [];
      _status = 'Requesting site access and scanning ${urls.length} page${urls.length == 1 ? '' : 's'}…';
    });
    try {
      final raw = (await bulkScan(jsonEncode(urls).toJS).toDart).toDart;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final records = <EmailRecord>[];
      for (final page in (data['records'] as List<dynamic>? ?? [])) {
        final pageData = page as Map<String, dynamic>;
        final url = pageData['url'] as String? ?? '';
        final title = pageData['title'] as String? ?? Uri.tryParse(url)?.host ?? url;
        final time = pageData['scannedAt'] as String? ?? '';
        for (final email in (pageData['emails'] as List<dynamic>? ?? [])) {
          records.add(EmailRecord.fromJson(email as Map<String, dynamic>).copyWith(
            pageUrl: url, pageTitle: title, pageUrls: [url], pageTitles: [title], scannedAt: time,
          ));
        }
      }
      if (!mounted) return;
      setState(() {
        _bulkResults = _dedupe(records);
        _bulkErrors = (data['errors'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
        _status = 'Bulk scan complete: ${_bulkResults.length} unique addresses from ${urls.length - _bulkErrors.length} successful page(s).';
      });
    } catch (error) {
      if (mounted) setState(() => _status = _friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<EmailRecord> _dedupe(List<EmailRecord> records) {
    final map = <String, EmailRecord>{};
    for (final item in records) {
      final old = map[item.email];
      map[item.email] = old == null ? item : old.copyWith(
        sources: {...old.sources, ...item.sources}.toList(),
        pageUrls: {...old.pageUrls, ...item.pageUrls}.toList(),
        pageTitles: {...old.pageTitles, ...item.pageTitles}.toList(),
      );
    }
    return map.values.toList()..sort((a, b) => a.email.compareTo(b.email));
  }

  void _notify(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? const Color(0xFF8E3B46) : const Color(0xFF173D3A),
      behavior: SnackBarBehavior.floating,
    ));
  }

  String _friendlyError(Object error) {
    final value = error.toString().replaceFirst('Exception: ', '');
    return value.replaceAll('JavaScript error: ', '');
  }

  List<EmailRecord> _visible(List<EmailRecord> items) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return items;
    return items.where((e) => e.email.contains(query) || e.pageTitle.toLowerCase().contains(query) || e.pageUrl.toLowerCase().contains(query) || e.pageTitles.any((v) => v.toLowerCase().contains(query)) || e.pageUrls.any((v) => v.toLowerCase().contains(query)) || e.sources.any((s) => s.toLowerCase().contains(query))).toList();
  }

  @override
  Widget build(BuildContext context) {
    final active = _tab == 1 ? _current : _tab == 2 ? _bulkResults : _saved;
    final filtered = _visible(active);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            Expanded(
              child: IndexedStack(
                index: _tab,
                children: [
                  SearchScreen(),
                  _currentPageView(filtered),
                  _bulkView(filtered),
                  _savedView(filtered),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        height: 66,
        selectedIndex: _tab,
        onDestinationSelected: (value) => setState(() {
          _tab = value;
          _query = '';
          _searchController.clear();
          _bulkSearchController.clear();
          _savedSearchController.clear();
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), selectedIcon: Icon(Icons.manage_search), label: 'Search'),
          NavigationDestination(icon: Icon(Icons.travel_explore_outlined), selectedIcon: Icon(Icons.travel_explore), label: 'Current'),
          NavigationDestination(icon: Icon(Icons.dynamic_feed_outlined), selectedIcon: Icon(Icons.dynamic_feed), label: 'Bulk scan'),
          NavigationDestination(icon: Icon(Icons.bookmark_border), selectedIcon: Icon(Icons.bookmark), label: 'Saved'),
        ],
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(17, 15, 17, 12),
        child: Row(
          children: [
            Container(
              width: 37, height: 37,
              decoration: BoxDecoration(color: accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.alternate_email_rounded, color: accent, size: 22),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('BRANDIT PUNCHING', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.2)),
              Text('CONTACT INTELLIGENCE', style: TextStyle(fontSize: 8, color: Colors.white38, letterSpacing: 1.5)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
              child: const Text('LOCAL ONLY', style: TextStyle(color: accent, fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: .8)),
            ),
          ],
        ),
      );

  Widget _currentPageView(List<EmailRecord> filtered) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _intro('Find the right contact.', 'Extract emails visible on the webpage you are viewing.'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(width: double.infinity, child: FilledButton.icon(
              onPressed: _loading ? null : _scanCurrentPage,
              icon: _loading ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.bolt, size: 18),
              label: Text(_loading ? 'Scanning page…' : 'Extract current page'),
            )),
          ),
          _statusLine(),
          if (_pageTitle.isNotEmpty) _pageMeta(_pageTitle, _pageUrl),
          _resultToolbar(_current, filtered.length, controller: _searchController),
          Expanded(child: _resultsList(filtered, emptyTitle: _current.isEmpty ? 'Nothing extracted yet' : 'No matching addresses', emptyText: _current.isEmpty ? 'Run an extraction to see publicly visible email addresses here.' : 'Try another search term.')),
        ],
      );

  Widget _bulkView(List<EmailRecord> filtered) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _intro('Scan multiple pages.', 'Paste public webpage URLs. Site access is requested before scanning.'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _bulkController,
              minLines: 3,
              maxLines: 4,
              decoration: const InputDecoration(hintText: 'https://example.com/contact\nhttps://another-site.com/about', alignLabelWithHint: true),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 9, 16, 4),
            child: Row(children: [
              const Expanded(child: Text('Up to 20 URLs • 2 MB per page • 12s timeout', style: TextStyle(color: Colors.white38, fontSize: 9))),
              FilledButton.icon(
                onPressed: _loading ? null : _runBulkScan,
                icon: _loading ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.play_arrow, size: 16),
                label: Text(_loading ? 'Scanning' : 'Start scan'),
              ),
            ]),
          ),
          _statusLine(),
          if (_bulkErrors.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
              child: Text('${_bulkErrors.length} page(s) could not be scanned. Expand details below.', style: const TextStyle(color: Color(0xFFFFB86B), fontSize: 10)),
            ),
          if (_bulkErrors.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Page errors', style: TextStyle(fontSize: 11)),
              children: _bulkErrors.map((e) => ListTile(
                dense: true,
                title: Text(e['url']?.toString() ?? '', style: const TextStyle(fontSize: 10)),
                subtitle: Text(e['error']?.toString() ?? 'Unknown error', style: const TextStyle(color: Colors.orangeAccent, fontSize: 10)),
              )).toList(),
            ),
          ),
          _resultToolbar(_bulkResults, filtered.length, controller: _bulkSearchController),
          Expanded(child: _resultsList(filtered, emptyTitle: 'No bulk results yet', emptyText: 'Enter URLs above to scan public webpages you choose.')),
        ],
      );

  Widget _savedView(List<EmailRecord> filtered) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _intro('Your contact library.', 'Saved addresses stay in this browser, not on a remote server.'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Expanded(child: _statCard('SAVED CONTACTS', '${_saved.length}', Icons.bookmarks_outlined)),
              const SizedBox(width: 8),
              Expanded(child: _statCard('SOURCES', '${_saved.map((e) => e.pageUrl).where((e) => e.isNotEmpty).toSet().length}', Icons.language)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 9, 16, 4),
            child: Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: _saved.isEmpty ? null : _exportSaved, icon: const Icon(Icons.file_download_outlined, size: 16), label: const Text('Export CSV'))),
              const SizedBox(width: 8),
              IconButton(onPressed: _saved.isEmpty ? null : _clearSaved, tooltip: 'Clear saved contacts', icon: const Icon(Icons.delete_outline, color: Colors.white54)),
            ]),
          ),
          _resultToolbar(_saved, filtered.length, showSave: false, showExport: false, controller: _savedSearchController),
          Expanded(child: _resultsList(filtered, savedMode: true, emptyTitle: 'Your library is empty', emptyText: 'Save addresses from the Current or Bulk scan tabs to build your collection.')),
        ],
      );

  Widget _intro(String title, String subtitle) => Padding(
        padding: const EdgeInsets.fromLTRB(17, 8, 17, 13),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.1)),
          const SizedBox(height: 5),
          Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 11, height: 1.4)),
        ]),
      );

  Widget _statusLine() => Padding(
        padding: const EdgeInsets.fromLTRB(17, 8, 17, 7),
        child: Row(children: [
          Icon(_loading ? Icons.sync : Icons.info_outline, color: _loading ? accent : Colors.white38, size: 13),
          const SizedBox(width: 6),
          Expanded(child: Text(_status, style: const TextStyle(color: Colors.white54, fontSize: 10))),
        ]),
      );

  Widget _pageMeta(String title, String url) => Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          const Icon(Icons.language, size: 17, color: accent),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            Text(url, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: Colors.white38)),
          ])),
        ]),
      );

  Widget _statCard(String label, String value, IconData icon) => Container(
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(13)),
        child: Row(children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            Text(label, style: const TextStyle(fontSize: 8, color: Colors.white38, letterSpacing: .5)),
          ])),
        ]),
      );

  Widget _resultToolbar(List<EmailRecord> all, int shown, {bool showSave = true, bool showExport = true, required TextEditingController controller}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 7, 16, 6),
        child: Column(children: [
          Row(children: [
            const Text('RESULTS', style: TextStyle(fontSize: 9, letterSpacing: 1.2, fontWeight: FontWeight.w800, color: Colors.white54)),
            const SizedBox(width: 6),
            Text('$shown / ${all.length}', style: const TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w800)),
            const Spacer(),
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Copy all',
              onPressed: all.isEmpty ? null : () => _copyRecords(all),
              icon: const Icon(Icons.copy_all_outlined, size: 17),
            ),
            if (showExport) IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Export CSV',
              onPressed: all.isEmpty ? null : () => _exportRecords(all),
              icon: const Icon(Icons.file_download_outlined, size: 17),
            ),
            if (showSave) IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Save all',
              onPressed: all.isEmpty ? null : () => _saveRecords(all),
              icon: const Icon(Icons.bookmark_add_outlined, size: 18, color: accent),
            ),
          ]),
          TextField(
            controller: controller,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search email, source or page…',
              prefixIcon: const Icon(Icons.search, size: 17),
              suffixIcon: _query.isEmpty ? null : IconButton(icon: const Icon(Icons.close, size: 16), onPressed: () { controller.clear(); setState(() => _query = ''); }),
              isDense: true,
            ),
          ),
        ]),
      );

  Widget _resultsList(List<EmailRecord> items, {bool savedMode = false, required String emptyTitle, required String emptyText}) {
    if (items.isEmpty) return Expanded(child: Center(child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(savedMode ? Icons.bookmark_border : Icons.alternate_email, size: 34, color: Colors.white24),
        const SizedBox(height: 10),
        Text(emptyTitle, style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white70)),
        const SizedBox(height: 5),
        Text(emptyText, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: Colors.white38, height: 1.5)),
      ]),
    )));
    return Expanded(child: ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final item = items[index];
        return Container(
          padding: const EdgeInsets.fromLTRB(11, 10, 6, 9),
          decoration: BoxDecoration(color: panel, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.white.withValues(alpha: .035))),
          child: Row(children: [
            Container(width: 29, height: 29, decoration: BoxDecoration(color: accent.withValues(alpha: .1), borderRadius: BorderRadius.circular(9)), child: const Icon(Icons.alternate_email, size: 15, color: accent)),
            const SizedBox(width: 9),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText(item.email, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              const SizedBox(height: 3),
              Text(item.sources.join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: Colors.white38)),
              if (item.pageTitles.isNotEmpty || item.pageTitle.isNotEmpty) Text((item.pageTitles.isEmpty ? [item.pageTitle] : item.pageTitles).join(' • '), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: Colors.white30)),
              if (item.lists.isNotEmpty) Text('Lists: ${item.lists.join(', ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: _accent)),
            ])),
            IconButton(visualDensity: VisualDensity.compact, tooltip: 'Copy email', onPressed: () => _copyRecords([item]), icon: const Icon(Icons.copy, size: 15)),
            if (savedMode)
              IconButton(visualDensity: VisualDensity.compact, tooltip: 'Remove', onPressed: () => _removeSaved(item), icon: const Icon(Icons.close, size: 16, color: Colors.white38))
            else
              IconButton(visualDensity: VisualDensity.compact, tooltip: 'Save', onPressed: () => _saveRecords([item]), icon: const Icon(Icons.bookmark_add_outlined, size: 17, color: accent)),
          ]),
        );
      },
    ));
  }
}

class EmailRecord {
  const EmailRecord({
    required this.email,
    required this.sources,
    this.pageTitle = '',
    this.pageUrl = '',
    this.pageTitles = const [],
    this.pageUrls = const [],
    this.scannedAt = '',
    this.savedAt = '',
    this.lists = const [],
  });

  final String email;
  final List<String> sources;
  final String pageTitle;
  final String pageUrl;
  final List<String> pageTitles;
  final List<String> pageUrls;
  final String scannedAt;
  final String savedAt;
  final List<String> lists;

  factory EmailRecord.fromJson(Map<String, dynamic> json) => EmailRecord(
        email: (json['email'] ?? '').toString(),
        sources: (json['sources'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        pageTitle: (json['pageTitle'] ?? '').toString(),
        pageUrl: (json['pageUrl'] ?? '').toString(),
        pageTitles: (json['pageTitles'] as List<dynamic>? ?? ((json['pageTitle'] is String && (json['pageTitle'] as String).isNotEmpty) ? [json['pageTitle']] : const [])).map((e) => e.toString()).toList(),
        pageUrls: (json['pageUrls'] as List<dynamic>? ?? ((json['pageUrl'] is String && (json['pageUrl'] as String).isNotEmpty) ? [json['pageUrl']] : const [])).map((e) => e.toString()).toList(),
        scannedAt: (json['scannedAt'] ?? '').toString(),
        savedAt: (json['savedAt'] ?? '').toString(),
        lists: (json['lists'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
      );

  EmailRecord copyWith({
    List<String>? sources,
    String? pageTitle,
    String? pageUrl,
    List<String>? pageTitles,
    List<String>? pageUrls,
    String? scannedAt,
    String? savedAt,
    List<String>? lists,
  }) => EmailRecord(
        email: email,
        sources: sources ?? this.sources,
        pageTitle: pageTitle ?? this.pageTitle,
        pageUrl: pageUrl ?? this.pageUrl,
        pageTitles: pageTitles ?? this.pageTitles,
        pageUrls: pageUrls ?? this.pageUrls,
        scannedAt: scannedAt ?? this.scannedAt,
        savedAt: savedAt ?? this.savedAt,
        lists: lists ?? this.lists,
      );

  Map<String, dynamic> toJson() => {
        'email': email,
        'sources': sources,
        'pageTitle': pageTitle,
        'pageUrl': pageUrl,
        'pageTitles': pageTitles,
        'pageUrls': pageUrls,
        'scannedAt': scannedAt,
        'savedAt': savedAt,
        'lists': lists,
      };
}
