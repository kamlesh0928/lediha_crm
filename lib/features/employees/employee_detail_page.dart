import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/queries.dart';
import '../../data/store.dart';
import '../attendance/attendance_page.dart' show isLate;
import '../location/team_map_page.dart';
import '../tasks/tasks_page.dart' show isOverdue;

/// Admin: one person - details, workload, recent attendance, and quick actions.
class EmployeeDetailPage extends StatelessWidget {
  const EmployeeDetailPage({super.key, required this.personId});
  final String personId;

  Future<Map<String, dynamic>> _load() async => {
    'p': await Store.byId('profiles', personId),
    'leads': (await Q.leads())
        .where((l) => l['assigned_to'] == personId)
        .toList(),
    'tasks': (await Q.tasks())
        .where((t) => t['assigned_to'] == personId)
        .toList(),
    'att': (await Q.attendance())
        .where((a) => a['user_id'].toString() == personId)
        .toList(),
  };

  Future<void> _edit(BuildContext context, Rec p) async {
    final name = TextEditingController(text: str(p['full_name']));
    final phone = TextEditingController(text: str(p['phone']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => AlertDialog(
        scrollable: true,
        title: const Text('Edit details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Full name *'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dc, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (name.text.trim().isEmpty) return;
              Navigator.pop(dc, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await Store.put('profiles', {
      ...p,
      'full_name': name.text.trim(),
      'phone': phone.text.trim().isEmpty ? null : phone.text.trim(),
    });
  }

  Future<void> _resetPassword(BuildContext context, Rec p) async {
    final pw = await askText(context, 'New password (min 8 characters)');
    if (pw == null || !context.mounted) return;
    if (pw.length < 8) {
      toast(context, 'Password is too short.');
      return;
    }
    String msg;
    try {
      await Supabase.instance.client.functions.invoke(
        'manage-employee',
        body: {'action': 'reset_password', 'user_id': p['id'], 'password': pw},
      );
      msg = 'Password changed. Tell ${p['full_name']} the new password.';
    } on FunctionException catch (e) {
      final d = e.details;
      msg = d is Map && d['error'] != null
          ? d['error'].toString()
          : 'Request failed (${e.status}).';
    } catch (_) {
      msg = 'No internet. Password changes need a connection.';
    }
    if (context.mounted) toast(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Employee')),
      body: Live<Map<String, dynamic>>(
        load: _load,
        builder: (context, d) {
          final p = d['p'] as Rec?;
          if (p == null)
            return const EmptyState('This person is not available.');
          final leads = d['leads'] as List<Rec>;
          final tasks = d['tasks'] as List<Rec>;
          final att = d['att'] as List<Rec>;
          final monthKey = dateKey(DateTime.now()).substring(0, 7);
          final month = att
              .where(
                (a) => (a['work_date'] ?? '').toString().startsWith(monthKey),
              )
              .toList();
          int n(bool Function(Rec) t) => month.where(t).length;
          final isAdmin = p['role'] == 'admin';

          Widget stat(String v, String t, Color c) => Expanded(
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    v,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: c,
                    ),
                  ),
                ),
                Text(
                  t,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          );

          return ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: AppColors.brandTeal.withAlpha(25),
                            child: Icon(
                              isAdmin
                                  ? Icons.admin_panel_settings
                                  : Icons.handyman,
                              color: AppColors.brandTeal,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  str(p['full_name']) ?? '',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  '${label(str(p['role']))}${p['employee_code'] != null ? '  \u00B7  ${p['employee_code']}' : ''}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Email: ${str(p['email']) ?? '-'}',
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(
                        'Phone: ${str(p['phone']) ?? '-'}',
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Account active'),
                        subtitle: const Text(
                          'Inactive people cannot sign in',
                          style: TextStyle(fontSize: 11),
                        ),
                        value: p['is_active'] == true,
                        activeThumbColor: AppColors.brandTeal,
                        onChanged: (v) =>
                            Store.put('profiles', {...p, 'is_active': v}),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 0,
                        children: [
                          TextButton.icon(
                            onPressed: () => _edit(context, p),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            label: const Text('Edit'),
                          ),
                          TextButton.icon(
                            onPressed: () => _resetPassword(context, p),
                            icon: const Icon(Icons.lock_reset, size: 18),
                            label: const Text('Reset password'),
                          ),
                          if (!isAdmin)
                            TextButton.icon(
                              onPressed: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      TeamMapPage(focusUserId: personId),
                                ),
                              ),
                              icon: const Icon(Icons.my_location, size: 18),
                              label: const Text('Where now?'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SectionTitle('Workload'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 8,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      stat(
                        '${leads.where((l) => l['status'] != 'converted' && l['status'] != 'lost').length}',
                        'Open leads',
                        AppColors.statusNew,
                      ),
                      stat(
                        '${leads.where((l) => l['status'] == 'converted').length}',
                        'Converted',
                        AppColors.statusConverted,
                      ),
                      stat(
                        '${tasks.where((t) => t['status'] != 'completed').length}',
                        'Open tasks',
                        AppColors.brandTeal,
                      ),
                      stat(
                        '${tasks.where(isOverdue).length}',
                        'Overdue tasks',
                        AppColors.brandRedDark,
                      ),
                    ],
                  ),
                ),
              ),
              if (!isAdmin) ...[
                const SectionTitle('Attendance this month'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 14,
                      horizontal: 8,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        stat(
                          '${n((r) => r['status'] == null || r['status'] == 'present')}',
                          'Present',
                          AppColors.statusConverted,
                        ),
                        stat('${n(isLate)}', 'Late', AppColors.brandRed),
                        stat(
                          '${n((r) => r['status'] == 'absent')}',
                          'Absent',
                          AppColors.statusLost,
                        ),
                        stat(
                          '${n((r) => r['status'] == 'leave')}',
                          'Leave',
                          AppColors.statusFollowup,
                        ),
                      ],
                    ),
                  ),
                ),
                const SectionTitle('Recent attendance'),
                if (att.isEmpty)
                  const Text(
                    'No attendance marked yet.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                for (final a in att.take(10))
                  Card(
                    child: ListTile(
                      dense: true,
                      title: Text(
                        fmtDate(a['work_date']),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        a['check_in_at'] == null
                            ? label(str(a['status']))
                            : 'In ${fmtTime(a['check_in_at'])}  \u00B7  Out ${a['check_out_at'] == null ? '-' : fmtTime(a['check_out_at'])}',
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 90),
                        child: isLate(a)
                            ? const Pill('Late', color: AppColors.statusLost)
                            : const SizedBox.shrink(),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }
}
