import 'package:flutter/material.dart';

import 'api.dart';
import 'control_page.dart';
import 'history_page.dart';
import 'stats_page.dart';

void main() => runApp(SmartNestApp(api: Api()));

class SmartNestApp extends StatelessWidget {
  const SmartNestApp({super.key, required this.api});
  final Api api;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'SmartNest',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: const Color(0xFF00695C), useMaterial3: true),
        darkTheme: ThemeData(
            colorSchemeSeed: const Color(0xFF00695C), brightness: Brightness.dark, useMaterial3: true),
        home: Gate(api: api),
      );
}

class Gate extends StatefulWidget {
  const Gate({super.key, required this.api});
  final Api api;
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  bool? signedIn;

  @override
  void initState() {
    super.initState();
    widget.api.restoreLogin().then((ok) {
      if (mounted) setState(() => signedIn = ok);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (signedIn == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (!signedIn!) {
      return LoginPage(api: widget.api, onDone: () => setState(() => signedIn = true));
    }
    return HomePage(
      api: widget.api,
      onSignOut: () async {
        await widget.api.signOut();
        if (mounted) setState(() => signedIn = false);
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, required this.api, required this.onDone});
  final Api api;
  final VoidCallback onDone;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.api.signIn(email.text.trim(), password.text);
      if (mounted) widget.onDone();
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No internet connection');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.home_outlined, size: 56),
                  const SizedBox(height: 8),
                  Text('SmartNest',
                      textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
                  const SizedBox(height: 24),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: password,
                    obscureText: true,
                    onSubmitted: (_) => submit(),
                    decoration: const InputDecoration(labelText: 'Password', border: OutlineInputBorder()),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: busy ? null : submit, child: Text(busy ? 'Signing in...' : 'Sign in')),
                ],
              ),
            ),
          ),
        ),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.api, required this.onSignOut});
  final Api api;
  final VoidCallback onSignOut;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(const ['My room', 'Statistics', 'History'][tab]),
          actions: [
            IconButton(tooltip: 'Sign out', onPressed: widget.onSignOut, icon: const Icon(Icons.logout)),
          ],
        ),
        body: switch (tab) {
          0 => ControlPage(api: widget.api),
          1 => StatsPage(api: widget.api),
          _ => HistoryPage(api: widget.api),
        },
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.tune), label: 'Control'),
            NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Statistics'),
            NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          ],
        ),
      );
}
