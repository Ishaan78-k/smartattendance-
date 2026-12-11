// login_screen.dart - Role based login (Student / Teacher), server URL, forgot password UI
import 'package:flutter/material.dart';
import 'api.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  late final TextEditingController _server = TextEditingController(text: Api.I.baseUrl);
  String _role = 'student';
  bool _busy = false, _hide = true;
  String? _error;

  Future<void> _login() async {
    setState(() { _busy = true; _error = null; });
    try {
      await Api.I.setBaseUrl(_server.text);
      final data = await Api.I.post('/auth/login', {'email': _email.text.trim(), 'password': _pass.text, 'role': _role});
      await Api.I.saveSession(data);
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => Shell(role: _role)), (_) => false);
    } catch (e) {
      setState(() => _error = Api.I.err(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final v = await formDialog(context, 'Reset password', const [FieldSpec('email', 'Registered email', type: TextInputType.emailAddress)]);
    if (v == null || v['email']!.isEmpty || !mounted) return;
    try {
      await Api.I.setBaseUrl(_server.text);
      final r = await Api.I.post('/auth/forgot-password', {'email': v['email'], 'role': _role});
      if (mounted) snack(context, r['message']);
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SingleChildScrollView(
          child: Column(children: [
            // Orange gradient brand header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(28, 70, 28, 40),
              decoration: const BoxDecoration(gradient: kGradient, borderRadius: BorderRadius.vertical(bottom: Radius.circular(36))),
              child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(radius: 22, backgroundColor: Colors.white24, child: Icon(Icons.qr_code_scanner, color: Colors.white)),
                  SizedBox(width: 12),
                  Text('SmartAttend', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
                ]),
                SizedBox(height: 28),
                Text('Attendance that\ntakes one scan.', style: TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.15)),
                SizedBox(height: 8),
                Text('Secure 30-second QR codes, live reports and notices.', style: TextStyle(color: Colors.white70)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Welcome back 👋', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const SizedBox(height: 16),
                SegmentedButton<String>(
                  style: SegmentedButton.styleFrom(selectedBackgroundColor: kOrangeBg, selectedForegroundColor: kOrangeDark),
                  segments: const [
                    ButtonSegment(value: 'student', label: Text('Student'), icon: Icon(Icons.school_outlined)),
                    ButtonSegment(value: 'teacher', label: Text('Teacher'), icon: Icon(Icons.person_outline)),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: 18),
                TextField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline))),
                const SizedBox(height: 14),
                TextField(
                  controller: _pass, obscureText: _hide,
                  decoration: InputDecoration(
                    labelText: 'Password', prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(icon: Icon(_hide ? Icons.visibility_off : Icons.visibility), onPressed: () => setState(() => _hide = !_hide)),
                  ),
                ),
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _forgot, child: const Text('Forgot password?'))),
                if (_error != null)
                  Container(
                    width: double.infinity, margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(12)),
                    child: Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C))),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _login,
                    child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Text('Sign In'),
                  ),
                ),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero, shape: const Border(), collapsedShape: const Border(),
                  title: const Text('Server settings', style: TextStyle(fontSize: 14, color: kGrey)),
                  children: [
                    TextField(controller: _server, keyboardType: TextInputType.url,
                        decoration: const InputDecoration(labelText: 'Server URL', helperText: 'Emulator: http://10.0.2.2:8000 · Phone: http://<PC-IP>:8000')),
                  ],
                ),
                Container(
                  width: double.infinity, padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: kOrangeBg, borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFED7AA))),
                  child: const Text('Demo accounts\nStudent: student@smartattend.com / student123\nTeacher: admin@smartattend.com / admin123',
                      style: TextStyle(fontSize: 12, color: kGrey, height: 1.5)),
                ),
              ]),
            ),
          ]),
        ),
      );
}
