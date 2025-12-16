import 'package:flutter/material.dart';
import 'screens/auth_screen.dart';

void main() {
  runApp(const MessengerApp());
}

class MessengerApp extends StatelessWidget {
  const MessengerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Messenger',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0088CC), // близко к цвету Telegram
          brightness: Brightness.light,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0088CC),
          foregroundColor: Colors.white,
          elevation: 1,
        ),
        scaffoldBackgroundColor: const Color(0xFFEFF3F7),
        useMaterial3: true,
      ),
      home: const AuthScreen(),
    );
  }
}
