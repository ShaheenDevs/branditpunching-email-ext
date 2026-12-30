import 'dart:js_interop';
import 'dart:convert';
import 'package:flutter/material.dart';

@JS('brandit.getSaved')
external JSPromise<JSString> getSaved();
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
      colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF27C8B5), brightness: Brightness.dark),
      scaffoldBackgroundColor: const Color(0xFF0B1115),
      useMaterial3: true,
    ),
    home: const FoundationScreen(),
  );
}

class FoundationScreen extends StatefulWidget {
  const FoundationScreen({super.key});
  @override
  State<FoundationScreen> createState() => _FoundationScreenState();
}

class _FoundationScreenState extends State<FoundationScreen> {
  bool loading = false;
  String message = 'Ready to extract publicly visible email addresses.';
  List<String> emails = [];

  Future<void> extract() async {
    setState(() { loading = true; message = 'Scanning current webpage…'; });
    try {
      final raw = (await extractCurrentPage().toDart).toDart;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      setState(() {
        emails = (data['emails'] as List? ?? []).cast<String>();
        message = '${emails.length} unique email address(es) found.';
      });
    } catch (error) {
      setState(() => message = 'Could not scan this tab. Open a regular website and try again.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Row(children: [
            Icon(Icons.alternate_email, color: Color(0xFF27C8B5), size: 28),
            SizedBox(width: 10),
            Text('BRANDIT PUNCHING', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1)),
          ]),
          const SizedBox(height: 26),
          const Text('Email intelligence,\nmade simple.', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.1)),
          const SizedBox(height: 10),
          const Text('Find publicly visible email addresses on the webpage you are viewing.', style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: loading ? null : extract,
              icon: loading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.bolt),
              label: Text(loading ? 'Scanning…' : 'Extract current page'),
            ),
          ),
          const SizedBox(height: 14),
          Text(message, style: const TextStyle(color: Colors.white60)),
          const SizedBox(height: 12),
          Expanded(
            child: emails.isEmpty
              ? const Center(child: Text('Your results will appear here.', style: TextStyle(color: Colors.white38)))
              : ListView.builder(
                  itemCount: emails.length,
                  itemBuilder: (context, index) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.mail_outline, color: Color(0xFF27C8B5)),
                    title: Text(emails[index], style: const TextStyle(fontSize: 12)),
                  ),
                ),
          ),
        ]),
      ),
    ),
  );
}
