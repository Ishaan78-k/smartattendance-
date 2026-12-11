// profile_screen.dart - Edit profile + change password (student & teacher)
import 'package:flutter/material.dart';
import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) => ApiView<Map>(
        load: () async => (await Api.I.get('/auth/me')) as Map,
        builder: (ctx, u, reload) => _ProfileForm(u: u, reload: reload),
      );
}

class _ProfileForm extends StatefulWidget {
  final Map u;
  final Future<void> Function() reload;
  const _ProfileForm({required this.u, required this.reload});
  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  late final _name = TextEditingController(text: widget.u['name']);
  late final _phone = TextEditingController(text: widget.u['phone']);
  late final _dept = TextEditingController(text: widget.u['department']);
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final r = await Api.I.put('/auth/me', {'name': _name.text, 'phone': _phone.text, 'department': _dept.text});
      Api.I.user = Map<String, dynamic>.from(r);
      if (mounted) snack(context, 'Profile updated');
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _password() async {
    final v = await formDialog(context, 'Change password', const [
      FieldSpec('current_password', 'Current password', obscure: true),
      FieldSpec('new_password', 'New password (min 6)', obscure: true),
    ]);
    if (v == null) return;
    try {
      await Api.I.put('/auth/change-password', v);
      if (mounted) snack(context, 'Password changed');
    } catch (e) {
      if (mounted) snack(context, Api.I.err(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.u;
    final ini = '${u['name']}'.trim().split(RegExp(r'\s+')).take(2).map((w) => w.isEmpty ? '' : w[0]).join().toUpperCase();
    return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
      Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(gradient: const LinearGradient(colors: [kDark, kDark2]), borderRadius: BorderRadius.circular(22)),
        child: Row(children: [
          CircleAvatar(radius: 34, backgroundColor: kOrange, child: Text(ini, style: const TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.w800))),
          const SizedBox(width: 16),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${u['name']}', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
            Text('${u['email']}', style: const TextStyle(color: Color(0xFFC4C4D4), fontSize: 13)),
            if (u['roll_number'] != null) Text('Roll: ${u['roll_number']}', style: const TextStyle(color: kOrange, fontSize: 12, fontWeight: FontWeight.w600)),
          ])),
        ]),
      ),
      const SizedBox(height: 16),
      SectionCard(title: 'Edit Profile', child: Column(children: [
        TextField(controller: _name, decoration: const InputDecoration(labelText: 'Full name')),
        const SizedBox(height: 12),
        TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
        const SizedBox(height: 12),
        TextField(controller: _dept, decoration: const InputDecoration(labelText: 'Department')),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Save changes'))),
          const SizedBox(width: 10),
          OutlinedButton(onPressed: _password, child: const Text('Password')),
        ]),
      ])),
    ]);
  }
}
