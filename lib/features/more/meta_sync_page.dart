import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/env.dart';
import '../../core/theme.dart';
import '../../core/util.dart';
import '../../core/widgets.dart';
import '../../data/queries.dart';

/// Admin: is the Facebook / Instagram / WhatsApp connection working? What arrived, what failed, retry.
class MetaSyncPage extends StatefulWidget {
  const MetaSyncPage({super.key});

  @override
  State<MetaSyncPage> createState() => _MetaSyncPageState();
}

class _MetaSyncPageState extends State<MetaSyncPage> {
  Map<String, dynamic>? _cfg;
  String? _cfgError;
  String? _error;
  List<Rec> _events = [];
  bool _loading = true;
  String? _retrying;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final sb = Supabase.instance.client;
    try {
      final rows = await sb
          .from('meta_events')
          .select(
            'id,external_event_id,source,status,error,received_at,attempts',
          )
          .order('received_at', ascending: false)
          .limit(100);
      _events = List<Rec>.from(rows);
      _error = null;
    } catch (e) {
      _error = 'Could not load events. This list needs an internet connection.';
    }
    try {
      final res = await sb.functions.invoke(
        'meta-webhook',
        body: {'action': 'status'},
      );
      final data = res.data;
      _cfg = data is Map
          ? Map<String, dynamic>.from(data['configured'] as Map)
          : null;
      _cfgError = _cfg == null ? 'Unexpected answer from the function.' : null;
    } catch (_) {
      _cfg = null;
      _cfgError =
          'The meta-webhook function is not deployed (or is an older version). See SETUP.md, Meta leads.';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _retry(Rec ev) async {
    setState(() => _retrying = ev['id'].toString());
    String msg;
    try {
      final res = await Supabase.instance.client.functions.invoke(
        'meta-webhook',
        body: {'action': 'retry', 'event_id': ev['id']},
      );
      final ok = res.data is Map && (res.data as Map)['ok'] == true;
      msg = ok
          ? 'Retried: the lead was created.'
          : 'Retried, but it failed again. See the error below.';
    } on FunctionException catch (e) {
      final d = e.details;
      msg = d is Map && d['error'] != null
          ? d['error'].toString()
          : 'Retry failed (${e.status}).';
    } catch (_) {
      msg = 'No internet connection.';
    }
    if (mounted) {
      setState(() => _retrying = null);
      toast(context, msg);
    }
    await _load();
  }

  IconData _icon(String? s) => switch (s) {
    'whatsapp' => Icons.chat,
    'instagram' => Icons.camera_alt_outlined,
    'messenger' => Icons.messenger_outline,
    _ => Icons.facebook,
  };

  @override
  Widget build(BuildContext context) {
    final url = '${Env.supabaseUrl}/functions/v1/meta-webhook';
    final ok = _events
        .where((e) => e['status'] == 'processed' || e['status'] == 'duplicate')
        .toList();
    final lastOk = ok.isEmpty ? null : ok.first['received_at'];
    final dayAgo = DateTime.now().subtract(const Duration(hours: 24));
    final failed24 = _events
        .where(
          (e) =>
              e['status'] == 'failed' &&
              (parseDt(e['received_at'])?.isAfter(dayAgo) ?? false),
        )
        .length;

    Widget check(String t, bool? v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            v == true
                ? Icons.check_circle
                : (v == null ? Icons.help_outline : Icons.cancel),
            size: 18,
            color: v == true
                ? AppColors.statusConverted
                : (v == null ? AppColors.textMuted : AppColors.brandRedDark),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(t, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Social Media Leads'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  // ---- connection
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Connection',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 8),
                          if (_cfgError != null)
                            Text(
                              _cfgError!,
                              style: const TextStyle(
                                color: AppColors.brandRedDark,
                                fontSize: 12,
                              ),
                            )
                          else ...[
                            check(
                              'Verify token is set',
                              _cfg?['verify_token'] as bool?,
                            ),
                            check(
                              'App secret is set',
                              _cfg?['app_secret'] as bool?,
                            ),
                            check(
                              'Page access token is set (values are never shown)',
                              _cfg?['page_token'] as bool?,
                            ),
                          ],
                          const SizedBox(height: 8),
                          const Text(
                            'Callback URL to enter in Meta:',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Row(
                            children: [
                              Expanded(
                                child: SelectableText(
                                  url,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Copy',
                                icon: const Icon(Icons.copy, size: 18),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: url));
                                  toast(context, 'Copied.');
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ---- health
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 92,
                          child: Kpi(
                            'Last lead received',
                            lastOk == null ? 'never' : fmtDateTime(lastOk),
                            icon: Icons.history,
                            color: AppColors.brandTeal,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 92,
                          child: Kpi(
                            'Failed (24 h)',
                            '$failed24',
                            icon: Icons.error_outline,
                            color: failed24 > 0
                                ? AppColors.brandRedDark
                                : AppColors.statusConverted,
                          ),
                        ),
                      ),
                    ],
                  ),

                  // ---- how form fields map to CRM fields
                  const SectionTitle('Field mapping'),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        children: const [
                          _Map(
                            'full_name / first + last name',
                            'Customer name',
                          ),
                          _Map('phone_number / phone', 'Phone'),
                          _Map('email', 'Email'),
                          _Map('city', 'Area'),
                          _Map('tv_brand, tv_model', 'TV brand, model'),
                          _Map('tv_issue / issue', 'Problem'),
                          _Map('campaign name', 'Campaign'),
                          _Map('any other question', 'Notes'),
                          _Map(
                            'WhatsApp number / DM sender',
                            'Lead with the first message in Notes',
                          ),
                        ],
                      ),
                    ),
                  ),

                  // ---- events
                  SectionTitle('Recent events (${_events.length})'),
                  if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: AppColors.brandRedDark),
                    ),
                  if (_events.isEmpty && _error == null)
                    const EmptyState('No lead events yet.'),
                  for (final e in _events.take(60))
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  _icon(str(e['source'])),
                                  size: 20,
                                  color: AppColors.brandTeal,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${label(str(e['source']))}  \u00B7  ${fmtDateTime(e['received_at'])}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Pill(
                                    label(str(e['status'])),
                                    color: e['status'] == 'failed'
                                        ? AppColors.brandRedDark
                                        : (e['status'] == 'duplicate'
                                              ? AppColors.statusContacted
                                              : AppColors.statusConverted),
                                  ),
                                ),
                              ],
                            ),
                            if ((str(e['error']) ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  str(e['error'])!,
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            if (e['status'] == 'failed')
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton.icon(
                                  onPressed: _retrying == e['id'].toString()
                                      ? null
                                      : () => _retry(e),
                                  icon: const Icon(Icons.replay, size: 18),
                                  label: Text(
                                    _retrying == e['id'].toString()
                                        ? 'Retrying...'
                                        : 'Retry',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }
}

class _Map extends StatelessWidget {
  const _Map(this.from, this.to);
  final String from, to;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 5,
          child: Text(
            from,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 6),
          child: Icon(Icons.arrow_forward, size: 14),
        ),
        Expanded(
          flex: 4,
          child: Text(
            to,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
