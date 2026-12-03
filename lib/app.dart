import 'package:flutter/material.dart';
import 'core/theme.dart';
import 'data/app_auth.dart';
import 'features/auth/login_page.dart';
import 'features/home/home_shell.dart';

class LedihaApp extends StatelessWidget {
  const LedihaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LEDiHA - Your TV Repair Partner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      // Cap the phone's font-size setting so big text cannot push layouts out of their boxes.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(
              minScaleFactor: 1.0,
              maxScaleFactor: 1.15,
            ),
          ),
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: ListenableBuilder(
        listenable: AppAuth.instance,
        builder: (_, _) =>
            AppAuth.instance.loggedIn ? const HomeShell() : const LoginPage(),
      ),
    );
  }
}
