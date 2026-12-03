import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/queries.dart';
import 'leads_filter.dart';

/// Bottom sheet with the extra lead filters (source, owner, received dates, follow-up due).
/// Returns the new filter, or null if the user closed it without applying.
Future<LeadsFilter?> showLeadFilterSheet(
  BuildContext context,
  LeadsFilter current,
  List<Rec> staff,
) {
  return showModalBottomSheet<LeadsFilter>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sc) {
      var f = current;
      return StatefulBuilder(
        builder: (sc, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.of(sc).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filter leads',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                dropdown<String?>(
                  label: 'Source',
                  value: f.source,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Any source'),
                    ),
                    for (final s in leadSources)
                      DropdownMenuItem<String?>(
                        value: s,
                        child: Text(label(s)),
                      ),
                  ],
                  onChanged: (v) => setS(() => f = f.copyWith(source: v)),
                ),
                if (AppAuth.instance.isAdmin) ...[
                  const SizedBox(height: 10),
                  dropdown<String?>(
                    label: 'Owner',
                    value: f.ownerId,
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Anyone'),
                      ),
                      for (final p in staff)
                        DropdownMenuItem<String?>(
                          value: p['id'].toString(),
                          child: Text(str(p['full_name']) ?? ''),
                        ),
                    ],
                    onChanged: (v) => setS(() => f = f.copyWith(ownerId: v)),
                  ),
                ],
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  activeThumbColor: AppColors.brandRed,
                  title: const Text('Follow-up due today or overdue'),
                  value: f.followupDue,
                  onChanged: (v) => setS(() => f = f.copyWith(followupDue: v)),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Received between',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: sc,
                            initialDate: f.from ?? DateTime.now(),
                            firstDate: DateTime(2024),
                            lastDate: DateTime.now().add(
                              const Duration(days: 1),
                            ),
                          );
                          if (d != null) setS(() => f = f.copyWith(from: d));
                        },
                        child: Text(
                          f.from == null ? 'From' : fmtDate(f.from),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final d = await showDatePicker(
                            context: sc,
                            initialDate: f.to ?? DateTime.now(),
                            firstDate: DateTime(2024),
                            lastDate: DateTime.now().add(
                              const Duration(days: 1),
                            ),
                          );
                          if (d != null) setS(() => f = f.copyWith(to: d));
                        },
                        child: Text(
                          f.to == null ? 'To' : fmtDate(f.to),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(sc, const LeadsFilter()),
                        child: const Text('Reset all'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(sc, f),
                        child: const Text('Apply'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
