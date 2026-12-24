import 'dart:async';

import 'package:flutter/material.dart';

import 'api.dart';

class ControlPage extends StatefulWidget {
  const ControlPage({super.key, required this.api});
  final Api api;
  @override
  State<ControlPage> createState() => _ControlPageState();
}

class _ControlPageState extends State<ControlPage> {
  Map<String, dynamic> state = {};
  final Map<String, Object> waiting = {}; // sent, not yet confirmed by the Arduino
  final Map<String, DateTime> sentAt = {};
  final Map<String, double> dragging = {};
  String? error;
  bool loading = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 2), (_) => refresh());  // refresh the screen every 2 s
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    try {
      final s = await widget.api.read('/state');  // [LINK] read the live state from Firebase
      if (!mounted) return;
      setState(() {
        state = s;
        error = null;
        final now = DateTime.now();
        waiting.removeWhere(
            (k, v) => s[k] == v || now.difference(sentAt[k]!) > const Duration(seconds: 12));
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'No internet connection');
    } finally {
      loading = false;
    }
  }

  Future<void> send(String key, Object value) async {
    setState(() {
      waiting[key] = value;
      sentAt[key] = DateTime.now();
    });
    try {
      await widget.api.command(key, value);  // [LINK] save the command to Firebase
    } catch (_) {
      if (!mounted) return;
      setState(() => waiting.remove(key));
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Command not sent. Check the internet.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (state.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(error ?? 'Waiting for the first reading. Start the gateway on the laptop.',
              textAlign: TextAlign.center),
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final seen = DateTime.fromMillisecondsSinceEpoch((state['ts'] as num).toInt());
    final offline = DateTime.now().difference(seen).inSeconds.abs() > 20;
    final alarm = state['alarm'] == 1;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (error != null || offline)
          notice(colors.secondaryContainer, colors.onSecondaryContainer, Icons.cloud_off,
              error ?? 'Room is offline. Last reading at ${clock(seen)}.'),
        if (alarm)
          notice(colors.errorContainer, colors.onErrorContainer, Icons.local_fire_department,
              'Fire alarm: temperature is above ${state['fireTemp']} °C'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(children: [
              Expanded(
                child: Text('${(state['temp'] as num).toStringAsFixed(1)} °C',
                    style: Theme.of(context).textTheme.displayMedium),
              ),
              Column(children: [
                Icon(state['motion'] == 1 ? Icons.directions_walk : Icons.person_off_outlined, size: 32),
                Text(state['motion'] == 1 ? 'Motion' : 'Empty'),
              ]),
            ]),
          ),
        ),
        device('Light', Icons.lightbulb, 'light', 'lightMode'),
        device('Fan', Icons.air, 'fan', 'fanMode'),
        limit('Fan turns on above', 'fanTemp', 10, 45),
        limit('Fire alarm above', 'fireTemp', 35, 90),
      ],
    );
  }

  Widget notice(Color back, Color front, IconData icon, String text) => Card(
        color: back,
        child: ListTile(
          leading: Icon(icon, color: front),
          title: Text(text, style: TextStyle(color: front)),
        ),
      );

  Widget device(String name, IconData icon, String key, String modeKey) {
    final on = state[key] == 1;
    final mode = (waiting[modeKey] ?? state[modeKey] ?? 'A').toString();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: on ? Colors.amber.shade700 : null),
            const SizedBox(width: 12),
            Expanded(child: Text(name, style: Theme.of(context).textTheme.titleMedium)),
            Text(waiting.containsKey(modeKey) ? 'Sending...' : (on ? 'On' : 'Off')),
          ]),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            key: ValueKey(modeKey),
            segments: const [
              ButtonSegment(value: 'A', label: Text('Auto')),
              ButtonSegment(value: '1', label: Text('On')),
              ButtonSegment(value: '0', label: Text('Off')),
            ],
            selected: {mode},
            onSelectionChanged: (s) => send(modeKey, s.first),
          ),
        ]),
      ),
    );
  }

  Widget limit(String title, String key, double min, double max) {
    final saved = ((waiting[key] ?? state[key]) as num).toDouble();
    final value = (dragging[key] ?? saved).clamp(min, max).toDouble();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            Text('${value.round()} °C'),
          ]),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: (max - min).round(),
            onChanged: (v) => setState(() => dragging[key] = v),
            onChangeEnd: (v) {
              dragging.remove(key);
              send(key, v.round());
            },
          ),
        ]),
      ),
    );
  }
}
