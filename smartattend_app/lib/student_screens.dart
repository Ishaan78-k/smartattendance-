// student_screens.dart - Dashboard, QR scan, history, notices, notes
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:geolocator/geolocator.dart';
import 'package:open_filex/open_filex.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

// ---------------------------------------------------------------- Dashboard
class StudentDashboard extends StatelessWidget {
  const StudentDashboard({super.key});

  @override
  Widget build(BuildContext context) => ApiView<Map>(
        load: () async => (await Api.I.get('/dashboard/student')) as Map,
        builder: (ctx, d, reload) {
          final subs = d['subjects'] as List;
          final notices = d['recent_notices'] as List;
          final pct = (d['overall_percentage'] as num);
          return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
            StatGrid([
              StatCard(icon: Icons.pie_chart_outline, value: '$pct%', label: 'Overall Attendance', color: pctColor(pct)),
              StatCard(icon: Icons.menu_book_outlined, value: '${d['subjects_enrolled']}', label: 'Subjects Enrolled', color: const Color(0xFF3B82F6)),
              StatCard(icon: Icons.check_circle_outline, value: '${d['today_status']}', label: "Today's Status", color: d['today_marked'] > 0 ? kGreen : kGrey),
              StatCard(icon: Icons.campaign_outlined, value: '${d['new_notices']}', label: 'New Notices (7d)', color: const Color(0xFF8B5CF6)),
            ]),
            const SizedBox(height: 16),
            SectionCard(title: 'Subject-wise Attendance', child: PctBarChart(subs)),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Subject Breakdown',
              child: subs.isEmpty ? const EmptyState('No subjects yet') : Column(children: [for (final s in subs) SubjectProgress(s as Map)]),
            ),
            const SizedBox(height: 16),
            SectionCard(
              title: 'Latest Notices',
              child: notices.isEmpty
                  ? const Text('No notices', style: TextStyle(color: kGrey))
                  : Column(children: [
                      for (final n in notices)
                        ListTile(contentPadding: EdgeInsets.zero, dense: true, title: Text('${n['title']}'), subtitle: Text(fmtDate(n['created_at'])), trailing: Text('${n['category']}', style: TextStyle(color: categoryColor('${n['category']}'), fontWeight: FontWeight.w600))),
                    ]),
            ),
          ]);
        },
      );
}

// ---------------------------------------------------------------- Scan QR
class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});
  @override State<ScanScreen> createState() => _ScanScreenState();
}
class _ScanScreenState extends State<ScanScreen> {
  final MobileScannerController _c = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, facing: CameraFacing.back);
  final _manual = TextEditingController();
  bool _busy=false; bool? _ok; String _title='', _msg='';
  @override void initState(){super.initState(); _startCamera();}
  Future<void> _startCamera() async {
    final status=await Permission.camera.request();
    if(status.isGranted){try{await _c.start();}catch(e){if(mounted)setState(()=>_msg='Camera start error: $e');}}
    else if(mounted)setState(()=>_msg=status.isPermanentlyDenied?'Camera permission is permanently denied. Open Android Settings and allow Camera.':'Camera permission was denied.');
  }
  Future<Map<String,dynamic>> _location() async {
    if(!await Geolocator.isLocationServiceEnabled()) return {};
    var p=await Geolocator.checkPermission(); if(p==LocationPermission.denied)p=await Geolocator.requestPermission();
    if(p==LocationPermission.denied||p==LocationPermission.deniedForever)return {};
    final x=await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy:LocationAccuracy.high,timeLimit:Duration(seconds:8)));
    return {'latitude':x.latitude,'longitude':x.longitude,'accuracy_m':x.accuracy};
  }
  @override void dispose(){_c.dispose();_manual.dispose();super.dispose();}
  Future<void> _submit(String token) async {if(_busy)return;setState(()=>_busy=true);await _c.stop();try{final r=await Api.I.post('/attendance/scan',{'token':token,...await _location()});if(!mounted)return;setState(() { _ok = true; _title = 'Attendance Marked!'; _msg = '${r['subject']} · ${fmtTime(r['timestamp'])}'; });}catch(e){if(!mounted)return;setState(() { _ok = false; _title = 'Could not mark attendance'; _msg = Api.I.err(e); });}}
  Future<void> _again() async{setState(() { _ok = null; _busy = false; _msg = ''; });await _startCamera();}
  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Point your camera at the QR shown by your teacher. It remains active until the teacher disables attendance.',
            style: TextStyle(color: kGrey),
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: _c,
                    errorBuilder: (ctx, err, child) => Container(
                      color: kDark,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Camera unavailable.\n${_msg.isEmpty ? 'Allow camera permission or use the code box below.' : _msg}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                    onDetect: (capture) {
                      final raw = capture.barcodes.isNotEmpty ? capture.barcodes.first.rawValue : null;
                      if (raw != null) _submit(raw);
                    },
                  ),
                  Center(
                    child: Container(
                      width: 230,
                      height: 230,
                      decoration: BoxDecoration(
                        border: Border.all(color: kOrange, width: 3),
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                  if (_ok != null)
                    Container(
                      color: kDark.withAlpha(240),
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_ok! ? Icons.check_circle : Icons.error, size: 72, color: _ok! ? kGreen : kRed),
                          const SizedBox(height: 10),
                          Text(_title, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800), textAlign: TextAlign.center),
                          const SizedBox(height: 6),
                          Text(_msg, style: const TextStyle(color: Color(0xFFC4C4D4)), textAlign: TextAlign.center),
                          const SizedBox(height: 18),
                          FilledButton(onPressed: _again, child: const Text('Scan Again')),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          SectionCard(
            title: 'Enter code manually',
            child: Row(
              children: [
                Expanded(child: TextField(controller: _manual, decoration: const InputDecoration(hintText: 'SMARTATTEND:...'))),
                const SizedBox(width: 10),
                FilledButton(onPressed: () => _manual.text.trim().isNotEmpty ? _submit(_manual.text.trim()) : null, child: const Text('Submit')),
              ],
            ),
          ),
        ],
      );
}

// ---------------------------------------------------------------- History
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  int? _subject;

  @override
  Widget build(BuildContext context) => ApiView<List>(
        load: () => Future.wait([Api.I.get('/attendance/my/summary'), Api.I.get('/attendance/my')]),
        builder: (ctx, data, reload) {
          final sum = data[0] as Map;
          final subs = sum['subjects'] as List;
          final rows = (data[1] as List).where((r) => _subject == null || r['subject_id'] == _subject).toList();
          return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
            StatGrid([
              StatCard(icon: Icons.pie_chart_outline, value: '${sum['overall_percentage']}%', label: 'Overall', color: pctColor(sum['overall_percentage'] as num)),
              StatCard(icon: Icons.fact_check_outlined, value: '${sum['attended']}/${sum['total_lectures']}', label: 'Lectures Attended', color: kGreen),
            ]),
            const SizedBox(height: 16),
            SectionCard(title: 'Subject-wise', child: subs.isEmpty ? const EmptyState('No subjects') : Column(children: [for (final s in subs) SubjectProgress(s as Map)])),
            const SizedBox(height: 16),
            DropdownButtonFormField<int?>(
              value: _subject, decoration: const InputDecoration(labelText: 'Filter by subject'),
              items: [const DropdownMenuItem<int?>(value: null, child: Text('All subjects')), for (final s in subs) DropdownMenuItem<int?>(value: s['subject_id'] as int, child: Text('${s['name']}'))],
              onChanged: (v) => setState(() => _subject = v),
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty) const EmptyState('No attendance records'),
            for (final r in rows)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: (r['status'] == 'Present' ? kGreen : kRed).withAlpha(30), child: Icon(r['status'] == 'Present' ? Icons.check : Icons.close, color: r['status'] == 'Present' ? kGreen : kRed)),
                  title: Text('${r['subject']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${fmtDate(r['date'])}${r['timestamp'] != null ? '  ·  ${fmtTime(r['timestamp'])}' : ''}'),
                  trailing: Text('${r['status']}', style: TextStyle(color: r['status'] == 'Present' ? kGreen : kRed, fontWeight: FontWeight.w700)),
                ),
              ),
          ]);
        },
      );
}

// ---------------------------------------------------------------- Notices
class NoticesScreen extends StatelessWidget {
  const NoticesScreen({super.key});
  @override
  Widget build(BuildContext context) => ApiView<List>(
        load: () async => (await Api.I.get('/notices')) as List,
        builder: (ctx, list, reload) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          if (list.isEmpty) const EmptyState('No notices yet', icon: Icons.campaign_outlined),
          for (final n in list) Padding(padding: const EdgeInsets.only(bottom: 12), child: noticeCard(n as Map)),
        ]),
      );
}

// ---------------------------------------------------------------- Notes
class NotesScreen extends StatelessWidget {
  const NotesScreen({super.key});
  @override
  Widget build(BuildContext context) => ApiView<List>(
        load: () async => (await Api.I.get('/notes')) as List,
        builder: (ctx, list, reload) => ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
          if (list.isEmpty) const EmptyState('No notes available', icon: Icons.menu_book_outlined),
          for (final n in list) Padding(padding: const EdgeInsets.only(bottom: 10), child: NoteTile(n as Map)),
        ]),
      );
}

/// A single note row with download/open button (shared with the teacher screen).
class NoteTile extends StatelessWidget {
  final Map n;
  final VoidCallback? onDelete;
  const NoteTile(this.n, {super.key, this.onDelete});

  Future<void> _open(BuildContext c) async {
    try {
      snack(c, 'Downloading…');
      final path = await Api.I.download('/notes/${n['id']}/download', '${n['filename']}');
      await OpenFilex.open(path);
    } catch (e) {
      if (c.mounted) snack(c, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final kb = ((n['size'] as num) / 1024).round();
    return Card(
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.picture_as_pdf, color: kRed),
        ),
        title: Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${n['subject_name']} · $kb KB · ${fmtDate(n['uploaded_at'])}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(icon: const Icon(Icons.download, color: kOrange), onPressed: () => _open(context)),
          if (onDelete != null) IconButton(icon: const Icon(Icons.delete_outline, color: kRed), onPressed: onDelete),
        ]),
      ),
    );
  }
}
