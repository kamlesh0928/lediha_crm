import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/csv_export.dart';
import '../../data/queries.dart';
import '../attendance/attendance_page.dart' show isLate;
import '../tasks/tasks_page.dart';

/// Reports with filters (date range and employee). The CSV buttons export exactly what the filters show.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late DateTime _from = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _to = DateTime.now();
  String? _person; // null = all employees

  Future<Map<String, dynamic>> _load() async => {
    'leads': await Q.leads(),
    'tasks': await Q.tasks(),
    'fus': await Q.followups(),
    'att': await Q.attendance(),
    'names': await Q.names(),
    'fin': await Q.finance(),
    'staff': (await Q.staff()).where((p) => p['role'] == 'employee').toList(),
  };

  bool _inRange(dynamic v) {
    final d = parseDt(v);
    if (d == null) return false;
    final a = DateTime(_from.year, _from.month, _from.day);
    final b = DateTime(_to.year, _to.month, _to.day, 23, 59, 59);
    return !d.isBefore(a) && !d.isAfter(b);
  }

  bool _inRangeDate(dynamic dateKeyText) {
    final d = DateTime.tryParse('${dateKeyText ?? ''}');
    return d != null && _inRange(d);
  }

  Map<String, int> _count(Iterable<Rec> rows, String Function(Rec) key) {
    final m = <String, int>{};
    for (final r in rows) {
      final k = key(r);
      if (k.isNotEmpty && k != '-') m[k] = (m[k] ?? 0) + 1;
    }
    return Map.fromEntries(
      m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
    );
  }

  Widget _block(String title, Map<String, int> counts, {Color? color}) {
    final total = counts.values.fold(0, (a, b) => a + b);
    final c = color ?? AppColors.brandRed;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            if (counts.isEmpty)
              const Text(
                'No data in this period',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            for (final e in counts.entries.take(8))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(
                        e.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : e.value / total,
                          minHeight: 8,
                          backgroundColor: c.withAlpha(25),
                          valueColor: AlwaysStoppedAnimation<Color>(c),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 36,
                      child: Text(
                        '${e.value}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _pick(bool from) async {
    final d = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (d != null) setState(() => from ? _from = d : _to = d);
  }

  Future<void> _export(String name, List<Rec> rows) async {
    final n = await CsvExport.shareRows(name, rows);
    if (mounted && n == 0)
      toast(context, 'Nothing to export for these filters.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reports & Analytics')),
      body: Live<Map<String, dynamic>>(
        load: _load,
        builder: (context, d) {
          final names = d['names'] as Map<String, String>;
          final staff = d['staff'] as List<Rec>;
          bool mine(Rec r, String key) => _person == null || r[key] == _person;

          final leads = (d['leads'] as List<Rec>)
              .where(
                (l) =>
                    _inRange(l['received_at'] ?? l['created_at']) &&
                    mine(l, 'assigned_to'),
              )
              .toList();
          final tasks = (d['tasks'] as List<Rec>)
              .where((t) => _inRange(t['created_at']) && mine(t, 'assigned_to'))
              .toList();
          final fus = (d['fus'] as List<Rec>)
              .where((f) => mine(f, 'assigned_to'))
              .toList();
          final att = (d['att'] as List<Rec>)
              .where((a) => _inRangeDate(a['work_date']) && mine(a, 'user_id'))
              .toList();
          final fin = (d['fin'] as List<Rec>)
              .where(
                (r) =>
                    _inRangeDate(r['entry_date']) &&
                    (_person == null || r['created_by'] == _person),
              )
              .toList();

          final converted = leads
              .where((l) => l['status'] == 'converted')
              .length;
          final lost = leads.where((l) => l['status'] == 'lost').length;
          final rate = leads.isEmpty
              ? 0
              : (converted * 100 / leads.length).round();
          final doneTasks = tasks
              .where((t) => t['status'] == 'completed')
              .length;
          final overdueFus = fus
              .where(
                (f) =>
                    f['status'] != 'done' &&
                    (parseDt(f['scheduled_at'])?.isBefore(DateTime.now()) ??
                        false),
              )
              .length;

          // attendance per employee
          final perEmp = <String, Map<String, num>>{};
          for (final a in att) {
            final id = a['user_id'].toString();
            final m = perEmp.putIfAbsent(
              id,
              () => {'p': 0, 'l': 0, 'a': 0, 'v': 0, 'h': 0},
            );
            final st = a['status'] ?? 'present';
            if (st == 'absent') {
              m['a'] = m['a']! + 1;
            } else if (st == 'leave') {
              m['v'] = m['v']! + 1;
            } else {
              m['p'] = m['p']! + 1;
              if (isLate(a)) m['l'] = m['l']! + 1;
              final i = parseDt(a['check_in_at']),
                  o = parseDt(a['check_out_at']);
              if (i != null && o != null)
                m['h'] = m['h']! + o.difference(i).inMinutes / 60;
            }
          }

          final days = <String, double>{};
          for (final r in fin) {
            final k = (r['entry_date'] ?? '').toString();
            days[k] =
                (days[k] ?? 0.0) +
                (r['kind'] == 'income' ? 1 : -1) * toNum(r['amount']);
          }
          final lastDays = days.keys.toList()..sort((a, b) => b.compareTo(a));

          return ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            children: [
              // ---- filters
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Filters',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pick(true),
                              icon: const Icon(Icons.event, size: 16),
                              label: Text(
                                'From ${fmtDate(_from)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => _pick(false),
                              icon: const Icon(Icons.event, size: 16),
                              label: Text(
                                'To ${fmtDate(_to)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      dropdown<String?>(
                        label: 'Employee',
                        value: _person,
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('All employees'),
                          ),
                          for (final p in staff)
                            DropdownMenuItem<String?>(
                              value: p['id'].toString(),
                              child: Text(str(p['full_name']) ?? ''),
                            ),
                        ],
                        onChanged: (v) => setState(() => _person = v),
                      ),
                    ],
                  ),
                ),
              ),

              // ---- headline numbers
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 92,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                children: [
                  Kpi(
                    'Leads received',
                    '${leads.length}',
                    icon: Icons.tv,
                    color: AppColors.statusNew,
                  ),
                  Kpi(
                    'Converted',
                    '$converted ($rate%)',
                    icon: Icons.verified,
                    color: AppColors.statusConverted,
                  ),
                  Kpi(
                    'Lost',
                    '$lost',
                    icon: Icons.cancel_outlined,
                    color: AppColors.statusLost,
                  ),
                  Kpi(
                    'Tasks done',
                    '$doneTasks/${tasks.length}',
                    icon: Icons.task_alt,
                    color: AppColors.brandTeal,
                  ),
                  Kpi(
                    'Overdue follow-ups',
                    '$overdueFus',
                    icon: Icons.alarm,
                    color: AppColors.brandRedDark,
                  ),
                  Kpi(
                    'Overdue tasks',
                    '${tasks.where(isOverdue).length}',
                    icon: Icons.alarm_off,
                    color: Colors.red,
                  ),
                ],
              ),

              _block(
                'Leads by status',
                _count(leads, (l) => label(str(l['status']))),
                color: AppColors.brandRed,
              ),
              _block(
                'Leads by source / channel',
                _count(leads, (l) => label(str(l['source']))),
                color: AppColors.brandTeal,
              ),
              _block(
                'Leads by TV brand',
                _count(leads, (l) => str(l['tv_brand']) ?? ''),
                color: Colors.indigo,
              ),
              _block(
                'Leads by employee',
                _count(leads, (l) => names[l['assigned_to']] ?? 'Unassigned'),
                color: AppColors.brandYellowDark,
              ),
              _block(
                'Tasks by status',
                _count(
                  tasks,
                  (t) => isOverdue(t) ? 'Overdue' : label(str(t['status'])),
                ),
                color: AppColors.brandTealDark,
              ),
              _block(
                'Tasks by employee',
                _count(tasks, (t) => names[t['assigned_to']] ?? '-'),
                color: Colors.purple,
              ),

              // ---- attendance by employee
              Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Attendance by employee',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (perEmp.isEmpty)
                        const Text(
                          'No attendance in this period',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      for (final e in perEmp.entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                names[e.key] ?? '-',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                'Present ${e.value['p']}  \u00B7  Late ${e.value['l']}  \u00B7  Absent ${e.value['a']}  \u00B7  Leave ${e.value['v']}  \u00B7  ${e.value['h']!.toStringAsFixed(1)} h worked',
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
                ),
              ),

              // ---- cash
              Card(
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Net cash per day (latest 10)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (lastDays.isEmpty)
                        const Text(
                          'No entries in this period',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      for (final k in lastDays.take(10))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  k,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              Text(
                                money(days[k]!),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: days[k]! < 0
                                      ? Colors.red
                                      : AppColors.brandTealDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),

              // ---- exports follow the same filters
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Export CSV (same filters as above)',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _export('leads_report', leads),
                            icon: const Icon(Icons.ios_share, size: 16),
                            label: const Text('Leads'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _export('tasks_report', tasks),
                            icon: const Icon(Icons.ios_share, size: 16),
                            label: const Text('Tasks'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _export('attendance_report', att),
                            icon: const Icon(Icons.ios_share, size: 16),
                            label: const Text('Attendance'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _export('cash_report', fin),
                            icon: const Icon(Icons.ios_share, size: 16),
                            label: const Text('Cash book'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }
}
