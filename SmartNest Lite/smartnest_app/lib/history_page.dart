import 'package:flutter/material.dart';

import 'api.dart';

const deviceNames = {
  'light': 'Light', 'lightMode': 'Light', 'fan': 'Fan', 'fanMode': 'Fan',
  'alarm': 'Alarm', 'motion': 'Motion', 'fanTemp': 'Fan', 'fireTemp': 'Alarm',
};

/// Saved temperature curve and log of any day, filtered by device.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.api});
  final Api api;
  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  DateTime day = DateTime.now();
  String filter = 'All';
  List<(DateTime, double)> points = [];
  List<Map<String, dynamic>> events = [];
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() => loading = true);
    final wanted = day;
    final start = DateTime(day.year, day.month, day.day);
    final end = DateTime(day.year, day.month, day.day + 1);
    try {
      final r = await widget.api.read('/readings/${dayKey(wanted)}');  // [LINK] read the saved readings of the chosen day
      final e = await widget.api.read('/events', {  // [LINK] read the log of the chosen day
        'orderBy': '"ts"',
        'startAt': '${start.millisecondsSinceEpoch}',
        'endAt': '${end.millisecondsSinceEpoch - 1}',
      });
      if (!mounted || wanted != day) return;
      setState(() {
        points = [
          for (final x in r.entries)
            (DateTime.fromMillisecondsSinceEpoch(int.parse(x.key)), (x.value['temp'] as num).toDouble())
        ]..sort((a, b) => a.$1.compareTo(b.$1));
        events = [for (final x in e.values) x as Map<String, dynamic>]
          ..sort((a, b) => (b['ts'] as num).compareTo(a['ts'] as num));
        error = null;
        loading = false;
      });
    } catch (_) {
      if (mounted && wanted == day) {
        setState(() {
          error = 'Could not load history. Pull down to retry.';
          loading = false;
        });
      }
    }
  }

  Future<void> pickDay() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context, initialDate: day, firstDate: DateTime(now.year - 1), lastDate: now);
    if (d == null || !mounted) return;
    day = d;
    load();
  }

  String describe(Map<String, dynamic> e) {
    final value = e['value'];
    switch (e['device']) {
      case 'lightMode':
      case 'fanMode':
        final mode = const {'A': 'automatic', '1': 'on', '0': 'off'}[value] ?? value;
        return '${deviceNames[e['device']]} set to $mode';
      case 'fanTemp':
        return 'Fan limit set to $value °C';
      case 'fireTemp':
        return 'Alarm limit set to $value °C';
      case 'motion':
        return 'Motion detected';
      case 'alarm':
        return 'Fire alarm started at $value °C';
      default:
        return '${deviceNames[e['device']] ?? e['device']} turned on at $value °C';
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown =
        events.where((e) => filter == 'All' || deviceNames[e['device']] == filter).toList();
    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton.icon(
              onPressed: pickDay, icon: const Icon(Icons.calendar_today), label: Text(dayKey(day))),
          if (loading) const LinearProgressIndicator(),
          if (error != null) Padding(padding: const EdgeInsets.all(8), child: Text(error!)),
          const SizedBox(height: 16),
          Text('Temperature (°C)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (points.length < 2)
            const Text('Not enough readings on this day')
          else ...[
            SizedBox(
              height: 180,
              child: CustomPaint(
                size: Size.infinite,
                painter: TempChart(points, Theme.of(context).colorScheme.primary,
                    Theme.of(context).colorScheme.onSurface),
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(clock(points.first.$1)),
              Text(clock(points.last.$1)),
            ]),
          ],
          const SizedBox(height: 16),
          Wrap(spacing: 8, children: [
            for (final f in const ['All', 'Light', 'Fan', 'Alarm', 'Motion'])
              ChoiceChip(label: Text(f), selected: filter == f, onSelected: (_) => setState(() => filter = f)),
          ]),
          if (shown.isEmpty && !loading)
            const Padding(padding: EdgeInsets.all(16), child: Text('Nothing recorded')),
          for (final e in shown.take(100))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(e['type'] == 'command' ? Icons.phone_android : Icons.sensors),
              title: Text(describe(e)),
              subtitle: Text(e['type'] == 'command' ? 'From the app' : 'By the room'),
              trailing: Text(clock(DateTime.fromMillisecondsSinceEpoch((e['ts'] as num).toInt()))),
            ),
        ],
      ),
    );
  }
}

class TempChart extends CustomPainter {
  TempChart(this.points, this.color, this.textColor);
  final List<(DateTime, double)> points;
  final Color color;
  final Color textColor;

  @override
  void paint(Canvas canvas, Size size) {
    final temps = points.map((p) => p.$2);
    final low = temps.reduce((a, b) => a < b ? a : b).floorToDouble() - 1;
    final high = temps.reduce((a, b) => a > b ? a : b).ceilToDouble() + 1;
    final first = points.first.$1.millisecondsSinceEpoch;
    final span = points.last.$1.millisecondsSinceEpoch - first;
    const left = 32.0;
    double y(double t) => size.height * (1 - (t - low) / (high - low));

    for (final t in [low, (low + high) / 2, high]) {
      canvas.drawLine(Offset(left, y(t)), Offset(size.width, y(t)),
          Paint()..color = textColor.withAlpha(40));
      final label = TextPainter(
        text: TextSpan(text: t.toStringAsFixed(0), style: TextStyle(color: textColor, fontSize: 12)),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(0, (y(t) - 7).clamp(0, size.height - 14).toDouble()));
    }

    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = left + (size.width - left) * (points[i].$1.millisecondsSinceEpoch - first) / (span == 0 ? 1 : span);
      i == 0 ? path.moveTo(x, y(points[i].$2)) : path.lineTo(x, y(points[i].$2));
    }
    canvas.drawPath(path, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(TempChart old) => old.points != points || old.color != color;
}
