import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/app_settings.dart';
import '../../data/store.dart';

/// Admin: shift start, late allowance, and how often location is saved.
class WorkSettingsPage extends StatefulWidget {
  const WorkSettingsPage({super.key});

  @override
  State<WorkSettingsPage> createState() => _WorkSettingsPageState();
}

class _WorkSettingsPageState extends State<WorkSettingsPage> {
  late TimeOfDay _start = TimeOfDay(
    hour: AppSettings.shiftHour,
    minute: AppSettings.shiftMinute,
  );
  late int _grace = AppSettings.graceMinutes;
  late int _interval = AppSettings.locationMinutes;
  bool _busy = false;

  static const _graceOptions = [0, 5, 10, 15, 20, 30, 45, 60];
  static const _intervalOptions = [1, 2, 5, 10, 15, 30];

  Future<void> _save() async {
    setState(() => _busy = true);
    final value = {
      'shift_start_hour': _start.hour,
      'shift_start_minute': _start.minute,
      'late_grace_minutes': _grace,
      'location_interval_minutes': _interval,
    };
    await Store.put('app_settings', {'id': 'work', 'value': value});
    AppSettings.apply(value);
    if (!mounted) return;
    toast(context, 'Saved. Phones pick this up on their next sync.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Work Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('These rules apply to every employee.'),
          const SectionTitle('Attendance'),
          Card(
            child: ListTile(
              leading: const Icon(Icons.schedule, color: AppColors.brandRed),
              title: const Text('Shift starts at'),
              subtitle: const Text(
                'Arrivals after this time plus the allowance are marked Late',
              ),
              trailing: Text(
                _start.format(context),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              onTap: () async {
                final t = await showTimePicker(
                  context: context,
                  initialTime: _start,
                );
                if (t != null) setState(() => _start = t);
              },
            ),
          ),
          const SizedBox(height: 10),
          dropdown<int>(
            label: 'Late allowance (minutes)',
            value: _grace,
            items: [
              for (final m in _graceOptions)
                DropdownMenuItem(value: m, child: Text('$m min')),
            ],
            onChanged: (v) => setState(() => _grace = v ?? _grace),
          ),
          const SectionTitle('Location'),
          dropdown<int>(
            label: 'Save employee location every',
            value: _interval,
            items: [
              for (final m in _intervalOptions)
                DropdownMenuItem(value: m, child: Text('$m min')),
            ],
            onChanged: (v) => setState(() => _interval = v ?? _interval),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'Shorter = a more live map but more battery use. Takes effect the next time an employee goes on duty.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: const Text('Save settings'),
          ),
        ],
      ),
    );
  }
}
