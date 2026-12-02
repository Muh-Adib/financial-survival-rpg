import 'package:flutter/material.dart';

void main() => runApp(const FinancialSurvivalApp());

class FinancialSurvivalApp extends StatelessWidget {
  const FinancialSurvivalApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Financial Survival RPG',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xFF126B62),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF126B62),
      ),
      home: const AppShell(),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _titles = ['Survival', 'Pockets', 'Inbox', 'Character Sheet'];
  static const _messages = [
    'HP dan batas harian tersedia setelah pengaturan siklus.',
    'Rekening dan alokasi belum terhubung ke ledger.',
    'Belum ada layanan pencatatan transaksi.',
    'Kekayaan bersih tersedia setelah financial engine terhubung.',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_index])),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Prototipe', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 12),
            Text(_messages[_index],
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 16),
            const Text('Penyimpanan dan transaksi belum diaktifkan.'),
          ],
        ),
      ),
      navigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) => setState(() => _index = index),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.favorite_outline), label: 'Survival'),
          NavigationDestination(icon: Icon(Icons.wallet_outlined), label: 'Pockets'),
          NavigationDestination(icon: Icon(Icons.inbox_outlined), label: 'Inbox'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Character'),
        ],
      ),
    );
  }
}
