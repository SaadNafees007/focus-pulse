import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/providers/app_providers.dart';
import '../../core/providers/study_providers.dart';

class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gamification = ref.watch(statsProvider);
    final goal = ref.watch(dailyGoalProvider);
    final sessions = ref.watch(sessionsProvider);
    final cs = Theme.of(context).colorScheme;

    final now = DateTime.now();
    final todayMinutes = sessions
        .where(
          (s) =>
              s.startedAt.year == now.year &&
              s.startedAt.month == now.month &&
              s.startedAt.day == now.day,
        )
        .fold<int>(0, (sum, s) => sum + s.minutes);
    final goalTarget = goal.defaultMinutes > 0 ? goal.defaultMinutes : 60;
    final goalProgress = (todayMinutes / goalTarget).clamp(0.0, 1.0);

    final days = List.generate(7, (i) {
      final d = now.subtract(Duration(days: 6 - i));
      return DateTime(d.year, d.month, d.day);
    });

    final dailyMinutes = days.map((day) {
      final total = sessions
          .where(
            (s) =>
                s.startedAt.year == day.year &&
                s.startedAt.month == day.month &&
                s.startedAt.day == day.day,
          )
          .fold<int>(0, (sum, s) => sum + s.minutes);
      return total.toDouble();
    }).toList();

    final maxY = dailyMinutes.fold<double>(60, (m, v) => v > m ? v : m);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Progress & Rewards'),
        actions: [
          IconButton(
            tooltip: 'Badges',
            icon: const Icon(Icons.emoji_events_outlined),
            onPressed: () => context.pushNamed(AppRoutes.achievements),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _StatCard(
                  label: "Today's Study",
                  value: '$todayMinutes min',
                ),
                _StatCard(
                  label: 'Daily Goal',
                  value: '${(goalProgress * 100).round()}%',
                ),
                _StatCard(
                  label: 'Sessions',
                  value: '${gamification.totalSessions}',
                ),
                _StatCard(
                  label: 'Total XP',
                  value: '${gamification.xp} XP',
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              '7-Day Study Minutes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 220,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: BarChart(
                    BarChartData(
                      maxY: maxY,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (value, _) {
                              final idx = value.toInt();
                              if (idx < 0 || idx >= days.length) {
                                return const SizedBox.shrink();
                              }
                              const labels = [
                                'M',
                                'T',
                                'W',
                                'T',
                                'F',
                                'S',
                                'S',
                              ];
                              return Text(labels[days[idx].weekday - 1]);
                            },
                          ),
                        ),
                      ),
                      barGroups: List.generate(7, (i) {
                        return BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: dailyMinutes[i],
                              color: cs.primary,
                              width: 18,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Recent Completed Sessions',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (sessions.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Complete a focus session to see your history.'),
                ),
              )
            else
              ...sessions.take(10).map(
                    (s) => Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        leading: const Icon(Icons.check_circle_outline),
                        title: Text('${s.minutes} min focus session'),
                        subtitle: Text(
                          '${s.startedAt.year}-${s.startedAt.month.toString().padLeft(2, '0')}-${s.startedAt.day.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ),
                  ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(
                value,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
