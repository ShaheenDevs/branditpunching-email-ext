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
@JS('brandit.grantSearchPermissions')
external JSPromise<JSString> grantSearchPermissions(JSString id);
@JS('brandit.retrySearchJob')
external JSPromise<JSString> retrySearchJob(JSString id);
@JS('brandit.getProviderSettings')
external JSPromise<JSString> getProviderSettings();
@JS('brandit.saveProviderSettings')
external JSPromise<JSString> saveProviderSettings(JSString raw);
@JS('brandit.getContactLists')
external JSPromise<JSString> getContactLists();
@JS('brandit.getContactsForList')
external JSPromise<JSString> getContactsForList(JSString name);
@JS('brandit.exportCsv')
external JSPromise<JSString> exportCsv(JSString raw);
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
  final _googleKey = TextEditingController();
  final _googleCx = TextEditingController();
  final _youtubeKey = TextEditingController();
  final _redditToken = TextEditingController();
  final _instagramToken = TextEditingController();
  final _instagramUserId = TextEditingController();
  final _selected = <String>{'websites'};
  List<Map<String,dynamic>> _jobs = [];
  List<Map<String,dynamic>> _lists = [];
  bool _busy = false;
  bool _pauseRequested = false;
  bool _settingsBusy = false;
  bool _showSettings = false;
  String _message = 'Search jobs are stored locally in this browser.';
  static const _providers = [
    ('websites','Public websites','Ready','Scan public URLs you provide.'),
    ('google','Google','API key','Programmable Search Engine API key + Search Engine ID.'),
    ('youtube','YouTube','API key','YouTube Data API v3 key.'),
    ('reddit','Reddit','OAuth token','Reddit OAuth access token.'),
    ('instagram','Instagram','Graph API','Business/Creator account ID + access token; query must be a hashtag.'),
  ];

  @override
  void initState() { super.initState(); _refresh(); }
  @override
  void dispose() { _query.dispose(); _urls.dispose(); _list.dispose(); _domain.dispose(); _googleKey.dispose(); _googleCx.dispose(); _youtubeKey.dispose(); _redditToken.dispose(); _instagramToken.dispose(); _instagramUserId.dispose(); super.dispose(); }

  Future<void> _refresh() async {
    try {
      final settings = jsonDecode((await getProviderSettings().toDart).toDart) as Map<String,dynamic>;
      _googleKey.text = settings['googleApiKey']?.toString() ?? '';
      _googleCx.text = settings['googleCx']?.toString() ?? '';
      _youtubeKey.text = settings['youtubeApiKey']?.toString() ?? '';
      _redditToken.text = settings['redditAccessToken']?.toString() ?? '';
      _instagramToken.text = settings['instagramAccessToken']?.toString() ?? '';
      _instagramUserId.text = settings['instagramUserId']?.toString() ?? '';
      final jobs = jsonDecode((await getSearchJobs().toDart).toDart) as List<dynamic>;
      final lists = jsonDecode((await getContactLists().toDart).toDart) as List<dynamic>;
      if (mounted) setState(() { _jobs = jobs.cast<Map<String,dynamic>>(); _lists = lists.cast<Map<String,dynamic>>(); });
    } catch (e) { if (mounted) setState(() => _message = 'Could not load search workspace: $e'); }
  }

  Future<void> _saveSettings() async {
    setState(()=>_settingsBusy=true);
    try {
      await saveProviderSettings(jsonEncode({
        'googleApiKey':_googleKey.text.trim(),'googleCx':_googleCx.text.trim(),
        'youtubeApiKey':_youtubeKey.text.trim(),'redditAccessToken':_redditToken.text.trim(),
        'instagramAccessToken':_instagramToken.text.trim(),'instagramUserId':_instagramUserId.text.trim(),
      }).toJS).toDart;
      if(mounted) _notify('Provider credentials saved locally in this Chrome profile.');
    } catch(e) { if(mounted) _notify('Could not save provider settings: $e',true); }
    finally { if(mounted) setState(()=>_settingsBusy=false); }
  }

  Future<void> _start() async {
    final urls = _urls.text.split(RegExp(r'[\r\n,]+')).map((e)=>e.trim()).where((e)=>e.isNotEmpty).toList();
    if (_query.text.trim().isEmpty) { _notify('Enter a search query first.', true); return; }
    if (_selected.isEmpty) { _notify('Select at least one provider.', true); return; }
    if (urls.isEmpty && !_selected.any((value)=>value!='websites')) { _notify('Add public website URLs or select an API-backed provider.', true); return; }
    setState(()=>_busy=true);
    try {
      final settings=jsonDecode((await getProviderSettings().toDart).toDart) as Map<String,dynamic>;
      if(_selected.contains('google') && ((settings['googleApiKey']??'').toString().isEmpty || (settings['googleCx']??'').toString().isEmpty)) throw Exception('Configure the Google API key and Search Engine ID first.');
      if(_selected.contains('youtube') && (settings['youtubeApiKey']??'').toString().isEmpty) throw Exception('Configure the YouTube Data API key first.');
      if(_selected.contains('reddit') && (settings['redditAccessToken']??'').toString().isEmpty) throw Exception('Configure a Reddit OAuth access token first.');
      if(_selected.contains('instagram') && ((settings['instagramAccessToken']??'').toString().isEmpty || (settings['instagramUserId']??'').toString().isEmpty)) throw Exception('Configure the Instagram Graph API token and account ID first.');
      final instagramTag=_query.text.trim().replaceFirst('#','');
      if(_selected.contains('instagram') && !RegExp(r'^[A-Za-z0-9_]+
      await _refresh();
      if (mounted) _notify('Search job created. Run it to discover results and scan their public pages.');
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
        final noUrlsLeft = (updated['nextIndex'] as int? ?? 0) >= (updated['urls'] as List? ?? []).length;
        if (updated['status'] == 'completed' || updated['status'] == 'permission_required' || (noUrlsLeft && (updated['providerErrors'] as Map? ?? {}).isNotEmpty)) break;
        if (!mounted) return;
        setState(()=>_message = 'Processed ${updated['nextIndex']} / ${(updated['urls'] as List).length} pages. Checkpoint saved; continuing…');
      }
      final wasPaused = _pauseRequested;
      _pauseRequested = false;
      if (mounted) _notify(wasPaused ? 'Search paused safely at the saved checkpoint.' : (latest['status']=='permission_required' ? 'Grant access to the discovered websites, then resume the job.' : ((latest['providerErrors'] as Map? ?? {}).isNotEmpty ? 'Some providers need attention. Review errors and resume to retry.' : 'Search job finished. Results: ${(latest['records'] as List? ?? []).length} unique emails.')));
    } catch(e) { if (mounted) _notify('Search paused safely: $e', true); }
    finally { if (mounted) { setState(()=>_busy=false); await _refresh(); } }
  }

  Future<void> _grantPermissions(Map<String,dynamic> job) async {
    setState(()=>_busy=true);
    try {
      await grantSearchPermissions((job['id'] as String).toJS).toDart;
      await _refresh();
      if(mounted) await _run(job);
    } catch(e) { if(mounted) _notify('Site access was not granted: $e',true); }
    finally { if(mounted) setState(()=>_busy=false); }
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

  Future<void> _exportList(Map<String,dynamic> list) async {
    try {
      final raw=(await getContactsForList((list['name'] as String).toJS).toDart).toDart;
      final contacts=jsonDecode(raw) as List<dynamic>;
      if(contacts.isEmpty){if(mounted)_notify('This list has no contacts.',true);return;}
      await exportCsv(jsonEncode(contacts).toJS).toDart;
      if(mounted)_notify('Exported ${contacts.length} contacts from ${list['name']}.');
    } catch(e){if(mounted)_notify('List export failed: $e',true);}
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
        dense:true, value:_selected.contains(p.$1), onChanged:(v)=>setState(()=>v==true?_selected.add(p.$1):_selected.remove(p.$1)),
        activeColor:_accent,title:Text(p.$2,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
        subtitle:Text('${p.$3} • ${p.$4}',style:const TextStyle(fontSize:9,color:Colors.white54)),
      ))),
      const SizedBox(height:6),
      Container(decoration:BoxDecoration(color:_panel,borderRadius:BorderRadius.circular(11)),child:Column(children:[
        ListTile(dense:true,title:const Text('API PROVIDER SETTINGS',style:TextStyle(fontSize:10,fontWeight:FontWeight.w800,letterSpacing:1)),subtitle:const Text('Credentials are stored locally in Chrome storage.',style:TextStyle(fontSize:9,color:Colors.white54)),trailing:IconButton(onPressed:()=>setState(()=>_showSettings=!_showSettings),icon:Icon(_showSettings?Icons.expand_less:Icons.expand_more))),
        if(_showSettings) Padding(padding:const EdgeInsets.fromLTRB(10,0,10,12),child:Column(children:[
          TextField(controller:_googleKey,obscureText:true,decoration:const InputDecoration(labelText:'Google API key')),
          TextField(controller:_googleCx,decoration:const InputDecoration(labelText:'Google Programmable Search Engine ID (cx)')),
          TextField(controller:_youtubeKey,obscureText:true,decoration:const InputDecoration(labelText:'YouTube Data API key')),
          TextField(controller:_redditToken,obscureText:true,decoration:const InputDecoration(labelText:'Reddit OAuth access token')),
          TextField(controller:_instagramToken,obscureText:true,decoration:const InputDecoration(labelText:'Instagram Graph API access token')),
          TextField(controller:_instagramUserId,decoration:const InputDecoration(labelText:'Instagram Business/Creator account ID')),
          const SizedBox(height:8),
          SizedBox(width:double.infinity,child:OutlinedButton(onPressed:_settingsBusy?null:_saveSettings,child:Text(_settingsBusy?'Saving…':'Save API settings'))),
          const Text('API credentials are visible to anyone with access to this Chrome profile or extension storage. Use restricted keys and revoke them if exposed.',style:TextStyle(fontSize:9,color:Colors.orangeAccent)),
        ])),
      ])),
      const SizedBox(height:6),
      TextField(controller:_urls,minLines:3,maxLines:5,decoration:const InputDecoration(labelText:'Optional public website URLs',hintText:'https://example.com/contact\nhttps://another-site.com/about',alignLabelWithHint:true)),
      const SizedBox(height:8),
      TextField(controller:_domain,decoration:const InputDecoration(labelText:'Optional domain filter',hintText:'example.com (also filters API results)')),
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
        if((job['providerState'] as Map? ?? {}).isNotEmpty) Text('Providers: ${(job['providerState'] as Map).entries.map((e)=>'${e.key}: ${(e.value as Map)['done']==true?'done':'in progress'}').join(' • ')}',style:const TextStyle(fontSize:9,color:Colors.white54)),
        if((job['providerErrors'] as Map? ?? {}).isNotEmpty) Text('Provider errors: ${(job['providerErrors'] as Map).entries.map((e)=>'${e.key}: ${e.value}').join(' • ')}',style:const TextStyle(fontSize:9,color:Colors.orangeAccent)),
        const SizedBox(height:8),
        Row(children:[
          if(job['status']=='permission_required') Expanded(child:OutlinedButton(onPressed:_busy?null:()=>_grantPermissions(job),child:const Text('Grant site access'))),
          if(job['status']!='permission_required') Expanded(child:OutlinedButton(onPressed:_busy || job['status']=='completed'?null:()=>_run(job),child:Text(job['nextIndex']==0?'Run job':'Resume'))),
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
      ..._lists.map((list)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(list['name'].toString(),style:const TextStyle(fontSize:11)),subtitle:Text('${list['count']} contacts',style:const TextStyle(fontSize:9,color:Colors.white54)),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='rename'){_manageList(list);}else if(v=='export'){_exportList(list);}else{_deleteList(list);}},itemBuilder:(_)=>const [PopupMenuItem(value:'export',child:Text('Export CSV')),PopupMenuItem(value:'rename',child:Text('Rename')),PopupMenuItem(value:'delete',child:Text('Remove list membership'))]))),
    ])),
  ]);
}
).hasMatch(instagramTag)) throw Exception('Instagram search requires one hashtag, such as #marketing.');
      final raw = jsonEncode({'query':_query.text.trim(),'urls':urls,'platforms':_selected.toList(),'listName':_list.text.trim(),'filters':{'domain':_domain.text.trim()}});
      await prepareSearch(raw.toJS).toDart;
      await _refresh();
      if (mounted) _notify('Search job created. Run it to discover results and scan their public pages.');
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
        final noUrlsLeft = (updated['nextIndex'] as int? ?? 0) >= (updated['urls'] as List? ?? []).length;
        if (updated['status'] == 'completed' || updated['status'] == 'permission_required' || (noUrlsLeft && (updated['providerErrors'] as Map? ?? {}).isNotEmpty)) break;
        if (!mounted) return;
        setState(()=>_message = 'Processed ${updated['nextIndex']} / ${(updated['urls'] as List).length} pages. Checkpoint saved; continuing…');
      }
      final wasPaused = _pauseRequested;
      _pauseRequested = false;
      if (mounted) _notify(wasPaused ? 'Search paused safely at the saved checkpoint.' : (latest['status']=='permission_required' ? 'Grant access to the discovered websites, then resume the job.' : ((latest['providerErrors'] as Map? ?? {}).isNotEmpty ? 'Some providers need attention. Review errors and resume to retry.' : 'Search job finished. Results: ${(latest['records'] as List? ?? []).length} unique emails.')));
    } catch(e) { if (mounted) _notify('Search paused safely: $e', true); }
    finally { if (mounted) { setState(()=>_busy=false); await _refresh(); } }
  }

  Future<void> _grantPermissions(Map<String,dynamic> job) async {
    setState(()=>_busy=true);
    try {
      await grantSearchPermissions((job['id'] as String).toJS).toDart;
      await _refresh();
      if(mounted) await _run(job);
    } catch(e) { if(mounted) _notify('Site access was not granted: $e',true); }
    finally { if(mounted) setState(()=>_busy=false); }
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

  Future<void> _exportList(Map<String,dynamic> list) async {
    try {
      final raw=(await getContactsForList((list['name'] as String).toJS).toDart).toDart;
      final contacts=jsonDecode(raw) as List<dynamic>;
      if(contacts.isEmpty){if(mounted)_notify('This list has no contacts.',true);return;}
      await exportCsv(jsonEncode(contacts).toJS).toDart;
      if(mounted)_notify('Exported ${contacts.length} contacts from ${list['name']}.');
    } catch(e){if(mounted)_notify('List export failed: $e',true);}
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
        dense:true, value:_selected.contains(p.$1), onChanged:(v)=>setState(()=>v==true?_selected.add(p.$1):_selected.remove(p.$1)),
        activeColor:_accent,title:Text(p.$2,style:const TextStyle(fontSize:12,fontWeight:FontWeight.w700)),
        subtitle:Text('${p.$3} • ${p.$4}',style:const TextStyle(fontSize:9,color:Colors.white54)),
      ))),
      const SizedBox(height:6),
      Container(decoration:BoxDecoration(color:_panel,borderRadius:BorderRadius.circular(11)),child:Column(children:[
        ListTile(dense:true,title:const Text('API PROVIDER SETTINGS',style:TextStyle(fontSize:10,fontWeight:FontWeight.w800,letterSpacing:1)),subtitle:const Text('Credentials are stored locally in Chrome storage.',style:TextStyle(fontSize:9,color:Colors.white54)),trailing:IconButton(onPressed:()=>setState(()=>_showSettings=!_showSettings),icon:Icon(_showSettings?Icons.expand_less:Icons.expand_more))),
        if(_showSettings) Padding(padding:const EdgeInsets.fromLTRB(10,0,10,12),child:Column(children:[
          TextField(controller:_googleKey,obscureText:true,decoration:const InputDecoration(labelText:'Google API key')),
          TextField(controller:_googleCx,decoration:const InputDecoration(labelText:'Google Programmable Search Engine ID (cx)')),
          TextField(controller:_youtubeKey,obscureText:true,decoration:const InputDecoration(labelText:'YouTube Data API key')),
          TextField(controller:_redditToken,obscureText:true,decoration:const InputDecoration(labelText:'Reddit OAuth access token')),
          TextField(controller:_instagramToken,obscureText:true,decoration:const InputDecoration(labelText:'Instagram Graph API access token')),
          TextField(controller:_instagramUserId,decoration:const InputDecoration(labelText:'Instagram Business/Creator account ID')),
          const SizedBox(height:8),
          SizedBox(width:double.infinity,child:OutlinedButton(onPressed:_settingsBusy?null:_saveSettings,child:Text(_settingsBusy?'Saving…':'Save API settings'))),
          const Text('API credentials are visible to anyone with access to this Chrome profile or extension storage. Use restricted keys and revoke them if exposed.',style:TextStyle(fontSize:9,color:Colors.orangeAccent)),
        ])),
      ])),
      const SizedBox(height:6),
      TextField(controller:_urls,minLines:3,maxLines:5,decoration:const InputDecoration(labelText:'Optional public website URLs',hintText:'https://example.com/contact\nhttps://another-site.com/about',alignLabelWithHint:true)),
      const SizedBox(height:8),
      TextField(controller:_domain,decoration:const InputDecoration(labelText:'Optional domain filter',hintText:'example.com (also filters API results)')),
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
        if((job['providerState'] as Map? ?? {}).isNotEmpty) Text('Providers: ${(job['providerState'] as Map).entries.map((e)=>'${e.key}: ${(e.value as Map)['done']==true?'done':'in progress'}').join(' • ')}',style:const TextStyle(fontSize:9,color:Colors.white54)),
        if((job['providerErrors'] as Map? ?? {}).isNotEmpty) Text('Provider errors: ${(job['providerErrors'] as Map).entries.map((e)=>'${e.key}: ${e.value}').join(' • ')}',style:const TextStyle(fontSize:9,color:Colors.orangeAccent)),
        const SizedBox(height:8),
        Row(children:[
          if(job['status']=='permission_required') Expanded(child:OutlinedButton(onPressed:_busy?null:()=>_grantPermissions(job),child:const Text('Grant site access'))),
          if(job['status']!='permission_required') Expanded(child:OutlinedButton(onPressed:_busy || job['status']=='completed'?null:()=>_run(job),child:Text(job['nextIndex']==0?'Run job':'Resume'))),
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
      ..._lists.map((list)=>ListTile(dense:true,contentPadding:EdgeInsets.zero,title:Text(list['name'].toString(),style:const TextStyle(fontSize:11)),subtitle:Text('${list['count']} contacts',style:const TextStyle(fontSize:9,color:Colors.white54)),trailing:PopupMenuButton<String>(onSelected:(v){if(v=='rename'){_manageList(list);}else if(v=='export'){_exportList(list);}else{_deleteList(list);}},itemBuilder:(_)=>const [PopupMenuItem(value:'export',child:Text('Export CSV')),PopupMenuItem(value:'rename',child:Text('Rename')),PopupMenuItem(value:'delete',child:Text('Remove list membership'))]))),
    ])),
  ]);
}
