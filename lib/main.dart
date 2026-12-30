import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/material.dart';

@JS('brandit.extractCurrentPage')
external JSPromise<JSString> extractCurrentPage();

void main() => runApp(const BranditPunchingApp());

class BranditPunchingApp extends StatelessWidget {
  const BranditPunchingApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Brandit Punching',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF27C8B5),
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF0B1115),
          useMaterial3: true,
        ),
        home: const CurrentPageScreen(),
      );
}

class CurrentPageScreen extends StatefulWidget {
  const CurrentPageScreen({super.key});

  @override
  State<CurrentPageScreen> createState() => _CurrentPageScreenState();
}

class _CurrentPageScreenState extends State<CurrentPageScreen> {
  bool _loading = false;
  String _status = 'Scan the active webpage to find publicly visible email addresses.';
  String _pageTitle = '';
  String _pageUrl = '';
  List<ExtractedEmail> _emails = [];

  Future<void> _scanPage() async {
    setState(() {
      _loading = true;
      _status = 'Scanning visible page text and mailto links…';
      _emails = [];
    });
    try {
      final raw = (await extractCurrentPage().toDart).toDart;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final results = (data['emails'] as List<dynamic>? ?? [])
          .map((item) => ExtractedEmail.fromJson(item as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        _pageTitle = data['title'] as String? ?? '';
        _pageUrl = data['url'] as String? ?? '';
        _emails = results;
        _status = results.isEmpty
            ? 'No email addresses were found in the visible page text or mailto links.'
            : 'Found ${results.length} unique email address${results.length == 1 ? '' : 'es'}.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _status = error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.alternate_email, color: Color(0xFF27C8B5), size: 27),
                    SizedBox(width: 9),
                    Text('BRANDIT PUNCHING',
                        style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1)),
                    Spacer(),
                    Text('M1', style: TextStyle(color: Colors.white38, fontSize: 11)),
                  ],
                ),
                const SizedBox(height: 24),
                const Text('Find the right\ncontact.',
                    style: TextStyle(fontSize: 27, fontWeight: FontWeight.w800, height: 1.08)),
                const SizedBox(height: 9),
                const Text(
                  'Extract email addresses visible on the webpage you are viewing.',
                  style: TextStyle(color: Colors.white60, fontSize: 12),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _loading ? null : _scanPage,
                    icon: _loading
                        ? const SizedBox(
                            width: 15, height: 15,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.travel_explore, size: 18),
                    label: Text(_loading ? 'Scanning page…' : 'Extract current page'),
                  ),
                ),
                const SizedBox(height: 13),
                Text(_status, style: const TextStyle(color: Colors.white70, fontSize: 11)),
                if (_pageTitle.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  Text(_pageTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                  Text(_pageUrl,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white38, fontSize: 10)),
                ],
                const SizedBox(height: 10),
                const Divider(color: Colors.white12, height: 1),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Text('EXTRACTED EMAILS',
                        style: TextStyle(fontSize: 10, letterSpacing: 1, color: Colors.white54)),
                    const Spacer(),
                    Text('${_emails.length}',
                        style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF27C8B5))),
                  ],
                ),
                const SizedBox(height: 5),
                Expanded(
                  child: _emails.isEmpty
                      ? const Center(
                          child: Text('Your extracted addresses will appear here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white30, fontSize: 11)))
                      : ListView.separated(
                          itemCount: _emails.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: Colors.white10),
                          itemBuilder: (context, index) {
                            final item = _emails[index];
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.email,
                                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 3),
                                  Text(item.sources.join(' • '),
                                      style: const TextStyle(fontSize: 10, color: Colors.white38)),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      );
}

class ExtractedEmail {
  const ExtractedEmail({required this.email, required this.sources});

  final String email;
  final List<String> sources;

  factory ExtractedEmail.fromJson(Map<String, dynamic> json) => ExtractedEmail(
        email: json['email'] as String,
        sources: (json['sources'] as List<dynamic>? ?? const []).cast<String>(),
      );
}
