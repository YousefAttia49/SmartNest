import 'package:flutter/material.dart';

import 'api.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.api});
  final Api api;
  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  Map<String, dynamic>? daily;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final d = await widget.api.read('/daily');  // [LINK] read the daily totals from Firebase
      if (mounted) {
        setState(() {
          daily = d;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load statistics. Pull down to retry.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (daily == null && error == null) return const Center(child: CircularProgressIndicator());
    final today = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
    final rows = [for (final d in days) (daily?[dayKey(d)] as Map<String, dynamic>?)];
    final text = Theme.of(context).textTheme;

    return RefreshIndicator(
      onRefresh: load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          if (error != null) Text(error!),
          Text('Today', style: text.titleLarge),
          summary([rows.last]),
          const SizedBox(height: 16),
          Text('Last 7 days', style: text.titleLarge),
          summary(rows),
          const SizedBox(height: 16),
          Text('Average temperature per day (°C)', style: text.titleMedium),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < 7; i++) Expanded(child: bar(days[i], average([rows[i]]))),
          ]),
        ],
      ),
    );
  }

  double? average(List<Map<String, dynamic>?> rows) {
    num sum = 0, count = 0;
    for (final r in rows) {
      sum += (r?['sum'] as num?) ?? 0;
      count += (r?['count'] as num?) ?? 0;
    }
    return count == 0 ? null : sum / count;  // average temperature
  }

  Widget summary(List<Map<String, dynamic>?> rows) {
    final avg = average(rows);
    if (avg == null) {
      return const Card(child: ListTile(title: Text('No readings saved yet')));
    }
    final used = rows.whereType<Map<String, dynamic>>().toList();
    num total(String k) => used.fold<num>(0, (a, r) => a + ((r[k] as num?) ?? 0));
    final low = used.map((r) => r['min'] as num).reduce((a, b) => a < b ? a : b);
    final high = used.map((r) => r['max'] as num).reduce((a, b) => a > b ? a : b);
    return Card(
      child: Column(children: [
        line('Average temperature', '${avg.toStringAsFixed(1)} °C'),
        line('Lowest / highest', '${low.toStringAsFixed(1)} / ${high.toStringAsFixed(1)} °C'),
        line('Light turned on', times(total('lightCount'))),
        line('Fan turned on', times(total('fanCount'))),
        line('Motion detected', times(total('motionCount'))),
        line('Fire alarms', times(total('alarmCount'))),
      ]),
    );
  }

  String times(num n) => n == 1 ? '1 time' : '$n times';

  Widget line(String name, String value) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          Expanded(child: Text(name)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );

  Widget bar(DateTime day, double? avg) => Column(children: [
        Text(avg?.toStringAsFixed(0) ?? '-'),
        const SizedBox(height: 4),
        Container(
          height: avg == null ? 2 : (avg * 3).clamp(2, 160).toDouble(),
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
        const SizedBox(height: 4),
        Text('${day.day}/${day.month}'),
      ]);
}
