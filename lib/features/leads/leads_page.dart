import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/csv_export.dart';
import '../../data/queries.dart';
import '../followups/followups_page.dart';
import '../../data/delete_actions.dart';
import 'lead_detail_page.dart';
import 'lead_filter_sheet.dart';
import 'lead_form_page.dart';
import 'leads_filter.dart';

class LeadsPage extends StatefulWidget {
  const LeadsPage({super.key});

  @override
  State<LeadsPage> createState() => _LeadsPageState();
}

class _LeadsPageState extends State<LeadsPage> {
  String _q = '';
  final _searchCtl = TextEditingController();
  LeadsFilter _f = const LeadsFilter();
  List<Rec> _staff = [];

  @override
  void initState() {
    super.initState();
    leadsFilterRequest.addListener(_applyRequest);
    final r = leadsFilterRequest
        .value; // a dashboard card may have asked for a filter already
    if (r != null) {
      _f = r;
      leadsFilterRequest.value = null;
    }
    Q.staff().then((s) {
      if (mounted) setState(() => _staff = s);
    });
  }

  @override
  void dispose() {
    leadsFilterRequest.removeListener(_applyRequest);
    _searchCtl.dispose();
    super.dispose();
  }

  void _applyRequest() {
    final r = leadsFilterRequest.value;
    if (r == null) return;
    leadsFilterRequest.value = null;
    _searchCtl.clear();
    setState(() {
      _f = r;
      _q = '';
    });
  }

  Future<Map<String, dynamic>> _load() async => {
    'leads': await Q.leads(),
    'names': await Q.names(),
  };

  bool _matches(Rec l, String q) {
    final status = l['status'];
    final open = status != 'converted' && status != 'lost';
    final ok = switch (_f.status) {
      'all' => true,
      'unassigned' => l['assigned_to'] == null && open,
      'hot' => l['priority'] == 'hot' && open,
      'open' => open,
      _ => status == _f.status,
    };
    if (!ok) return false;
    if (_f.source != null && l['source'] != _f.source) return false;
    if (_f.ownerId != null && l['assigned_to'] != _f.ownerId) return false;
    if (_f.followupDue) {
      final d = parseDt(l['next_followup_at']);
      if (!open || d == null || d.isAfter(endOfToday())) return false;
    }
    final received = parseDt(l['received_at'] ?? l['created_at']);
    if (_f.from != null) {
      final f = _f.from!;
      if (received == null ||
          received.isBefore(DateTime(f.year, f.month, f.day)))
        return false;
    }
    if (_f.to != null) {
      final t = _f.to!;
      if (received == null ||
          received.isAfter(DateTime(t.year, t.month, t.day, 23, 59, 59)))
        return false;
    }
    if (q.isEmpty) return true;
    return (l['customer_name'] ?? '').toString().toLowerCase().contains(q) ||
        (l['phone'] ?? '').toString().contains(q) ||
        (l['tv_brand'] ?? '').toString().toLowerCase().contains(q) ||
        (l['tv_model'] ?? '').toString().toLowerCase().contains(q) ||
        (l['issue'] ?? '').toString().toLowerCase().contains(q);
  }

  Future<void> _openFilters() async {
    final r = await showLeadFilterSheet(context, _f, _staff);
    if (r != null) setState(() => _f = r);
  }

  @override
  Widget build(BuildContext context) {
    final admin = AppAuth.instance.isAdmin;
    final chips = ['all', if (admin) 'unassigned', 'hot', ...leadStatuses];
    final extra = _f.extraCount;

    return Scaffold(
      floatingActionButton: admin
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.brandRed,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const LeadFormPage()),
              ),
              icon: const Icon(Icons.add),
              label: const Text(
                'Add TV Lead',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          : null,
      body: Column(
        children: [
          // Search + filter button
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: InputDecoration(
                      prefixIcon: const Icon(
                        Icons.search,
                        color: AppColors.brandRed,
                        size: 20,
                      ),
                      hintText: 'Search name, phone, TV model...',
                      suffixIcon: _q.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchCtl.clear();
                                setState(() => _q = '');
                              },
                            )
                          : null,
                    ),
                    controller: _searchCtl,
                    onChanged: (v) => setState(() => _q = v),
                  ),
                ),
                const SizedBox(width: 8),
                Badge(
                  isLabelVisible: extra > 0,
                  label: Text('$extra'),
                  backgroundColor: AppColors.brandRed,
                  child: IconButton.filledTonal(
                    tooltip: 'Filters',
                    onPressed: _openFilters,
                    icon: const Icon(Icons.tune),
                  ),
                ),
              ],
            ),
          ),

          // Status chips
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final f in chips)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: ChoiceChip(
                      label: Text(label(f)),
                      selected: _f.status == f,
                      selectedColor: AppColors.brandRed.withAlpha(25),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: _f.status == f
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _f.status == f
                            ? AppColors.brandRed
                            : AppColors.textPrimary,
                      ),
                      onSelected: (_) =>
                          setState(() => _f = _f.copyWith(status: f)),
                    ),
                  ),
              ],
            ),
          ),

          Expanded(
            child: Live<Map<String, dynamic>>(
              load: _load,
              builder: (context, data) {
                final all = data['leads'] as List<Rec>;
                final names = data['names'] as Map<String, String>;
                final phoneCount = <String, int>{};
                for (final l in all) {
                  final n = normPhone(str(l['phone']));
                  if (n.isNotEmpty) phoneCount[n] = (phoneCount[n] ?? 0) + 1;
                }
                final q = _q.trim().toLowerCase();
                final list = all.where((l) => _matches(l, q)).toList();
                final filtered = !_f.isDefault || q.isNotEmpty;

                return Column(
                  children: [
                    // Result count, clear and export
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${list.length} of ${all.length} leads',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          if (filtered)
                            TextButton(
                              onPressed: () {
                                _searchCtl.clear();
                                setState(() {
                                  _f = const LeadsFilter();
                                  _q = '';
                                });
                              },
                              child: const Text('Clear filters'),
                            ),
                          if (admin)
                            TextButton.icon(
                              onPressed: list.isEmpty
                                  ? null
                                  : () async {
                                      final n = await CsvExport.shareRows(
                                        'leads_filtered',
                                        list,
                                      );
                                      if (context.mounted && n == 0)
                                        toast(context, 'Nothing to export.');
                                    },
                              icon: const Icon(Icons.ios_share, size: 16),
                              label: const Text('Export'),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: list.isEmpty
                          ? const EmptyState(
                              'No TV repair leads match these filters.',
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.only(
                                bottom: 90,
                                top: 4,
                              ),
                              itemCount: list.length,
                              itemBuilder: (_, i) {
                                final l = list[i];
                                final dup =
                                    (phoneCount[normPhone(str(l['phone']))] ??
                                        0) >
                                    1;
                                final assignee = names[l['assigned_to']];
                                final phone = str(l['phone']);
                                final tvBrand = str(l['tv_brand']);
                                final tvModel = str(l['tv_model']);
                                final issue = str(l['issue']);

                                return Card(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 5,
                                  ),
                                  child: InkWell(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => LeadDetailPage(
                                          leadId: l['id'].toString(),
                                        ),
                                      ),
                                    ),
                                    onLongPress: admin
                                        ? () => Deletes.lead(context, l)
                                        : null,
                                    borderRadius: BorderRadius.circular(14),
                                    child: Padding(
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          // Top Row: Customer Name, Duplicate Warning, Status
                                          Row(
                                            children: [
                                              if (l['priority'] == 'hot') ...[
                                                const Icon(
                                                  Icons.local_fire_department,
                                                  size: 18,
                                                  color: AppColors.brandRed,
                                                ),
                                                const SizedBox(width: 4),
                                              ],
                                              Expanded(
                                                child: Text(
                                                  str(l['customer_name']) ??
                                                      'Unnamed Customer',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                              ),
                                              if (dup) ...[
                                                const Tooltip(
                                                  message:
                                                      'Possible duplicate phone number',
                                                  child: Icon(
                                                    Icons.warning_amber,
                                                    size: 16,
                                                    color: Colors.orange,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                              ],
                                              Pill(
                                                (str(l['service_status']) ?? '').isNotEmpty
                                                    ? (str(l['service_status'])!.length > 22
                                                        ? '${str(l['service_status'])!.substring(0, 22)}...'
                                                        : str(l['service_status'])!)
                                                    : label(str(l['status'])),
                                                color: statusColor(
                                                  str(l['status']),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 6),

                                          // TV Info Badge & Issue
                                          Row(
                                            children: [
                                              if (tvBrand != null &&
                                                  tvBrand.isNotEmpty) ...[
                                                TvBadge(
                                                  brand: tvBrand,
                                                  model: tvModel,
                                                ),
                                                const SizedBox(width: 6),
                                              ],
                                              if (issue != null &&
                                                  issue.isNotEmpty)
                                                Expanded(
                                                  child: Text(
                                                    issue,
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: AppColors
                                                          .textSecondary,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),

                                          // Bottom Row: Phone, Area, Assignee & Quick Actions
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  '${phone ?? 'No phone'}'
                                                  '${l['area'] != null ? ' \u00B7 ${l['area']}' : ''}'
                                                  '${assignee != null ? ' \u00B7 $assignee' : (admin ? ' \u00B7 Unassigned' : '')}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: AppColors.textMuted,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  if (phone != null &&
                                                      phone.isNotEmpty) ...[
                                                    InkWell(
                                                      onTap: () =>
                                                          callNumber(phone),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            6,
                                                          ),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.all(
                                                              5,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: AppColors
                                                              .brandTeal
                                                              .withAlpha(20),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        child: const Icon(
                                                          Icons.call,
                                                          size: 16,
                                                          color: AppColors
                                                              .brandTeal,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    InkWell(
                                                      onTap: () =>
                                                          whatsappNumber(phone),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            6,
                                                          ),
                                                      child: Container(
                                                        padding:
                                                            const EdgeInsets.all(
                                                              5,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: Colors.green
                                                              .withAlpha(20),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6,
                                                              ),
                                                        ),
                                                        child: const Icon(
                                                          Icons.chat,
                                                          size: 16,
                                                          color: Colors.green,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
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
        ],
      ),
    );
  }
}
