// shell.dart - Role based navigation drawer + top bar
import 'package:flutter/material.dart';
import 'api.dart';
import 'login_screen.dart';
import 'profile_screen.dart';
import 'student_screens.dart';
import 'classsage_screen.dart';
import 'teacher_screens.dart';
import 'theme.dart';

class _Item {
  final String title;
  final IconData icon;
  final Widget Function() build;
  const _Item(this.title, this.icon, this.build);
}

class Shell extends StatefulWidget {
  final String role;
  const Shell({super.key, required this.role});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _i = 0;

  late final List<_Item> items = widget.role == 'teacher'
      ? [
          _Item('Dashboard', Icons.dashboard_outlined, () => const TeacherDashboard()),
          _Item('Generate QR', Icons.qr_code_2, () => const GenerateQrScreen()),
          _Item('Students', Icons.groups_outlined, () => const StudentsScreen()),
          _Item('Subjects', Icons.menu_book_outlined, () => const SubjectsScreen()),
          _Item('Reports', Icons.bar_chart, () => const ReportsScreen()),
          _Item('Upload Notes', Icons.upload_file, () => const UploadNotesScreen()),
          _Item('Manage Notices', Icons.campaign_outlined, () => const ManageNoticesScreen()),
          _Item('Profile', Icons.person_outline, () => const ProfileScreen()),
        ]
      : [
          _Item('Dashboard', Icons.home_outlined, () => const StudentDashboard()),
          _Item('Scan Attendance', Icons.qr_code_scanner, () => const ScanScreen()),
          _Item('Attendance History', Icons.history, () => const HistoryScreen()),
          _Item('Notices', Icons.campaign_outlined, () => const NoticesScreen()),
          _Item('Notes', Icons.menu_book_outlined, () => const NotesScreen()),
          _Item('ClassSage', Icons.smart_toy_outlined, () => const ClassSageScreen()),
          _Item('Profile', Icons.person_outline, () => const ProfileScreen()),
        ];

  String get _initials {
    final n = '${Api.I.user?['name'] ?? '?'}'.trim().split(RegExp(r'\s+'));
    return n.take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
  }

  Future<void> _logout() async {
    await Api.I.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const LoginScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white, foregroundColor: kDark, elevation: 0, scrolledUnderElevation: 1,
          title: Text(items[_i].title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: GestureDetector(
                onTap: () => setState(() => _i = items.length - 1),
                child: CircleAvatar(radius: 16, backgroundColor: kOrange, child: Text(_initials, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700))),
              ),
            ),
          ],
        ),
        drawer: Drawer(
          backgroundColor: kDark,
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Row(children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.qr_code_scanner, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  const Text.rich(TextSpan(children: [
                    TextSpan(text: 'Smart', style: TextStyle(color: Colors.white)),
                    TextSpan(text: 'Attend', style: TextStyle(color: kOrange)),
                  ]), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(color: const Color(0xFF33334A), borderRadius: BorderRadius.circular(20)),
                    child: Text(widget.role == 'teacher' ? 'TEACHER PANEL' : 'STUDENT PORTAL', style: const TextStyle(color: Color(0xFF9CA3AF), fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
              Expanded(
                child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
                  for (var k = 0; k < items.length; k++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 2),
                      decoration: BoxDecoration(color: k == _i ? kOrangeSoft : null, borderRadius: BorderRadius.circular(10)),
                      child: ListTile(
                        dense: true,
                        leading: Icon(items[k].icon, color: k == _i ? kOrange : const Color(0xFFC4C4D4)),
                        title: Text(items[k].title, style: TextStyle(color: k == _i ? kOrange : const Color(0xFFC4C4D4), fontWeight: FontWeight.w500)),
                        onTap: () { setState(() => _i = k); Navigator.pop(context); },
                      ),
                    ),
                ]),
              ),
              const Divider(color: Color(0xFF33334A), height: 1),
              ListTile(
                leading: CircleAvatar(backgroundColor: kOrange, child: Text(_initials, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                title: Text('${Api.I.user?['name'] ?? ''}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
                subtitle: Text(widget.role, style: const TextStyle(color: Color(0xFF9CA3AF))),
                trailing: IconButton(icon: const Icon(Icons.logout, color: Color(0xFF9CA3AF)), onPressed: _logout),
              ),
            ]),
          ),
        ),
        body: KeyedSubtree(key: ValueKey(_i), child: items[_i].build()),
      );
}
