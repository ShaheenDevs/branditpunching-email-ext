import 'dart:convert';
import 'dart:js_interop';
import 'package:flutter/material.dart';

@JS('brandit.prepareSearch')
external JSPromise<JSString> prepareSearch(JSString raw);
@JS('brandit.getSearchJobs')
external JSPromise<JSString> getSearchJobs();
@JS('brandit.runSearchJob')
external JSPromise<JSString> runSearchJob(JSString id);
@JS('brandit.saveSearchJob')
external JSPromise<JSString> saveSearchJob(JSString id);
@JS('brandit.retrySearchJob')
external JSPromise<JSString> retrySearchJob(JSString id);
@JS('brandit.getContactLists')
external JSPromise<JSString> getContactLists();
@JS('brandit.renameContactList')
external JSPromise<JSString> renameContactList(JSString raw);
@JS('brandit.deleteContactList')
external JSPromise<JSString> deleteContactList(JSString name);

const _accent = Color(0xFF27C8B5);
const _panel = Color(0xFF121C22);

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  final _urls = TextEditingController();
  final _list = TextEditingController(text: 'New leads');
  final _domain = TextEditingController();
  final _selected = <String>{'websites'};
  List<Map<String,dynamic>> _jobs = [];
  List<Map<String,dynamic>> _lists = [];
  bool _busy = false;
  bool _pauseRequested = false;
  String _message = 'Search jobs are stored locally in this browser.';
  static const _providers = [
    ('websites','Public websites','Ready','Scan public URLs you provide.'),
    ('google','Google','Needs API','Requires an approved search API integration.'),
    ('youtube','YouTube','Needs API','Requires authorized YouTube API access.'),
    ('reddit','Reddit','Needs API','Requires approved Reddit API access.'),
    ('instagram','Instagram','Unavailable','No approved provider is configured.'),
  ];

  @override
  void initState() { super.initState(); _refresh(); }
  @override
  void dispose() { _query.dispose(); _urls.dispose(); _list.dispose(); _domain.dispose(); super.dispose(); }

  Future<void> _refresh() async {
    try {
      final jobs = jsonDecode((await getSearchJobs().toDart).toDart) as List<dynamic>;
      final lists = jsonDecode((await getContactLists().toDart).toDart) as List<dynamic>;
      if (mounted) setState(() { _jobs = jobs.cast<Map<String,dynamic>>(); _lists = lists.cast<Map<String,dynamic>>(); });
    } catch (e) { if (mounted) setState(() => _message = 'Could not load search workspace: $e'); }
  }

  Future<void> _start() async {
    final urls = _urls.text.split(RegExp(r'[\r\n,]+')).map((e)=>e.trim()).where((e)=>e.isNotEmpty).toList();
    if (_query.text.trim().isEmpty) { _notify('Enter a search query first.', true); return; }
    if (!_selected.contains('websites')) { _notify('Select Public websites to run the available provider. Other providers need API configuration.', true); return; }
    if (urls.isEmpty) { _notify('Add public website URLs to scan. The query is saved as search context; it is not sent to an external search engine.', true); return; }
    setState(()=>_busy=true);
    try {
      final raw = jsonEncode({'query':_query.text.trim(),'urls':urls,'platforms':_selected.toList(),'listName':_list.text.trim(),'filters':{'domain':_domain.text.trim()}});
      await prepareSearch(raw.toJS).toDart;
      await _refresh();
      if (mounted) _notify('Search job created. Use Run / resume to process its pages.');
    } catch(e) { if (mounted) _notify(e.toString(), true); }
    finally { if (mounted) setState(()=>_busy=false); }
  }

  Future<void> _run(Map<String,dynamic> job) async {
    final id = job['id'] as String;
    _pauseRequested = false;
    setState(()=>_busy=true);
    try {
      Map<String,dynamic> latest = job;
      while (mounted) {
        final raw = (await runSearchJob(id.toJS).toDart).toDart;
        final updated = jsonDecode(raw) as Map<String,dynamic>;
        latest = updated;
        await _refresh();
        if (_pauseRequested) { _message = 'Paused safely at page ${updated['nextIndex']}. Your checkpoint is saved.'; break; }
        if ((updated['status'] == 'completed') || (updated['nextIndex'] as int? ?? 0) >= (updated['urls'] as List? ?? []).length) break;
        if (!mounted) return;
        setState(()=>_message = 'Processed ${updated['nextIndex']} / ${(updated['urls'] as List).length} pages. Checkpoint saved; continuing…');
      }
      final wasPaused = _pauseRequested;
      _pauseRequested = false;
      if (mounted) _notify(wasPaused ? 'Search paused safely at the saved checkpoint.' : 'Search job finished. Results: ${(latest['records'] as List? ?? []).length} unique emails.');
    } catch(e) { if (mounted) _notify('Search paused safely: $e', true); }
    finally { if (mounted) { setState(()=>_busy=false); await _refresh(); } }
  }

  Future<void> _retry(Map<String,dynamic> job) async {
    setState(()=>_busy=true);
    try {
      final raw=(await retrySearchJob((job['id'] as String).toJS).toDart).toDart;
      final updated=jsonDecode(raw) as Map<String,dynamic>;
      if(mounted) _notify('Retry complete. Remaining failed pages: ${(updated['errors'] as List? ?? []).length}.');
    } catch(e) { if(mounted) _notify('Retry failed: $e',true); }
    finally { if(mounted) {setState(()=>_busy=false); await _refresh();} }
  }

  void _pause() {
    _pauseRequested = true;
    setState(()=>_message='Pause requested. Finishing the current page before stopping…');
  }

  Future<void> _save(Map<String,dynamic> job) async {
    try {
      final result=jsonDecode((await saveSearchJob((job['id'] as String).toJS).toDart).toDart) as Map<String,dynamic>;
      await _refresh();
      if(mounted) _notify('Saved contacts into "${result['listName']}".');
    } catch(e) { if(mounted) _notify('Could not save results: $e',true); }
  }

  Future<void> _manageList(Map<String,dynamic> list) async {
    final controller=TextEditingController(text:list['name'] as String);
    final name=await showDialog<String>(context:context,builder:(context)=>AlertDialog(
      title: const Text('Rename contact list'),
      content: TextField(controller:controller, autofocus:true, decoration:const InputDecoration(hintText:'List name')),
      actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),FilledButton(onPressed:()=>Navigator.pop(context,controller.text.trim()),child:const Text('Rename'))],
    ));
    controller.dispose();
    if(name==null || name.isEmpty) return;
    try { await renameContactList(jsonEncode({'oldName':list['name'],'newName':name}).toJS).toDart; await _refresh(); }
    catch(e){if(mounted)_notify('Rename failed: $e',true);}
  }

  Future<void> _deleteList(Map<String,dynamic> list) async {
    try { await deleteContactList((list['name'] as String).toJS).toDart; await _refresh(); }
    catch(e){if(mounted)_notify('Could not remove list: $e',true);}
  }

  void _notify(String text,[bool error=false]) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(text),backgroundColor:error?const Color(0xFF8E3B46):const Color(0xFF173D3A)));
  }

  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Padding(padding:EdgeInsets.fromLTRB(17,12,17,8),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Search leads.',style:TextStyle(fontSize:24,fontWeight:FontWeight.w800)),
      SizedBox(height:5),Text('Create a discovery job, select providers and save contacts into named lists.',style:TextStyle(color:Colors.white54,fontSize:11)),
    ])),
    Expanded(child:ListView(padding:const EdgeInsets.fromLTRB(16,4,16,20),children:[
      TextField(controller:_query,decoration:const InputDecoration(labelText:'Search query',hintText:'e.g. software houses in Dubai')),
      const SizedBox(height:10),
      const Text('PLATFORMS',style:TextStyle(fontSize:10,fontWeight:FontWeight.w800,letterSpacing:1,color:Colors.white54)),
      const SizedBox(height:6),
      ..._providers.map((p)=>Container(margin:const EdgeInsets.only(bottom:6),decoration:BoxDecoration(color:_panel,borderRadius:BorderRadius.circular(10)),child:CheckboxListTile(
        dense:true, value:_selected.contains(p.$1), onChanged:p.$3=='Ready'? (v)=>setState(()=>v==true?_selected.add(p.$1):_selected.remove(p.$1)):null,
        activeColor:_accent,title:Text(p.$2,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
        subtitle:Text('${p.$3} • ${p.$4}',style:const TextStyle(fontSize:9,color:Colors.white54)),
      ))),
      const SizedBox(height:6),
      TextField(controller:_urls,minLines:3,maxLines:5,decoration:const InputDecoration(labelText:'Public website URLs',hintText:'https://example.com/contact\nhttps://another-site.com/about',alignLabelWithHint:true)),
      const SizedBox(height:8),
      TextField(controller:_domain,decoration:const InputDecoration(labelText:'Optional domain filter',hintText:'example.com')),
      const SizedBox(height:8),
      TextField(controller:_list,decoration:const InputDecoration(labelText:'Save results into list',hintText:'New leads')),
      const SizedBox(height:10),
      SizedBox(height:44,child:FilledButton.icon(onPressed:_busy?null:_start,icon:const Icon(Icons.search),label:const Text('Create search job'))),
      const SizedBox(height:8),
      Text(_message,style:const TextStyle(fontSize:10,color:Colors.white54)),
      const SizedBox(height:18),
      Row(children:[const Expanded(child:Text('SEARCH HISTORY',style:TextStyle(fontSize:10,fontWeight:FontWeight.w800,letterSpacing:1,color:Colors.white54))),IconButton(onPressed:_refresh,icon:const Icon(Icons.refresh,size:17))]),
      if(_jobs.isEmpty) const Text('No search jobs yet.',style:TextStyle(color:Colors.white38,fontSize:11)),
      ..._jobs.map((job)=>Container(margin:const EdgeInsets.only(bottom:8),padding:const EdgeInsets.all(11),decoration:BoxDecoration(color:_panel,borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(job['query']?.toString()??'Untitled search',style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
        const SizedBox(height:4),
        Text('${job['status']} • ${job['nextIndex']}/${(job['urls'] as List? ?? []).length} pages • ${(job['records'] as List? ?? []).length} unique emails',style:const TextStyle(fontSize:9,color:Colors.white54)),
        const SizedBox(height:8),
        Row(children:[
          Expanded(child:OutlinedButton(onPressed:_busy || job['status']=='completed'?null:()=>_run(job),child:Text(job['nextIndex']==0?'Run job':'Resume'))),
          const SizedBox(width:5),
          if(_busy) Expanded(child:OutlinedButton(onPressed:_pause,child:const Text('Pause'))),
          if((job['errors'] as List? ?? []).isNotEmpty) Expanded(child:OutlinedButton(onPressed:_busy?null:()=>_retry(job),child:const Text('Retry'))),
          const SizedBox(width:5),
          Expanded(child:FilledButton(onPressed:(job['records'] as List? ?? []).isEmpty?null:()=>_save(job),child:const Text('Save'))),
        ]),
        if((job['errors'] as List? ?? []).isNotEmpty) Text('${(job['errors'] as List).length} page errors',style:const TextStyle(color:Colors.orangeAccent,fontSize:9)),
      ]))),
      const SizedBox(height:12),
      const Text('CONTACT LISTS',style:TextStyle(fontSize:10,fontWeight:FontWeight.w800,letterSpacing:1,color:Colors.white54)),
      if(_lists.isEmpty) const Padding(padding:EdgeInsets.only(top:8),child:Text('Lists appear after you save a search job.',style:TextStyle(color:Colors.white38,fontSize:10))),
      ..._lists.map((list)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(list['name'].toString(),style:const TextStyle(fontSize:11)),subtitle:Text('${list['count']} contacts',style:const TextStyle(fontSize:9,color:Colors.white54)),trailing:PopupMenuButton<String>(onSelected:(v)=>v=='rename'?_manageList(list):_deleteList(list),itemBuilder:(_)=>const [PopupMenuItem(value:'rename',child:Text('Rename')),PopupMenuItem(value:'delete',child:Text('Remove list membership'))]))),
    ])),
  ]);
}
