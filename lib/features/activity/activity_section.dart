import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/queries.dart';
import '../../data/store.dart';

/// "Who changed what, and when" for a lead, a task or an attendance record.
/// The entries are written by the database itself, so nobody can skip or edit them.
class ActivitySection extends StatelessWidget {
  const ActivitySection({
    super.key,
    required this.refTable,
    required this.refId,
    this.limit = 30,
  });
  final String refTable;
  final String refId;
  final int limit;

  Future<List<Rec>> _load() async => Q.sorted(
    (await Store.all('activity'))
        .where(
          (a) => a['ref_table'] == refTable && a['ref_id'].toString() == refId,
        )
        .toList(),
    'created_at',
  );

  IconData _icon(String? action) => switch (action) {
    'created' || 'marked' => Icons.add_circle_outline,
    'status' => Icons.sync_alt,
    'owner' => Icons.person_outline,
    'priority' => Icons.flag_outlined,
    'followup' => Icons.event_outlined,
    _ => Icons.edit_outlined,
  };

  @override
  Widget build(BuildContext context) {
    return Live<List<Rec>>(
      load: _load,
      builder: (context, rows) {
        if (rows.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No history recorded yet.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final r in rows.take(limit))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _icon(str(r['action'])),
                      size: 18,
                      color: AppColors.brandTeal,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            str(r['detail']) ?? label(str(r['action'])),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${str(r['actor_name']) ?? 'System'}  \u00B7  ${fmtDateTime(r['created_at'])}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

Future<void> showHistory(
  BuildContext context,
  String refTable,
  String refId, {
  String title = 'History',
}) {
  return showDialog<void>(
    context: context,
    builder: (dc) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: ActivitySection(refTable: refTable, refId: refId),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dc),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
