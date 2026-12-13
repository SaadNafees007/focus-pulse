import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/review_model.dart';
import '../providers/places_provider.dart';

class AdminReviewsScreen extends StatefulWidget {
  const AdminReviewsScreen({super.key});

  @override
  State<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends State<AdminReviewsScreen> {
  bool _unlocked = false;
  final _pinController = TextEditingController();
  String _filter = 'All Reviews';

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_unlocked) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin Review Management')),
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.admin_panel_settings_outlined, size: 48),
                    const SizedBox(height: 12),
                    const Text('Enter Admin PIN (demo: 2026)'),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _pinController,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Admin PIN',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () {
                        if (_pinController.text.trim() == '2026') {
                          setState(() => _unlocked = true);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Invalid PIN')),
                          );
                        }
                      },
                      child: const Text('Unlock'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final stream = FirebaseFirestore.instance
        .collection('all_reviews')
        .orderBy('createdAt', descending: true)
        .snapshots();

    return Scaffold(
      appBar: AppBar(title: const Text('Review Management (Admin)')),
      body: SafeArea(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: stream,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final all = (snapshot.data?.docs ?? const [])
                .map((d) => ReviewModel.fromFirestore(d.id, d.data()))
                .toList();
            final flaggedCount = all.where((r) => r.isFlagged).length;
            final avg = all.isEmpty
                ? 0.0
                : all.map((r) => r.rating).reduce((a, b) => a + b) / all.length;

            final filtered = switch (_filter) {
              'Flagged' => all.where((r) => r.isFlagged).toList(),
              'Low Rated (<= 2★)' => all.where((r) => r.rating <= 2).toList(),
              _ => all,
            };

            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          Text('Total: ${all.length}'),
                          Text('Flagged: $flaggedCount'),
                          Text('Avg: ${avg.toStringAsFixed(1)}★'),
                        ],
                      ),
                    ),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: ['All Reviews', 'Flagged', 'Low Rated (<= 2★)']
                      .map(
                        (f) => FilterChip(
                          label: Text(f),
                          selected: _filter == f,
                          onSelected: (_) => setState(() => _filter = f),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(child: Text('No reviews match filter.'))
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final r = filtered[index];
                            return Card(
                              child: ListTile(
                                title: Text('${r.placeName} • ${r.rating}★'),
                                subtitle: Text('${r.userName}: ${r.comment}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: r.isFlagged
                                          ? 'Approve / Unflag'
                                          : 'Flag Inappropriate',
                                      icon: Icon(
                                        r.isFlagged
                                            ? Icons.check_circle_outline
                                            : Icons.flag_outlined,
                                      ),
                                      onPressed: () =>
                                          PlaceActions.setReviewFlagged(
                                        review: r,
                                        flagged: !r.isFlagged,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete Review',
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () =>
                                          PlaceActions.deleteReview(r),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
