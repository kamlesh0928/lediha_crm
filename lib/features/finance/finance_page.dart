import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/queries.dart';
import '../../data/store.dart';

enum _View { day, month, year }

/// Cash book with day, month and year views: TV repair payments received, spare parts expenses, etc.
class FinancePage extends StatefulWidget {
  const FinancePage({super.key});

  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  DateTime _day = DateTime.now();
  _View _view = _View.day;

  Future<Map<String, dynamic>> _load() async => {
    'rows': await Q.finance(),
    'names': await Q.names(),
    'leads': await Q.leadsById(),
  };

  @override
  Widget build(BuildContext context) {
    final key = dateKey(_day);
    final admin = AppAuth.instance.isAdmin;

    return Scaffold(
      appBar: AppBar(title: const Text('TV Repair Cash Book')),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.brandRed,
        foregroundColor: Colors.white,
        onPressed: () => _addEntry(context),
        icon: const Icon(Icons.add),
        label: const Text(
          'Add Entry',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            width: double.infinity,
            child: SegmentedButton<_View>(
              segments: const [
                ButtonSegment(value: _View.day, label: Text('Day')),
                ButtonSegment(value: _View.month, label: Text('Month')),
                ButtonSegment(value: _View.year, label: Text('Year')),
              ],
              selected: {_view},
              onSelectionChanged: (v) => setState(() => _view = v.first),
            ),
          ),
          _periodBar(context),
          const Divider(height: 1),

          Expanded(
            child: Live<Map<String, dynamic>>(
              load: _load,
              builder: (context, data) {
                final all = data['rows'] as List<Rec>;
                final names = data['names'] as Map<String, String>;
                final leads = data['leads'] as Map<String, Rec>;
                double sum(List<Rec> l, String kind) => l
                    .where((r) => r['kind'] == kind)
                    .fold(0.0, (a, r) => a + toNum(r['amount']));
                final prefix = _view == _View.day
                    ? key
                    : _view == _View.month
                    ? key.substring(0, 7)
                    : key.substring(0, 4);
                final rows = all
                    .where(
                      (r) => (r['entry_date'] ?? '').toString().startsWith(
                        prefix,
                      ),
                    )
                    .toList();
                final inc = sum(rows, 'income'), exp = sum(rows, 'expense');
                final profit = inc - exp;

                return ListView(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 90),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Kpi(
                            'Cash In',
                            money(inc),
                            color: Colors.green.shade700,
                            icon: Icons.arrow_downward,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Kpi(
                            'Expense',
                            money(exp),
                            color: Colors.red.shade700,
                            icon: Icons.arrow_upward,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Kpi(
                            profit < 0 ? 'Loss' : 'Profit',
                            money(profit.abs()),
                            color: profit < 0
                                ? Colors.red.shade700
                                : AppColors.brandTealDark,
                            icon: Icons.account_balance_wallet,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_view == _View.year)
                      ..._yearRows(all)
                    else ...[
                      if (rows.isEmpty)
                        const EmptyState(
                          'No income or expense entries for this period.',
                          icon: Icons.payments,
                        ),
                      ..._groupedRows(rows, names, leads, admin),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodBar(BuildContext context) {
    final now = DateTime.now();
    String text;
    VoidCallback? prev, next;
    if (_view == _View.day) {
      text = sameDay(_day, now) ? 'Today (${fmtDate(_day)})' : fmtDate(_day);
      prev = () => setState(() => _day = _day.subtract(const Duration(days: 1)));
      next = sameDay(_day, now)
          ? null
          : () => setState(() => _day = _day.add(const Duration(days: 1)));
    } else if (_view == _View.month) {
      text = DateFormat('MMMM yyyy').format(_day);
      prev = () => setState(() => _day = DateTime(_day.year, _day.month - 1, 1));
      next = (_day.year == now.year && _day.month == now.month)
          ? null
          : () => setState(() {
              final n = DateTime(_day.year, _day.month + 1, 1);
              _day = (n.year == now.year && n.month == now.month) ? now : n;
            });
    } else {
      text = '${_day.year}';
      prev = () => setState(() => _day = DateTime(_day.year - 1, 1, 1));
      next = _day.year == now.year
          ? null
          : () => setState(() {
              final n = DateTime(_day.year + 1, 1, 1);
              _day = n.year == now.year ? now : n;
            });
    }
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left, color: AppColors.brandRed),
            onPressed: prev,
          ),
          Expanded(
            child: TextButton.icon(
              icon: const Icon(
                Icons.calendar_today,
                size: 16,
                color: AppColors.brandRed,
              ),
              label: Text(
                text,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              onPressed: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _day,
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now(),
                  builder: (c, child) => Theme(
                    data: Theme.of(c).copyWith(
                      colorScheme: const ColorScheme.light(
                        primary: AppColors.brandRed,
                        onPrimary: Colors.white,
                      ),
                    ),
                    child: child!,
                  ),
                );
                if (d != null) setState(() => _day = d);
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right, color: AppColors.brandRed),
            onPressed: next,
          ),
        ],
      ),
    );
  }

  /// Year view: one row per month. Tap a month to open its transactions.
  List<Widget> _yearRows(List<Rec> all) {
    final out = <Widget>[];
    for (var m = 1; m <= 12; m++) {
      final pre = '${_day.year}-${m.toString().padLeft(2, '0')}';
      final rs = all
          .where((r) => (r['entry_date'] ?? '').toString().startsWith(pre))
          .toList();
      double sum(String k) => rs
          .where((r) => r['kind'] == k)
          .fold(0.0, (a, r) => a + toNum(r['amount']));
      final i = sum('income'), e = sum('expense'), p = i - e;
      out.add(
        Card(
          child: ListTile(
            onTap: () => setState(() {
              _day = DateTime(_day.year, m, 1);
              _view = _View.month;
            }),
            title: Text(
              DateFormat('MMMM').format(DateTime(_day.year, m, 1)),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              'In ${money(i)}  \u00B7  Expense ${money(e)}',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: Text(
              '${p < 0 ? '-' : ''}${money(p.abs())}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: p < 0 ? Colors.red.shade800 : Colors.green.shade800,
              ),
            ),
          ),
        ),
      );
    }
    return out;
  }

  /// Entries grouped by date (newest day first), each day with its own total.
  List<Widget> _groupedRows(
    List<Rec> rows,
    Map<String, String> names,
    Map<String, Rec> leads,
    bool admin,
  ) {
    final byDay = <String, List<Rec>>{};
    for (final r in rows) {
      byDay.putIfAbsent((r['entry_date'] ?? '').toString(), () => []).add(r);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    final out = <Widget>[];
    for (final d in days) {
      final list = byDay[d]!;
      if (_view == _View.month) {
        final net = list.fold(
          0.0,
          (a, r) =>
              a + (r['kind'] == 'income' ? 1 : -1) * toNum(r['amount']),
        );
        out.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    fmtDate(DateTime.tryParse(d)),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(
                  '${net < 0 ? '-' : ''}${money(net.abs())}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: net < 0 ? Colors.red.shade800 : Colors.green.shade800,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      for (final r in list) {
        out.add(_tile(r, names, leads, admin));
      }
    }
    return out;
  }

  Widget _tile(Rec r, Map<String, String> names, Map<String, Rec> leads, bool admin) {
    final income = r['kind'] == 'income';
    final lead = r['lead_id'] == null ? null : leads[r['lead_id'].toString()];
    final extra = [
      if (lead != null) 'Lead: ${lead['customer_name']}',
      if (admin) names[r['created_by']] ?? '',
    ].where((e) => e.isNotEmpty).join(' \u00B7 ');
    final note = str(r['note']) ?? '';
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: income ? Colors.green.shade50 : Colors.red.shade50,
          child: Icon(
            income ? Icons.south_west : Icons.north_east,
            color: income ? Colors.green : Colors.red,
            size: 18,
          ),
        ),
        title: Row(
          children: [
            Text(
              '${income ? '+' : '-'} ${money(toNum(r['amount']))}',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: income ? Colors.green.shade800 : Colors.red.shade800,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                str(r['category']) ?? '',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        subtitle: Text(
          'By ${label(str(r['pay_mode']))}'
          '${extra.isNotEmpty ? ' \u00B7 $extra' : ''}'
          '${note.isNotEmpty ? '\n$note' : ''}',
          style: const TextStyle(fontSize: 12),
        ),
        isThreeLine: note.isNotEmpty,
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline, color: Colors.grey, size: 20),
          onPressed: () async {
            if (await confirmDialog(
              context,
              'Delete cash entry?',
              'It will be removed from daily, monthly and yearly totals.',
            )) {
              await Store.put('finance_entries', {...r, 'is_deleted': true});
            }
          },
        ),
      ),
    );
  }

  Future<void> _addEntry(BuildContext context) async {
    String kind = 'income', category = incomeCategories.first, mode = 'cash';
    final amount = TextEditingController();
    final note = TextEditingController();

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sc) => StatefulBuilder(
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
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(
                      value: 'income',
                      label: Text('Income (Received)'),
                    ),
                    ButtonSegment(
                      value: 'expense',
                      label: Text('Expense (Spent)'),
                    ),
                  ],
                  selected: {kind},
                  onSelectionChanged: (s) => setS(() {
                    kind = s.first;
                    category = kind == 'income'
                        ? incomeCategories.first
                        : expenseCategories.first;
                  }),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Amount (\u20B9) *',
                    prefixIcon: Icon(Icons.currency_rupee, size: 20),
                  ),
                ),
                const SizedBox(height: 10),
                dropdown<String>(
                  label: 'Category',
                  value: category,
                  items: stringItems(
                    kind == 'income' ? incomeCategories : expenseCategories,
                    pretty: false,
                  ),
                  onChanged: (v) => setS(() => category = v ?? category),
                ),
                const SizedBox(height: 10),
                dropdown<String>(
                  label: 'Payment Mode',
                  value: mode,
                  items: stringItems(payModes),
                  onChanged: (v) => setS(() => mode = v ?? mode),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(
                    labelText:
                        'Notes (customer name, TV brand, receipt / bill no)',
                    prefixIcon: Icon(Icons.notes, size: 20),
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.brandRed,
                    ),
                    onPressed: () async {
                      final a = double.tryParse(amount.text.trim());
                      if (a == null || a <= 0) {
                        toast(sc, 'Please enter a valid amount.');
                        return;
                      }
                      await Store.put('finance_entries', {
                        'entry_date': dateKey(_view == _View.day ? _day : DateTime.now()),
                        'kind': kind,
                        'amount': a,
                        'category': category,
                        'pay_mode': mode,
                        'note': note.text.trim().isEmpty
                            ? null
                            : note.text.trim(),
                        'created_by': AppAuth.instance.uid,
                        'is_deleted': false,
                      });
                      if (sc.mounted) Navigator.pop(sc);
                    },
                    child: const Text(
                      'Save Cash Entry',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
