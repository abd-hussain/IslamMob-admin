import 'package:flutter/material.dart';

/// Which environment this panel manages: it must always be clear on every page.
const environment = String.fromEnvironment(
  'ENVIRONMENT',
  defaultValue: 'development',
);

void main() => runApp(const AdminApp());

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'IslamMob Admin',
      home: Scaffold(
        appBar: AppBar(title: const Text('IslamMob Admin')),
        body: const Center(child: Text('Environment: $environment')),
      ),
    );
  }
}
