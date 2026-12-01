import 'package:flutter/material.dart';
import '../core/widgets.dart';
import 'store.dart';

/// Admin-only delete and restore. "Delete" hides the record everywhere (it is kept in the database
/// so it can be restored from More > Deleted Items and the audit trail stays complete).
class Deletes {
  static Future<bool> _delete(
    BuildContext context,
    String entity,
    Map<String, dynamic> row,
    String what,
    String extra,
  ) async {
    final ok = await confirmDialog(
      context,
      'Delete $what?',
      '$extra\n\nYou can bring it back from More > Deleted Items.',
    );
    if (!ok) return false;
    await Store.put(entity, {...row, 'is_deleted': true});
    if (context.mounted)
      toast(context, '${what[0].toUpperCase()}${what.substring(1)} deleted.');
    return true;
  }

  static Future<bool> lead(
    BuildContext c,
    Map<String, dynamic> lead,
  ) => _delete(
    c,
    'leads',
    lead,
    'this lead / customer',
    '${lead['customer_name'] ?? ''} will disappear for everyone, together with its follow-ups.',
  );

  static Future<bool> task(BuildContext c, Map<String, dynamic> t) => _delete(
    c,
    'tasks',
    t,
    'this task',
    '"${t['title'] ?? ''}" will disappear for everyone.',
  );

  static Future<bool> followup(BuildContext c, Map<String, dynamic> f) =>
      _delete(
        c,
        'followups',
        f,
        'this follow-up',
        'It will disappear for everyone.',
      );

  static Future<void> restore(String entity, Map<String, dynamic> row) =>
      Store.put(entity, {...row, 'is_deleted': false});
}
