import 'package:flutter/foundation.dart';

/// What the Leads list is filtered by. Also used by the dashboard cards: tapping "New leads"
/// opens the Leads tab already filtered.
class LeadsFilter {
  const LeadsFilter({
    this.status =
        'all', // all | unassigned | hot | open | new | contacted | follow_up | converted | lost
    this.source,
    this.ownerId,
    this.followupDue = false,
    this.from,
    this.to,
  });

  final String status;
  final String? source;
  final String? ownerId;
  final bool followupDue; // next follow-up is due today or overdue
  final DateTime? from; // received on or after
  final DateTime? to; // received on or before

  bool get isDefault =>
      status == 'all' &&
      source == null &&
      ownerId == null &&
      !followupDue &&
      from == null &&
      to == null;

  /// How many extra filters (besides the status chips) are active.
  int get extraCount =>
      (source != null ? 1 : 0) +
      (ownerId != null ? 1 : 0) +
      (followupDue ? 1 : 0) +
      (from != null || to != null ? 1 : 0);

  LeadsFilter copyWith({
    String? status,
    Object? source = _keep,
    Object? ownerId = _keep,
    bool? followupDue,
    Object? from = _keep,
    Object? to = _keep,
  }) => LeadsFilter(
    status: status ?? this.status,
    source: identical(source, _keep) ? this.source : source as String?,
    ownerId: identical(ownerId, _keep) ? this.ownerId : ownerId as String?,
    followupDue: followupDue ?? this.followupDue,
    from: identical(from, _keep) ? this.from : from as DateTime?,
    to: identical(to, _keep) ? this.to : to as DateTime?,
  );
}

const Object _keep = Object();

/// Set by other screens to ask the Leads tab to apply a filter; the tab clears it once applied.
final ValueNotifier<LeadsFilter?> leadsFilterRequest =
    ValueNotifier<LeadsFilter?>(null);
