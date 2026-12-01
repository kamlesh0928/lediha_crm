import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/delete_actions.dart';
import '../../data/queries.dart';
import '../../data/store.dart';

/// Admin: everything that was deleted, with a Restore button.
class DeletedItemsPage extends StatelessWidget {
  const DeletedItemsPage({super.key});

  Future<Map<String, dynamic>> _load() async {
    Future<List<Rec>> gone(String e) async => Q.sorted(
      (await Store.all(e)).where((r) => r['is_deleted'] == true).toList(),
      'updated_at',
    );
    return {
      'leads': await gone('leads'),
      'tasks': await gone('tasks'),
      'followups': await gone('followups'),
      'finance_entries': await gone('finance_entries'),
      'names': await Q.leadsById(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Deleted Items'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Leads'),
              Tab(text: 'Tasks'),
              Tab(text: 'Follow-ups'),
              Tab(text: 'Cash'),
            ],
          ),
        ),
        body: Live<Map<String, dynamic>>(
          load: _load,
          builder: (context, d) {
            final leadsById = d['names'] as Map<String, Rec>;
            Widget list(
              String entity,
              String Function(Rec) title,
              String Function(Rec) sub,
            ) {
              final rows = d[entity] as List<Rec>;
              if (rows.isEmpty)
                return const EmptyState('Nothing deleted here.');
              return ListView.builder(
                padding: const EdgeInsets.all(10),
                itemCount: rows.length,
                itemBuilder: (_, i) {
                  final r = rows[i];
                  return Card(
                    child: ListTile(
                      title: Text(
                        title(r),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        sub(r),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      trailing: TextButton(
                        onPressed: () async {
                          await Deletes.restore(entity, r);
                          if (context.mounted) toast(context, 'Restored.');
                        },
                        child: const Text('Restore'),
                      ),
                    ),
                  );
                },
              );
            }

            return TabBarView(
              children: [
                list(
                  'leads',
                  (r) => str(r['customer_name']) ?? '-',
                  (r) =>
                      '${str(r['phone']) ?? ''}  \u00B7  ${label(str(r['status']))}',
                ),
                list(
                  'tasks',
                  (r) => str(r['title']) ?? '-',
                  (r) => 'Due ${fmtDateTime(r['due_at'])}',
                ),
                list(
                  'followups',
                  (r) =>
                      str(leadsById[r['lead_id']]?['customer_name']) ??
                      'Follow-up',
                  (r) =>
                      '${label(str(r['kind']))}  \u00B7  ${fmtDateTime(r['scheduled_at'])}',
                ),
                list(
                  'finance_entries',
                  (r) =>
                      '${r['kind'] == 'income' ? '+' : '-'} ${money(toNum(r['amount']))}',
                  (r) =>
                      '${str(r['category']) ?? ''}  \u00B7  ${fmtDate(r['entry_date'])}',
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
