// main.dart - App entry. Shows login or the role-based shell depending on saved JWT.
import 'package:flutter/material.dart';
import 'api.dart';
import 'login_screen.dart';
import 'shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.I.init();
  runApp(const SmartAttendApp());
}

class SmartAttendApp extends StatelessWidget {
  const SmartAttendApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SmartAttend',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Api.I.token != null && Api.I.role != null ? Shell(role: Api.I.role!) : const LoginScreen(),
      );
}
