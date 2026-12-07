import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/queries.dart';
import '../../data/store.dart';

/// Money for one TV repair: what the customer paid, what we spent, and the profit.
/// Every entry is saved in the Cash Book (linked to this lead), so it is
/// automatically part of the daily, monthly and yearly totals.
class LeadMoneySection extends StatelessWidget {
  const LeadMoneySection({super.key, required this.leadId});
  final String leadId;

  Future<List<Rec>> _load() async => (await Q.finance())
      .where((r) => r['lead_id']?.toString() == leadId)
      .toList();

  @override
  Widget build(BuildContext context) {
    final admin = AppAuth.instance.isAdmin;
    return Live<List<Rec>>(
      load: _load,
      builder: (context, rows) {
        double sum(String kind) => rows
            .where((r) => r['kind'] == kind)
            .fold(0.0, (a, r) => a + toNum(r['amount']));
        final paid = sum('income'), spent = sum('expense');
        final profit = paid - spent;

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Kpi(
                        'Customer Paid',
                        money(paid),
                        color: Colors.green.shade700,
                        icon: Icons.south_west,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Kpi(
                        'Our Expense',
                        money(spent),
                        color: Colors.red.shade700,
                        icon: Icons.north_east,
                      ),
                    ),
                    if (admin) ...[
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
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.green.shade700,
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Payment'),
                        onPressed: () =>
                            addLeadMoney(context, leadId, 'income'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.red.shade700,
                        ),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add Expense'),
                        onPressed: () =>
                            addLeadMoney(context, leadId, 'expense'),
                      ),
                    ),
                  ],
                ),
                if (rows.isNotEmpty) const SizedBox(height: 6),
                for (final r in rows)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      r['kind'] == 'income' ? Icons.south_west : Icons.north_east,
                      size: 18,
                      color: r['kind'] == 'income' ? Colors.green : Colors.red,
                    ),
                    title: Text(
                      '${r['kind'] == 'income' ? '+' : '-'} ${money(toNum(r['amount']))}  ${str(r['category']) ?? ''}',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: r['kind'] == 'income'
                            ? Colors.green.shade800
                            : Colors.red.shade800,
                      ),
                    ),
                    subtitle: Text(
                      '${fmtDate(r['entry_date'])} \u00B7 ${label(str(r['pay_mode']))}'
                      '${(str(r['note']) ?? '').isNotEmpty ? ' \u00B7 ${r['note']}' : ''}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: IconButton(
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 19,
                        color: Colors.grey,
                      ),
                      onPressed: () async {
                        if (await confirmDialog(
                          context,
                          'Delete this entry?',
                          'It will also be removed from the cash book totals.',
                        )) {
                          await Store.put('finance_entries', {
                            ...r,
                            'is_deleted': true,
                          });
                        }
                      },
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

/// Bottom sheet to add a payment (income) or an expense for one lead.
Future<void> addLeadMoney(
  BuildContext context,
  String leadId,
  String kind,
) async {
  final isIncome = kind == 'income';
  final cats = isIncome ? incomeCategories : expenseCategories;
  String category = cats.first, mode = 'cash';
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
              Text(
                isIncome ? 'Payment received from customer' : 'Expense on this repair',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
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
                items: stringItems(cats, pretty: false),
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
                  labelText: 'Note (part name, bill no)',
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
                      'entry_date': dateKey(DateTime.now()),
                      'kind': kind,
                      'amount': a,
                      'category': category,
                      'pay_mode': mode,
                      'note': note.text.trim().isEmpty ? null : note.text.trim(),
                      'lead_id': leadId,
                      'created_by': AppAuth.instance.uid,
                      'is_deleted': false,
                    });
                    if (sc.mounted) Navigator.pop(sc);
                  },
                  child: const Text(
                    'Save',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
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

/// Used by the "new lead" form: saves the optional first payment / expense.
Future<void> saveLeadMoneyAtCreate(
  String leadId, {
  double? paid,
  double? spent,
}) async {
  final today = dateKey(DateTime.now());
  Future<void> add(String kind, double a, String cat) =>
      Store.put('finance_entries', {
        'entry_date': today,
        'kind': kind,
        'amount': a,
        'category': cat,
        'pay_mode': 'cash',
        'lead_id': leadId,
        'created_by': AppAuth.instance.uid,
        'is_deleted': false,
      });
  if (paid != null && paid > 0) await add('income', paid, 'Repair charges');
  if (spent != null && spent > 0) await add('expense', spent, 'Spare parts');
}
