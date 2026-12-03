import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/queries.dart';
import '../attendance/attendance_page.dart';
import '../finance/finance_page.dart';
import '../followups/followups_page.dart';
import '../leads/lead_detail_page.dart';
import '../leads/lead_form_page.dart';
import '../leads/leads_filter.dart';
import '../location/location_service.dart';
import '../location/my_location_page.dart';
import '../location/team_map_page.dart';
import '../tasks/tasks_page.dart';

/// [onGo] switches the bottom tab (1 = Leads, 2 = Follow-ups) and can ask the Leads tab for a filter.
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key, required this.onGo});
  final void Function(int tab, {LeadsFilter? leads}) onGo;

  Future<Map<String, dynamic>> _load() async => {
    'leads': await Q.leads(),
    'fus': await Q.followups(),
    'tasks': await Q.tasks(),
    'att': await Q.attendance(),
    'people': await Q.staff(),
    'fin': await Q.finance(),
  };

  @override
  Widget build(BuildContext context) {
    final admin = AppAuth.instance.isAdmin;
    final userName = AppAuth.instance.name ?? 'Team Member';

    return Live<Map<String, dynamic>>(
      load: _load,
      builder: (context, d) {
        final leads = d['leads'] as List<Rec>;
        final fus = d['fus'] as List<Rec>;
        final tasks = d['tasks'] as List<Rec>;
        final att = d['att'] as List<Rec>;
        final people = d['people'] as List<Rec>;
        final fin = d['fin'] as List<Rec>;
        final today = dateKey(DateTime.now());
        final end = endOfToday();

        bool isOpen(Rec l) =>
            l['status'] != 'converted' && l['status'] != 'lost';
        final openLeads = leads.where(isOpen).toList();
        final dueFus = fus
            .where(
              (f) =>
                  f['status'] != 'done' &&
                  (parseDt(f['scheduled_at'])?.isBefore(end) ?? false),
            )
            .toList();
        final openTasks = tasks
            .where((t) => t['status'] != 'completed')
            .toList();
        final overdueTasks = tasks.where(isOverdue).toList();
        final hot = openLeads.where((l) => l['priority'] == 'hot').length;

        int openFu(String kind) =>
            fus.where((f) => f['kind'] == kind && f['status'] != 'done').length;
        final onDuty = att
            .where(
              (a) =>
                  a['check_in_at'] != null &&
                  a['check_out_at'] == null &&
                  (a['status'] == null ||
                      a['status'] == 'present' ||
                      a['status'] == 'half_day'),
            )
            .length;
        final employees = people.where((p) => p['role'] == 'employee').length;
        final presentToday = att
            .where(
              (a) =>
                  a['work_date'] == today &&
                  a['check_in_at'] != null &&
                  (a['status'] == null ||
                      a['status'] == 'present' ||
                      a['status'] == 'half_day'),
            )
            .length;

        final cards = <Widget>[
          if (admin) ...[
            Kpi(
              'New TV Inquiries',
              '${leads.where((l) => l['status'] == 'new').length}',
              color: AppColors.statusNew,
              icon: Icons.tv,
              onTap: () => onGo(1, leads: const LeadsFilter(status: 'new')),
            ),
            Kpi(
              'Hot TV Leads',
              '$hot',
              color: AppColors.brandRed,
              icon: Icons.local_fire_department,
              onTap: () => onGo(1, leads: const LeadsFilter(status: 'hot')),
            ),
            Kpi(
              "Today's Pickups",
              '${openFu('pickup')}',
              color: AppColors.statusContacted,
              icon: Icons.local_shipping,
              onTap: () => onGo(2),
            ),
            Kpi(
              'Workshop Pending',
              '${openFu('work_pending')}',
              color: AppColors.brandTeal,
              icon: Icons.build_circle,
              onTap: () => onGo(2),
            ),
            Kpi(
              'Ready for Delivery',
              '${openFu('work_done')}',
              color: Colors.green.shade700,
              icon: Icons.check_circle,
              onTap: () => onGo(2),
            ),
            Kpi(
              'Pending Deliveries',
              '${openFu('delivery')}',
              color: Colors.indigo,
              icon: Icons.home_repair_service,
              onTap: () => onGo(2),
            ),
            Kpi(
              'Unassigned Leads',
              '${openLeads.where((l) => l['assigned_to'] == null).length}',
              color: AppColors.statusContacted,
              icon: Icons.person_off,
              onTap: () =>
                  onGo(1, leads: const LeadsFilter(status: 'unassigned')),
            ),
            Kpi(
              'Follow-ups Due',
              '${dueFus.length}',
              color: Colors.purple,
              icon: Icons.event_available,
              onTap: () => onGo(
                1,
                leads: const LeadsFilter(status: 'open', followupDue: true),
              ),
            ),
            Kpi(
              'Present Today',
              '$presentToday/$employees',
              color: AppColors.brandTealDark,
              icon: Icons.how_to_reg,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AttendancePage()),
              ),
            ),
            Kpi(
              'On Duty Now',
              '$onDuty',
              color: AppColors.brandRedDark,
              icon: Icons.person_pin_circle,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TeamMapPage()),
              ),
            ),
            Kpi(
              'Open Tasks',
              '${openTasks.length}${overdueTasks.isNotEmpty ? ' (${overdueTasks.length} late)' : ''}',
              color: overdueTasks.isNotEmpty ? Colors.red : AppColors.brandTeal,
              icon: Icons.handyman,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TasksPage()),
              ),
            ),
            Kpi(
              'Net Cash Today',
              money(
                fin
                    .where((r) => r['entry_date'] == today)
                    .fold(
                      0.0,
                      (a, r) =>
                          a +
                          (r['kind'] == 'income' ? 1 : -1) * toNum(r['amount']),
                    ),
              ),
              color: Colors.teal.shade800,
              icon: Icons.payments,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const FinancePage()),
              ),
            ),
          ] else ...[
            Kpi(
              'My Assigned Leads',
              '${openLeads.length}',
              color: AppColors.statusNew,
              icon: Icons.tv,
              onTap: () => onGo(1),
            ),
            Kpi(
              'Hot TV Leads',
              '$hot',
              color: AppColors.brandRed,
              icon: Icons.local_fire_department,
              onTap: () => onGo(1, leads: const LeadsFilter(status: 'hot')),
            ),
            Kpi(
              'Follow-ups Due',
              '${dueFus.length}',
              color: Colors.purple,
              icon: Icons.event_available,
              onTap: () => onGo(2),
            ),
            Kpi(
              'My Service Tasks',
              '${openTasks.length}${overdueTasks.isNotEmpty ? ' (${overdueTasks.length} late)' : ''}',
              color: overdueTasks.isNotEmpty ? Colors.red : AppColors.brandTeal,
              icon: Icons.handyman,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TasksPage()),
              ),
            ),
          ],
        ];

        return ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          children: [
            _banner(context, admin, userName),

            if (!admin) ...[
              const MyDutyCard(),
              _locationWarning(context),
              const SizedBox(height: 8),
            ],

            // KPI grid: fixed card height + shrinking text, so it never overflows
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 92,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              children: cards,
            ),

            if (admin) ...[
              SectionTitle(
                'Lead pipeline',
                trailing: TextButton(
                  onPressed: () => onGo(1),
                  child: const Text(
                    'All leads',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
              _pipeline(leads),
              SectionTitle('Team workload'),
              _workload(
                people.where((p) => p['role'] == 'employee').toList(),
                leads,
                tasks,
                att,
              ),
            ] else ...[
              const SectionTitle('My week'),
              _weekSummary(leads, tasks, fus),
            ],

            SectionTitle(
              admin ? 'Recent leads' : 'My latest leads',
              trailing: TextButton(
                onPressed: () => onGo(1),
                child: const Text('View all', style: TextStyle(fontSize: 12)),
              ),
            ),
            _recentLeads(context, leads),

            SectionTitle(
              'Next TV Follow-ups & Deliveries',
              trailing: TextButton(
                onPressed: () => onGo(2),
                child: const Text(
                  'View All',
                  style: TextStyle(
                    color: AppColors.brandRed,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const FollowupList(kind: 'today', limit: 5),
            const SizedBox(height: 16),
          ],
        );
      },
    );
  }

  // ---------------------------------------------------------------- banner
  Widget _banner(BuildContext context, bool admin, String userName) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.brandRed, Color(0xFFC62828)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.brandRed.withAlpha(50),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hello, $userName \u{1F44B}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      admin
                          ? 'Workshop & Field Service Management'
                          : 'Field Service Technician',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.brandYellowLight,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(40),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.today, size: 13, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      fmtDate(DateTime.now()),
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (admin)
                ActionChip(
                  avatar: const Icon(
                    Icons.add,
                    size: 16,
                    color: AppColors.brandRed,
                  ),
                  label: const Text(
                    'Add TV Lead',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  backgroundColor: Colors.white,
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const LeadFormPage()),
                  ),
                ),
              ActionChip(
                avatar: const Icon(
                  Icons.event_available,
                  size: 16,
                  color: AppColors.brandTeal,
                ),
                label: Text(
                  admin ? 'Attendance' : 'My Attendance',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                backgroundColor: Colors.white,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AttendancePage()),
                ),
              ),
              ActionChip(
                avatar: const Icon(
                  Icons.map,
                  size: 16,
                  color: AppColors.brandTeal,
                ),
                label: Text(
                  admin ? 'Live Technician Map' : 'My Location',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                backgroundColor: Colors.white,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        admin ? const TeamMapPage() : const MyLocationPage(),
                  ),
                ),
              ),
              ActionChip(
                avatar: const Icon(
                  Icons.handyman,
                  size: 16,
                  color: AppColors.brandYellowDark,
                ),
                label: const Text(
                  'Tasks',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                ),
                backgroundColor: Colors.white,
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TasksPage()),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- employee: location warning
  Widget _locationWarning(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: LocationService.onDuty,
      builder: (context, duty, _) => ValueListenableBuilder<bool>(
        valueListenable: LocationService.isTracking,
        builder: (context, tracking, _) {
          if (!duty || tracking) return const SizedBox.shrink();
          return Card(
            color: AppColors.brandYellowLight,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_off,
                    color: AppColors.statusContacted,
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'You are on duty but your location is OFF, so the office cannot see where you are.',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const MyLocationPage()),
                    ),
                    child: const Text('Fix'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ---------------------------------------------------------------- admin: pipeline
  Widget _pipeline(List<Rec> leads) {
    final total = leads.isEmpty ? 1 : leads.length;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          children: [
            for (final s in leadStatuses)
              Builder(
                builder: (context) {
                  final n = leads.where((l) => l['status'] == s).length;
                  return InkWell(
                    onTap: () => onGo(1, leads: LeadsFilter(status: s)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 84,
                            child: Text(
                              label(s),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: n / total,
                                minHeight: 10,
                                backgroundColor: statusColor(s).withAlpha(25),
                                color: statusColor(s),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 36,
                            child: Text(
                              '$n',
                              textAlign: TextAlign.end,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- admin: workload
  Widget _workload(
    List<Rec> staff,
    List<Rec> leads,
    List<Rec> tasks,
    List<Rec> att,
  ) {
    if (staff.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text('No employees yet.'),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(
          children: [
            for (final p in staff)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Builder(
                  builder: (context) {
                    final id = p['id'].toString();
                    final l = leads
                        .where(
                          (x) =>
                              x['assigned_to'] == id &&
                              x['status'] != 'converted' &&
                              x['status'] != 'lost',
                        )
                        .length;
                    final t = tasks
                        .where(
                          (x) =>
                              x['assigned_to'] == id &&
                              x['status'] != 'completed',
                        )
                        .length;
                    final over = tasks
                        .where((x) => x['assigned_to'] == id && isOverdue(x))
                        .length;
                    final on = att.any(
                      (a) =>
                          a['user_id'].toString() == id &&
                          a['check_in_at'] != null &&
                          a['check_out_at'] == null,
                    );
                    return Row(
                      children: [
                        Icon(
                          on ? Icons.circle : Icons.circle_outlined,
                          size: 12,
                          color: on
                              ? AppColors.statusConverted
                              : AppColors.textMuted,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            str(p['full_name']) ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            '$l leads \u00B7 $t tasks${over > 0 ? ' ($over late)' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 12,
                              color: over > 0
                                  ? Colors.red
                                  : AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- employee: week
  Widget _weekSummary(List<Rec> leads, List<Rec> tasks, List<Rec> fus) {
    final now = DateTime.now();
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    bool thisWeek(dynamic v) {
      final d = parseDt(v);
      return d != null && !d.isBefore(weekStart);
    }

    final handled = leads.where((l) => thisWeek(l['updated_at'])).length;
    final doneTasks = tasks
        .where((t) => t['status'] == 'completed' && thisWeek(t['updated_at']))
        .length;
    final doneFus = fus
        .where((f) => f['status'] == 'done' && thisWeek(f['completed_at']))
        .length;
    final converted = leads
        .where((l) => l['status'] == 'converted' && thisWeek(l['closed_at']))
        .length;

    Widget stat(String v, String t, IconData i, Color c) => Expanded(
      child: Column(
        children: [
          Icon(i, color: c, size: 22),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              v,
              style: TextStyle(
                fontSize: 20,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            stat('$handled', 'Leads handled', Icons.tv, AppColors.statusNew),
            stat(
              '$converted',
              'Converted',
              Icons.verified,
              AppColors.statusConverted,
            ),
            stat(
              '$doneTasks',
              'Tasks completed',
              Icons.task_alt,
              AppColors.brandTeal,
            ),
            stat(
              '$doneFus',
              'Follow-ups done',
              Icons.event_available,
              Colors.purple,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------- recent leads
  Widget _recentLeads(BuildContext context, List<Rec> leads) {
    final recent = leads.take(5).toList();
    if (recent.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(14),
          child: Text('No leads yet.'),
        ),
      );
    }
    return Card(
      child: Column(
        children: [
          for (final l in recent)
            ListTile(
              dense: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => LeadDetailPage(leadId: l['id'].toString()),
                ),
              ),
              title: Text(
                str(l['customer_name']) ?? 'Unnamed',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${str(l['phone']) ?? ''}  \u00B7  ${label(str(l['source']))}  \u00B7  ${fmtDate(l['received_at'] ?? l['created_at'])}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11),
              ),
              trailing: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Pill(
                  label(str(l['status'])),
                  color: statusColor(str(l['status'])),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
