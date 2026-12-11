// teacher_screens.dart - Dashboard, QR generator, students, subjects, reports, notes, notices
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:geolocator/geolocator.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'api.dart';
import 'student_screens.dart' show NoteTile;
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------- Dashboard
class TeacherDashboard extends StatelessWidget {
  const TeacherDashboard({super.key});

  @override
  Widget build(BuildContext context) => ApiView<Map>(
        load: () async => (await Api.I.get('/dashboard/teacher')) as Map,
        builder: (ctx, d, reload) {
          final week = d['last_7_days'] as List;
          final recent = d['recent'] as List;
          return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
            StatGrid([
              StatCard(icon: Icons.groups_outlined, value: '${d['total_students']}', label: 'Total Students'),
              StatCard(icon: Icons.menu_book_outlined, value: '${d['total_subjects']}', label: 'Total Subjects', color: const Color(0xFF3B82F6)),
              StatCard(icon: Icons.check_circle_outline, value: '${d['today_attendance']}', label: "Today's Attendance", color: kGreen),
              StatCard(icon: Icons.pie_chart_outline, value: '${d['attendance_percentage']}%', label: 'Attendance %', color: const Color(0xFF8B5CF6)),
            ]),
            const SizedBox(height: 16),
            SectionCard(title: 'Attendance by Subject', child: PctBarChart(d['by_subject'] as List)),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Last 7 Days',
              child: SizedBox(
                height: 180,
                child: LineChart(LineChartData(
                  minY: 0,
                  gridData: const FlGridData(drawVerticalLine: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 30)),
                    bottomTitles: AxisTitles(sideTitles: SideTitles(
                      showTitles: true, interval: 1, reservedSize: 24,
                      getTitlesWidget: (v, m) {
                        final i = v.toInt();
                        if (i < 0 || i >= week.length) return const SizedBox();
                        return Padding(padding: const EdgeInsets.only(top: 6), child: Text('${week[i]['label']}'.split(' ').first, style: const TextStyle(fontSize: 10)));
                      },
                    )),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: [for (var i = 0; i < week.length; i++) FlSpot(i.toDouble(), (week[i]['count'] as num).toDouble())],
                      isCurved: true, color: kOrange, barWidth: 3,
                      belowBarData: BarAreaData(show: true, color: kOrangeSoft),
                    ),
                  ],
                )),
              ),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Recent Attendance',
              child: recent.isEmpty
                  ? const EmptyState('No attendance yet')
                  : Column(children: [
                      for (final r in recent)
                        ListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text('${r['student']}'), subtitle: Text('${r['subject']} · ${fmtDate(r['date'])} ${r['time']}'),
                            trailing: const Icon(Icons.check_circle, color: kGreen, size: 18)),
                    ]),
            ),
          ]);
        },
      );
}

// ---------------------------------------------------------------- Generate QR
class GenerateQrScreen extends StatefulWidget { const GenerateQrScreen({super.key}); @override State<GenerateQrScreen> createState()=>_GenerateQrState(); }
class _GenerateQrState extends State<GenerateQrScreen>{
  List _subjects=[]; int? _subjectId; Map? _session; Map _live={'count':0,'total_students':0,'students':[]}; final _radius=TextEditingController(text:'100'); Timer? _poll; bool _loading=true;
  @override void initState(){super.initState();_load();}
  @override void dispose(){_poll?.cancel();_radius.dispose();super.dispose();}
  Future<void> _load()async{try{final x=await Api.I.get('/subjects') as List;setState(() { _subjects = x; _subjectId = x.isNotEmpty ? x.first['id'] as int : null; _loading = false; });_refresh();}catch(e){if(mounted){setState(()=>_loading=false);snack(context,Api.I.err(e),error:true);}}}
  Future<void> _refresh()async{if(_subjectId==null)return;try{final d=await Api.I.get('/attendance/subject/$_subjectId/today') as Map;if(mounted)setState(()=>_live=d);}catch(_){}}
  Future<void> _generate()async{if(_subjectId==null)return;try{final x=await Api.I.post('/attendance/qr/generate',{'subject_id':_subjectId}) as Map;setState(()=>_session=x);_poll?.cancel();_poll=Timer.periodic(const Duration(seconds:3),(_)=>_refresh());_refresh();}catch(e){if(mounted)snack(context,Api.I.err(e),error:true);}}
  Future<void> _disable()async{if(_session==null)return;try{await Api.I.post('/attendance/qr/${_session!['session_id']}/disable');setState(()=>_session=null);_poll?.cancel();snack(context,'Attendance disabled');}catch(e){snack(context,Api.I.err(e),error:true);}}
  Future<void> _geofence()async{if(_subjectId==null)return;try{final p=await Geolocator.getCurrentPosition(locationSettings:const LocationSettings(accuracy:LocationAccuracy.high));await Api.I.put('/subjects/$_subjectId/geofence',{'enabled':true,'latitude':p.latitude,'longitude':p.longitude,'radius_m':int.tryParse(_radius.text)??100});if(mounted)snack(context,'Geofence saved');}catch(e){if(mounted)snack(context,'Enable phone location and try again',error:true);}}
  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: kOrange));
    final students = _live['students'] as List;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SectionCard(
          title: 'Attendance QR',
          trailing: Text(
            _session == null ? 'Idle' : 'ACTIVE UNTIL DISABLED',
            style: TextStyle(color: _session == null ? kGrey : kGreen, fontWeight: FontWeight.w700, fontSize: 11),
          ),
          child: Column(
            children: [
              DropdownButtonFormField<int>(
                value: _subjectId,
                decoration: const InputDecoration(labelText: 'Subject'),
                items: [for (final s in _subjects) DropdownMenuItem<int>(value: s['id'] as int, child: Text('${s['name']} (${s['code']})'))],
                onChanged: (v) {
                  setState(() => _subjectId = v);
                  _refresh();
                },
              ),
              Row(
                children: [
                  Expanded(child: TextField(controller: _radius, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Geofence radius (m)'))),
                  const SizedBox(width: 10),
                  OutlinedButton(onPressed: _geofence, child: const Text('Set area')),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _session == null ? kBorder : kOrange, width: 2)),
                child: _session == null
                    ? const SizedBox(width: 220, height: 220, child: Center(child: Text('Choose a subject and\ntap Generate QR', textAlign: TextAlign.center, style: TextStyle(color: kGrey))))
                    : QrImageView(data: _session!['qr_data'] as String, size: 220),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: FilledButton.icon(onPressed: _generate, icon: const Icon(Icons.qr_code_2), label: Text(_session == null ? 'Generate QR' : 'Generate new QR'))),
                  const SizedBox(width: 8),
                  OutlinedButton(onPressed: _session == null ? null : _disable, child: const Text('Disable')),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Live Attendance',
          trailing: Text('${_live['count']}/${_live['total_students']}', style: const TextStyle(color: kOrange, fontWeight: FontWeight.w800, fontSize: 18)),
          child: students.isEmpty
              ? const EmptyState('Waiting for scans…')
              : Column(children: [for (final x in students) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('${x['name']}'), subtitle: Text('${x['roll_number']}'), trailing: Text('${x['time']}', style: const TextStyle(color: kGreen, fontSize: 12)))]),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Students
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});
  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  String _q = '';
  Key _k = UniqueKey();
  void _reload() => setState(() => _k = UniqueKey());

  static const _fields = [
    FieldSpec('name', 'Full name'), FieldSpec('roll_number', 'Roll number'), FieldSpec('email', 'Email', type: TextInputType.emailAddress),
    FieldSpec('department', 'Department'), FieldSpec('phone', 'Phone', type: TextInputType.phone),
  ];

  Future<void> _form([Map? s]) async {
    final v = await formDialog(context, s == null ? 'Add Student' : 'Edit Student', _fields, initial: s?.cast<String, dynamic>());
    if (v == null) return;
    try {
      s == null ? await Api.I.post('/students', v) : await Api.I.put('/students/${s['id']}', v);
      if (mounted) snack(context, s == null ? 'Student added (password = roll number)' : 'Student updated');
      _reload();
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  Future<void> _import() async {
    final pick = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'xlsm']);
    final path = pick?.files.single.path;
    if (path == null) return;
    try {
      final fd = FormData.fromMap({'file': await MultipartFile.fromFile(path, filename: pick!.files.single.name)});
      final r = await Api.I.post('/students/upload-excel', fd) as Map;
      if (mounted) snack(context, '${r['inserted']} imported, ${r['skipped']} skipped');
      _reload();
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  Future<void> _template() async {
    try {
      final p = await Api.I.download('/students/template', 'students_template.xlsx');
      await OpenFilex.open(p);
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(backgroundColor: kOrange, foregroundColor: Colors.white, onPressed: () => _form(), icon: const Icon(Icons.person_add), label: const Text('Add')),
        body: ApiView<List>(
          key: _k,
          load: () async => (await Api.I.get('/students')) as List,
          builder: (ctx, all, reload) {
            final list = all.where((s) => '${s['name']}${s['roll_number']}${s['email']}'.toLowerCase().contains(_q.toLowerCase())).toList();
            return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              TextField(onChanged: (v) => setState(() => _q = v), decoration: const InputDecoration(hintText: 'Search students…', prefixIcon: Icon(Icons.search))),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: _import, icon: const Icon(Icons.upload_file), label: const Text('Import Excel'))),
                const SizedBox(width: 10),
                Expanded(child: OutlinedButton.icon(onPressed: _template, icon: const Icon(Icons.download), label: const Text('Template'))),
              ]),
              const SizedBox(height: 12),
              if (list.isEmpty) const EmptyState('No students found', icon: Icons.groups_outlined),
              for (final s in list)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(backgroundColor: kOrange, child: Text('${s['name']}'.isEmpty ? '?' : '${s['name']}'[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                    title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${s['roll_number']} · ${s['department'] ?? ''}\n${s['email']}'),
                    isThreeLine: true,
                    trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      PctChip(s['attendance_percentage'] as num),
                      Expanded(child: PopupMenuButton<String>(
                        padding: EdgeInsets.zero,
                        onSelected: (v) async {
                          if (v == 'edit') { _form(s as Map); }
                          if (v == 'del' && await confirmDialog(context, 'Delete ${s['name']} and all their attendance?')) {
                            try { await Api.I.delete('/students/${s['id']}'); _reload(); } catch (e) { if (mounted) snack(context, Api.I.err(e), error: true); }
                          }
                        },
                        itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Edit')), PopupMenuItem(value: 'del', child: Text('Delete'))],
                      )),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------- Subjects
class SubjectsScreen extends StatefulWidget {
  const SubjectsScreen({super.key});
  @override
  State<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends State<SubjectsScreen> {
  Key _k = UniqueKey();
  void _reload() => setState(() => _k = UniqueKey());

  Future<void> _form([Map? s]) async {
    final v = await formDialog(context, s == null ? 'Add Subject' : 'Edit Subject',
        const [FieldSpec('name', 'Subject name'), FieldSpec('code', 'Code (e.g. CS301)'), FieldSpec('department', 'Department')], initial: s?.cast<String, dynamic>());
    if (v == null) return;
    try {
      s == null ? await Api.I.post('/subjects', v) : await Api.I.put('/subjects/${s['id']}', v);
      if (mounted) snack(context, s == null ? 'Subject added' : 'Subject updated');
      _reload();
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(backgroundColor: kOrange, foregroundColor: Colors.white, onPressed: () => _form(), icon: const Icon(Icons.add), label: const Text('Add Subject')),
        body: ApiView<List>(
          key: _k,
          load: () async => (await Api.I.get('/subjects')) as List,
          builder: (ctx, list, reload) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
            if (list.isEmpty) const EmptyState('No subjects yet', icon: Icons.menu_book_outlined),
            for (final s in list)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Container(padding: const EdgeInsets.all(10), decoration: BoxDecoration(color: kOrangeBg, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.menu_book, color: kOrange)),
                  title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${s['code']} · ${s['department'] ?? ''} · ${s['lectures']} lectures'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _form(s as Map)),
                    IconButton(icon: const Icon(Icons.delete_outline, color: kRed), onPressed: () async {
                      if (await confirmDialog(context, 'Delete "${s['name']}"? Its attendance, QR sessions and notes will also be removed.')) {
                        try { await Api.I.delete('/subjects/${s['id']}'); _reload(); } catch (e) { if (mounted) snack(context, Api.I.err(e), error: true); }
                      }
                    }),
                  ]),
                ),
              ),
          ]),
        ),
      );
}

// ---------------------------------------------------------------- Reports
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  Future<void> _export() async {
    try {
      snack(context, 'Preparing Excel report…');
      final p = await Api.I.download('/reports/export', 'attendance_report.xlsx');
      await OpenFilex.open(p);
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(width: double.infinity, child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)), onPressed: _export, icon: const Icon(Icons.table_chart), label: const Text('Export to Excel'))),
          ),
          const TabBar(labelColor: kOrange, indicatorColor: kOrange, unselectedLabelColor: kGrey, tabs: [Tab(text: 'By Subject'), Tab(text: 'By Student'), Tab(text: 'Monthly')]),
          Expanded(
            child: TabBarView(children: [
              ApiView<List>(
                load: () async => (await Api.I.get('/reports/by-subject')) as List,
                builder: (ctx, d, r) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                  SectionCard(title: 'Attendance % by Subject', child: PctBarChart(d)),
                  const SizedBox(height: 12),
                  for (final s in d)
                    Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text('${s['code']} · ${s['lectures']} lectures · ${s['present']} present'), trailing: PctChip(s['percentage'] as num))),
                ]),
              ),
              ApiView<List>(
                load: () async => (await Api.I.get('/reports/by-student')) as List,
                builder: (ctx, d, r) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                  if (d.isEmpty) const EmptyState('No students'),
                  for (final s in d)
                    Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(title: Text('${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text('${s['roll_number']} · ${s['attended']}/${s['lectures']} lectures'), trailing: PctChip(s['percentage'] as num))),
                ]),
              ),
              ApiView<List>(
                load: () async => (await Api.I.get('/reports/monthly')) as List,
                builder: (ctx, d, r) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
                  SectionCard(title: 'Monthly attendance %', child: PctBarChart(d, labelKey: 'month')),
                  const SizedBox(height: 12),
                  for (final m in d.where((m) => (m['lectures'] as num) > 0))
                    Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(title: Text('${m['month']}'), subtitle: Text('${m['lectures']} lectures · ${m['present']} present'), trailing: PctChip(m['percentage'] as num))),
                ]),
              ),
            ]),
          ),
        ]),
      );
}

// ---------------------------------------------------------------- Upload notes
class UploadNotesScreen extends StatefulWidget {
  const UploadNotesScreen({super.key});
  @override
  State<UploadNotesScreen> createState() => _UploadNotesScreenState();
}

class _UploadNotesScreenState extends State<UploadNotesScreen> {
  final _title = TextEditingController();
  List _subjects = [];
  int? _subjectId;
  PlatformFile? _file;
  bool _busy = false;
  Key _k = UniqueKey();

  @override
  void initState() {
    super.initState();
    Api.I.get('/subjects').then((s) { if (mounted) setState(() { _subjects = s as List; _subjectId = _subjects.isNotEmpty ? _subjects.first['id'] as int : null; }); }).catchError((_) {});
  }

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf']);
    if (r != null) setState(() => _file = r.files.single);
  }

  Future<void> _upload() async {
    if (_title.text.trim().isEmpty || _subjectId == null || _file?.path == null) { snack(context, 'Enter a title, choose a subject and a PDF', error: true); return; }
    setState(() => _busy = true);
    try {
      final fd = FormData.fromMap({'title': _title.text.trim(), 'subject_id': _subjectId, 'file': await MultipartFile.fromFile(_file!.path!, filename: _file!.name)});
      await Api.I.post('/notes', fd);
      if (mounted) { snack(context, 'Notes uploaded'); _title.clear(); setState(() { _file = null; _k = UniqueKey(); }); }
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        SectionCard(title: 'Upload a PDF', child: Column(children: [
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(value: _subjectId, decoration: const InputDecoration(labelText: 'Subject'), items: [for (final s in _subjects) DropdownMenuItem<int>(value: s['id'] as int, child: Text('${s['name']}'))], onChanged: (v) => setState(() => _subjectId = v)),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: _pick, icon: const Icon(Icons.attach_file), label: Text(_file?.name ?? 'Choose PDF')),
          const SizedBox(height: 12),
          SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _busy ? null : _upload, icon: const Icon(Icons.cloud_upload), label: const Text('Upload Notes'))),
        ])),
        const SizedBox(height: 16),
        const Text('Uploaded Notes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        SizedBox(
          height: 420,
          child: ApiView<List>(
            key: _k,
            load: () async => (await Api.I.get('/notes')) as List,
            builder: (ctx, list, reload) => ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
              if (list.isEmpty) const EmptyState('No notes uploaded', icon: Icons.menu_book_outlined),
              for (final n in list)
                Padding(padding: const EdgeInsets.only(bottom: 8), child: NoteTile(n as Map, onDelete: () async {
                  if (await confirmDialog(context, 'Delete this note?')) {
                    try { await Api.I.delete('/notes/${n['id']}'); await reload(); } catch (e) { if (mounted) snack(context, Api.I.err(e), error: true); }
                  }
                })),
            ]),
          ),
        ),
      ]);
}

// ---------------------------------------------------------------- Manage notices
class ManageNoticesScreen extends StatefulWidget {
  const ManageNoticesScreen({super.key});
  @override
  State<ManageNoticesScreen> createState() => _ManageNoticesScreenState();
}

class _ManageNoticesScreenState extends State<ManageNoticesScreen> {
  Key _k = UniqueKey();
  void _reload() => setState(() => _k = UniqueKey());

  Future<void> _create() async {
    String cat = 'General';
    final title = TextEditingController(), content = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (x) => StatefulBuilder(builder: (x, setS) => AlertDialog(
        title: const Text('Create Notice'),
        content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Title')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(value: cat, decoration: const InputDecoration(labelText: 'Category'), items: [for (final c in ['General', 'Exam', 'Holiday', 'Event']) DropdownMenuItem(value: c, child: Text(c))], onChanged: (v) => setS(() => cat = v ?? 'General')),
          const SizedBox(height: 12),
          TextField(controller: content, minLines: 3, maxLines: 6, decoration: const InputDecoration(labelText: 'Message')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(x, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(x, true), child: const Text('Publish'))],
      )),
    );
    if (ok != true) return;
    try {
      await Api.I.post('/notices', {'title': title.text.trim(), 'content': content.text.trim(), 'category': cat});
      if (mounted) snack(context, 'Notice published');
      _reload();
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(backgroundColor: kOrange, foregroundColor: Colors.white, onPressed: _create, icon: const Icon(Icons.campaign), label: const Text('New Notice')),
        body: ApiView<List>(
          key: _k,
          load: () async => (await Api.I.get('/notices')) as List,
          builder: (ctx, list, reload) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
            if (list.isEmpty) const EmptyState('No notices published', icon: Icons.campaign_outlined),
            for (final n in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: noticeCard(n as Map, trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, color: kRed),
                  onPressed: () async {
                    if (await confirmDialog(context, 'Delete this notice?')) {
                      try { await Api.I.delete('/notices/${n['id']}'); _reload(); } catch (e) { if (mounted) snack(context, Api.I.err(e), error: true); }
                    }
                  },
                )),
              ),
          ]),
        ),
      );
}
