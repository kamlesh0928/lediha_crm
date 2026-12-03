import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/app_settings.dart';
import '../../data/queries.dart';
import '../../data/store.dart';
import '../activity/activity_section.dart';
import '../location/location_service.dart';
import '../location/my_location_page.dart';
import '../location/team_map_page.dart';

const _statusLabels = {
  'present': 'Present',
  'half_day': 'Half day',
  'absent': 'Absent',
  'leave': 'On leave',
};

bool _works(Rec r) =>
    r['status'] == null ||
    r['status'] == 'present' ||
    r['status'] == 'half_day';

/// Late = arrived after the shift start plus the allowance (both set by the admin in Work settings).
bool isLate(Rec r) {
  if (!_works(r)) return false;
  final cin = parseDt(r['check_in_at']);
  if (cin == null) return false;
  final limit = DateTime(
    cin.year,
    cin.month,
    cin.day,
    AppSettings.shiftHour,
    AppSettings.shiftMinute,
  ).add(Duration(minutes: AppSettings.graceMinutes));
  return cin.isAfter(limit);
}

Color _statusColor(Rec? r) {
  if (r == null) return AppColors.textMuted;
  switch (r['status']) {
    case 'absent':
      return AppColors.statusLost;
    case 'leave':
      return AppColors.statusFollowup;
    case 'half_day':
      return AppColors.statusContacted;
    default:
      return r['check_in_at'] != null && r['check_out_at'] == null
          ? AppColors.statusConverted
          : AppColors.brandTeal;
  }
}

String _timesText(Rec r) {
  final cin = parseDt(r['check_in_at']);
  final cout = parseDt(r['check_out_at']);
  if (cin == null) return '';
  final dur = cout != null ? '  (${durationText(cin, cout)})' : '';
  return 'In ${fmtTime(cin)}  \u00B7  Out ${cout == null ? '-' : fmtTime(cout)}$dur';
}

/// Attendance is marked by the admin only. Employees see their own record (read only).
class AttendancePage extends StatelessWidget {
  const AttendancePage({super.key});

  @override
  Widget build(BuildContext context) {
    final admin = AppAuth.instance.isAdmin;
    return Scaffold(
      appBar: AppBar(title: Text(admin ? 'Attendance' : 'My Attendance')),
      body: admin
          ? const _AdminAttendanceView()
          : const _EmployeeAttendanceView(),
    );
  }
}

// =====================================================================================
// Employee: read only
// =====================================================================================

/// Small card for the employee dashboard: today's status as marked by the admin.
class MyDutyCard extends StatelessWidget {
  const MyDutyCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Live<Rec?>(
      load: currentAttendance,
      builder: (context, row) {
        final on =
            row != null &&
            _works(row) &&
            row['check_in_at'] != null &&
            row['check_out_at'] == null;
        final color = _statusColor(row);
        final title = row == null
            ? 'Attendance not marked yet'
            : on
            ? 'You are on duty'
            : (_statusLabels[row['status']] ?? 'Marked');
        final sub = row == null
            ? 'Your manager marks your attendance. Nothing to do here.'
            : _timesText(row).isEmpty
            ? 'Marked by your manager'
            : _timesText(row);
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withAlpha(30),
                  child: Icon(
                    on ? Icons.badge : Icons.event_available,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        sub,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      if (row != null && isLate(row))
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Pill('Late', color: AppColors.statusLost),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _EmployeeAttendanceView extends StatelessWidget {
  const _EmployeeAttendanceView();

  @override
  Widget build(BuildContext context) {
    return Live<Map<String, dynamic>>(
      load: () async => {
        'rows': await Q.attendance(),
        'names': await Q.names(),
      },
      builder: (context, d) {
        final rows = d['rows'] as List<Rec>;
        final names = d['names'] as Map<String, String>;
        final monthKey = dateKey(DateTime.now()).substring(0, 7);
        final month = rows
            .where(
              (r) => (r['work_date'] ?? '').toString().startsWith(monthKey),
            )
            .toList();
        int count(bool Function(Rec) t) => month.where(t).length;
        return ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const MyDutyCard(),
            ValueListenableBuilder<bool>(
              valueListenable: LocationService.onDuty,
              builder: (context, on, _) => on
                  ? Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: OutlinedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MyLocationPage(),
                          ),
                        ),
                        icon: const Icon(Icons.my_location, size: 18),
                        label: const Text('My location status'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            const SectionTitle('This month'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _chip(
                  'Present',
                  count((r) => r['status'] == null || r['status'] == 'present'),
                  AppColors.statusConverted,
                ),
                _chip(
                  'Half day',
                  count((r) => r['status'] == 'half_day'),
                  AppColors.statusContacted,
                ),
                _chip('Late', count(isLate), AppColors.brandRed),
                _chip(
                  'Absent',
                  count((r) => r['status'] == 'absent'),
                  AppColors.statusLost,
                ),
                _chip(
                  'Leave',
                  count((r) => r['status'] == 'leave'),
                  AppColors.statusFollowup,
                ),
              ],
            ),
            const SectionTitle('History'),
            if (rows.isEmpty) const EmptyState('No attendance marked yet.'),
            for (final r in rows.take(60))
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _statusColor(r).withAlpha(30),
                    child: Icon(
                      Icons.event_available,
                      color: _statusColor(r),
                      size: 18,
                    ),
                  ),
                  title: Text(
                    fmtDate(r['work_date']),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      if (_timesText(r).isNotEmpty) _timesText(r),
                      if (names[r['marked_by']] != null)
                        'Marked by ${names[r['marked_by']]}',
                    ].join('\n'),
                    style: const TextStyle(fontSize: 12),
                  ),
                  isThreeLine:
                      _timesText(r).isNotEmpty && names[r['marked_by']] != null,
                  trailing: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 96),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Pill(
                          _statusLabels[r['status']] ?? 'Present',
                          color: _statusColor(r),
                        ),
                        if (isLate(r))
                          const Padding(
                            padding: EdgeInsets.only(top: 3),
                            child: Pill('Late', color: AppColors.statusLost),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _chip(String text, int n, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: c.withAlpha(22),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: c.withAlpha(90)),
    ),
    child: Text(
      '$text: $n',
      style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 13),
    ),
  );
}

// =====================================================================================
// Admin: mark and correct attendance
// =====================================================================================

class _AdminAttendanceView extends StatefulWidget {
  const _AdminAttendanceView();

  @override
  State<_AdminAttendanceView> createState() => _AdminAttendanceViewState();
}

class _AdminAttendanceViewState extends State<_AdminAttendanceView> {
  DateTime _day = DateTime.now();
  String? _person; // null = everyone

  String get _key => dateKey(_day);

  Future<Map<String, dynamic>> _load() async => {
    'att': (await Q.attendance()).where((r) => r['work_date'] == _key).toList(),
    'people': (await Q.staff()).where((p) => p['role'] == 'employee').toList(),
  };

  /// [base] = the day; the time picker only asks for hours and minutes.
  Future<DateTime?> _pickTime(DateTime base, DateTime? initial) async {
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial ?? DateTime.now()),
    );
    if (t == null) return null;
    return DateTime(base.year, base.month, base.day, t.hour, t.minute);
  }

  Future<void> _write(
    String personId, {
    required String status,
    DateTime? checkIn,
    DateTime? checkOut,
    String? note,
    String? reason,
  }) async {
    final id = attendanceId(personId, _key);
    final existing = await Store.byId('attendance', id);
    final row = <String, dynamic>{
      ...?existing,
      'id': id,
      'user_id': personId,
      'work_date': _key,
      'status': status,
      'check_in_at': checkIn?.toUtc().toIso8601String(),
      'check_out_at': checkOut?.toUtc().toIso8601String(),
      'note': (note == null || note.isEmpty) ? null : note,
      'marked_by': AppAuth.instance.uid,
    };
    if (existing != null && existing['check_in_at'] != null) {
      row['corrected'] = true;
      row['correction_reason'] = reason;
      row['corrected_by'] = AppAuth.instance.uid;
      row['orig_check_in_at'] ??= existing['check_in_at'];
      row['orig_check_out_at'] ??= existing['check_out_at'];
    }
    await Store.put('attendance', row);
  }

  Future<void> _presentNow(Rec person) async {
    await _write(
      person['id'].toString(),
      status: 'present',
      checkIn: DateTime.now(),
    );
    if (mounted)
      toast(
        context,
        '${person['full_name']} is on duty. Location sharing starts on their phone.',
      );
  }

  Future<void> _checkOutNow(Rec person, Rec row) async {
    await _write(
      person['id'].toString(),
      status: str(row['status']) ?? 'present',
      checkIn: parseDt(row['check_in_at']),
      checkOut: DateTime.now(),
      note: str(row['note']),
      reason: str(row['correction_reason']),
    );
    if (mounted)
      toast(
        context,
        '${person['full_name']} checked out. Location sharing stops.',
      );
  }

  Future<void> _quickStatus(Rec person, String status) async {
    await _write(person['id'].toString(), status: status);
    if (mounted)
      toast(
        context,
        '${person['full_name']} marked ${_statusLabels[status]!.toLowerCase()}.',
      );
  }

  Future<void> _markAllPresent(List<Rec> people, List<Rec> att) async {
    final marked = {for (final a in att) a['user_id'].toString()};
    final todo = people
        .where((p) => !marked.contains(p['id'].toString()))
        .toList();
    if (todo.isEmpty) {
      toast(context, 'Everyone already has attendance for this day.');
      return;
    }
    final t = await _pickTime(
      _day,
      DateTime(
        _day.year,
        _day.month,
        _day.day,
        AppSettings.shiftHour,
        AppSettings.shiftMinute,
      ),
    );
    if (t == null || !mounted) return;
    final ok = await confirmDialog(
      context,
      'Mark ${todo.length} present?',
      'These employees get "Present" with check-in at ${fmtTime(t)} and go on duty: '
          '${todo.map((p) => p['full_name']).join(', ')}',
    );
    if (!ok) return;
    final rows = [
      for (final p in todo)
        {
          'id': attendanceId(p['id'].toString(), _key),
          'user_id': p['id'],
          'work_date': _key,
          'status': 'present',
          'check_in_at': t.toUtc().toIso8601String(),
          'marked_by': AppAuth.instance.uid,
        },
    ];
    await Store.putMany('attendance', rows);
    if (mounted) toast(context, 'Marked ${rows.length} employees present.');
  }

  Future<void> _edit(Rec person, Rec? row) async {
    var status = str(row?['status']) ?? 'present';
    var cin = parseDt(row?['check_in_at']);
    var cout = parseDt(row?['check_out_at']);
    final note = TextEditingController(text: str(row?['note']) ?? '');
    final reason = TextEditingController();
    final isCorrection = row != null && row['check_in_at'] != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dc) => StatefulBuilder(
        builder: (dc, setS) => AlertDialog(
          scrollable: true,
          title: Text(
            '${person['full_name']}\n${fmtDate(_day)}',
            style: const TextStyle(fontSize: 17),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              dropdown<String>(
                label: 'Status',
                value: status,
                items: [
                  for (final e in _statusLabels.entries)
                    DropdownMenuItem(value: e.key, child: Text(e.value)),
                ],
                onChanged: (v) => setS(() {
                  status = v ?? status;
                  if (status == 'absent' || status == 'leave') {
                    cin = null;
                    cout = null;
                  }
                }),
              ),
              if (status == 'present' || status == 'half_day') ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.login, size: 18),
                    label: Text(
                      cin == null ? 'Set check-in time' : 'In: ${fmtTime(cin)}',
                    ),
                    onPressed: () async {
                      final t = await _pickTime(_day, cin);
                      if (t != null) setS(() => cin = t);
                    },
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.logout, size: 18),
                    label: Text(
                      cout == null
                          ? 'Set check-out time (optional)'
                          : 'Out: ${fmtTime(cout)}',
                    ),
                    onPressed: () async {
                      var t = await _pickTime(_day, cout ?? cin);
                      if (t == null) return;
                      // A check-out earlier than the check-in means the shift ended after midnight.
                      if (cin != null && t.isBefore(cin!))
                        t = t.add(const Duration(days: 1));
                      setS(() => cout = t);
                    },
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: note,
                decoration: const InputDecoration(labelText: 'Note (optional)'),
              ),
              if (isCorrection) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: reason,
                  decoration: const InputDecoration(
                    labelText: 'Reason for the change *',
                  ),
                ),
              ],
              if (row != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => showHistory(
                      dc,
                      'attendance',
                      row['id'].toString(),
                      title: 'Attendance history',
                    ),
                    icon: const Icon(Icons.history, size: 18),
                    label: const Text('See history'),
                  ),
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
                if ((status == 'present' || status == 'half_day') &&
                    cin == null) {
                  toast(dc, 'Set the check-in time.');
                  return;
                }
                if (isCorrection && reason.text.trim().isEmpty) {
                  toast(dc, 'Please give a reason for the change.');
                  return;
                }
                Navigator.pop(dc, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _write(
      person['id'].toString(),
      status: status,
      checkIn: cin,
      checkOut: cout,
      note: note.text.trim(),
      reason: reason.text.trim(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ----- date bar -----
        Container(
          color: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(
                  () => _day = _day.subtract(const Duration(days: 1)),
                ),
              ),
              Expanded(
                child: TextButton.icon(
                  icon: const Icon(Icons.calendar_today, size: 16),
                  label: Text(
                    sameDay(_day, DateTime.now())
                        ? 'Today, ${fmtDate(_day)}'
                        : fmtDate(_day),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      initialDate: _day,
                      firstDate: DateTime(2024),
                      lastDate: DateTime.now().add(const Duration(days: 1)),
                    );
                    if (d != null) setState(() => _day = d);
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right),
                onPressed: sameDay(_day, DateTime.now())
                    ? null
                    : () => setState(
                        () => _day = _day.add(const Duration(days: 1)),
                      ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Live<Map<String, dynamic>>(
            load: _load,
            builder: (context, d) {
              final att = d['att'] as List<Rec>;
              final all = d['people'] as List<Rec>;
              if (all.isEmpty)
                return const EmptyState(
                  'No employees yet. Add them in More > Employees.',
                );
              final people = all
                  .where(
                    (p) => _person == null || p['id'].toString() == _person,
                  )
                  .toList();
              Rec? rowOf(Rec p) {
                for (final a in att) {
                  if (a['user_id'].toString() == p['id'].toString()) return a;
                }
                return null;
              }

              final rows = [for (final p in all) rowOf(p)];
              int n(bool Function(Rec) t) =>
                  rows.whereType<Rec>().where(t).length;
              final present = n(_works);
              final onDuty = n(
                (r) =>
                    _works(r) &&
                    r['check_in_at'] != null &&
                    r['check_out_at'] == null,
              );
              final late = n(isLate);
              final absent = n((r) => r['status'] == 'absent');
              final leave = n((r) => r['status'] == 'leave');
              final notMarked = rows.where((r) => r == null).length;

              return ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _summary('Present', present, AppColors.statusConverted),
                      _summary('On duty', onDuty, AppColors.brandTeal),
                      _summary('Late', late, AppColors.brandRed),
                      _summary('Absent', absent, AppColors.statusLost),
                      _summary('Leave', leave, AppColors.statusFollowup),
                      _summary('Not marked', notMarked, AppColors.textMuted),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: dropdown<String?>(
                          label: 'Employee',
                          value: _person,
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('All employees'),
                            ),
                            for (final p in all)
                              DropdownMenuItem<String?>(
                                value: p['id'].toString(),
                                child: Text(str(p['full_name']) ?? ''),
                              ),
                          ],
                          onChanged: (v) => setState(() => _person = v),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Tooltip(
                        message: 'Mark everyone who has no attendance present',
                        child: FilledButton.tonalIcon(
                          onPressed: () => _markAllPresent(all, att),
                          icon: const Icon(Icons.done_all, size: 18),
                          label: const Text('All present'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (final p in people) _personCard(p, rowOf(p)),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _summary(String text, int n, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: c.withAlpha(22),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: c.withAlpha(90)),
    ),
    child: Text(
      '$text $n',
      style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 12),
    ),
  );

  Widget _personCard(Rec p, Rec? r) {
    final color = _statusColor(r);
    final open =
        r != null &&
        _works(r) &&
        r['check_in_at'] != null &&
        r['check_out_at'] == null;
    final times = r == null ? '' : _timesText(r);
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: color.withAlpha(30),
                  child: Text(
                    (str(p['full_name']) ?? '?').isEmpty
                        ? '?'
                        : str(p['full_name'])![0].toUpperCase(),
                    style: TextStyle(color: color, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    str(p['full_name']) ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Pill(
                    r == null
                        ? 'Not marked'
                        : (open
                              ? 'On duty'
                              : (_statusLabels[r['status']] ?? 'Present')),
                    color: color,
                  ),
                ),
              ],
            ),
            if (times.isNotEmpty || (r != null && isLate(r)))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (times.isNotEmpty)
                      Text(
                        times,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    if (r != null && isLate(r))
                      const Pill('Late', color: AppColors.statusLost),
                    if (r != null && r['corrected'] == true)
                      const Pill('Corrected', color: AppColors.statusNew),
                  ],
                ),
              ),
            if (r != null && (str(r['note']) ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Note: ${r['note']}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 2,
              children: [
                if (r == null) ...[
                  FilledButton.icon(
                    onPressed: () => _presentNow(p),
                    icon: const Icon(Icons.login, size: 16),
                    label: const Text('Present now'),
                  ),
                  OutlinedButton(
                    onPressed: () => _quickStatus(p, 'absent'),
                    child: const Text('Absent'),
                  ),
                  OutlinedButton(
                    onPressed: () => _quickStatus(p, 'leave'),
                    child: const Text('Leave'),
                  ),
                ] else if (open)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.darkSlate,
                    ),
                    onPressed: () => _checkOutNow(p, r),
                    icon: const Icon(Icons.logout, size: 16),
                    label: const Text('Check out now'),
                  )
                else if (!_works(r))
                  FilledButton.icon(
                    onPressed: () => _presentNow(p),
                    icon: const Icon(Icons.login, size: 16),
                    label: const Text('Mark present'),
                  ),
                TextButton.icon(
                  onPressed: () => _edit(p, r),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: Text(r == null ? 'Set times' : 'Edit'),
                ),
                if (r != null)
                  TextButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TeamMapPage(
                          initialDate: _day,
                          focusUserId: p['id'].toString(),
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.route, size: 16),
                    label: const Text('Route'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
