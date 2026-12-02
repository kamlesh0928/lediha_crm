import 'package:flutter/material.dart';
import '../../core/permissions.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/app_auth.dart';
import '../../data/csv_export.dart';
import '../../data/push_service.dart';
import '../../data/queries.dart';
import '../../data/store.dart';
import '../../data/sync_service.dart';
import '../chat/chat_pages.dart';
import '../followups/followups_page.dart';
import '../leads/leads_filter.dart';
import '../leads/leads_page.dart';
import '../location/location_service.dart';
import '../location/my_location_page.dart';
import '../location/team_map_page.dart';
import '../more/more_page.dart';
import '../more/notifications_page.dart';
import '../tasks/tasks_page.dart';
import 'dashboard_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _i = 0;

  /// Tabs are built the first time they are opened (not all at start-up), which makes the app open faster.
  final Set<int> _opened = {0};
  static const _titles = [
    'LEDiHA',
    'Service Leads',
    'Follow-ups',
    'Team Chat',
    'More',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SyncService.instance.listen();
    LocationService.syncWithDuty();
    CsvExport.autoDaily();
    WidgetsBinding.instance.addPostFrameCallback((_) => _startupPrompts());
  }

  /// First sign-in: show what the app needs, then (once) offer notifications.
  Future<void> _startupPrompts() async {
    if (!mounted) return;
    await Permissions.showIntroOnce(context);
    if (!mounted) return;
    // Location: explain and ask once at the start (admin: your own position; employee: for duty).
    if (await Store.getMeta('loc_asked') != '1') {
      await Store.setMeta('loc_asked', '1');
      if (!mounted) return;
      await LocationService.ensureReady(context);
      if (!mounted) return;
    }
    await PushService.instance.start(context);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      SyncService.instance.syncAll();
      LocationService.syncWithDuty();
    }
  }

  void _go(int tab, {LeadsFilter? leads}) {
    if (leads != null) leadsFilterRequest.value = leads;
    setState(() {
      _i = tab;
      _opened.add(tab);
    });
  }

  Widget _page(int i) => switch (i) {
    0 => DashboardPage(onGo: _go),
    1 => const LeadsPage(),
    2 => const FollowupsPage(),
    3 => const ChatListPage(),
    _ => const MorePage(),
  };

  @override
  Widget build(BuildContext context) {
    final isAdmin = AppAuth.instance.isAdmin;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: _i == 0
            ? const _BrandTitle()
            : Text(_titles[_i], maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          // Admin: team map. Employee: my location status (green dot = being shared).
          ValueListenableBuilder<bool>(
            valueListenable: LocationService.isTracking,
            builder: (context, tracking, _) => IconButton(
              tooltip: isAdmin
                  ? 'Team location map'
                  : (tracking ? 'Location is ON' : 'Location is OFF'),
              icon: Badge(
                isLabelVisible: !isAdmin,
                smallSize: 9,
                backgroundColor: tracking
                    ? Colors.lightGreenAccent
                    : AppColors.brandYellow,
                child: Icon(
                  isAdmin
                      ? Icons.map_outlined
                      : (tracking ? Icons.gps_fixed : Icons.gps_off),
                ),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      isAdmin ? const TeamMapPage() : const MyLocationPage(),
                ),
              ),
            ),
          ),

          // Cloud sync
          ValueListenableBuilder<int>(
            valueListenable: Store.pendingCount,
            builder: (_, n, _) => IconButton(
              tooltip: n > 0
                  ? '$n change(s) waiting to upload'
                  : 'All changes uploaded',
              icon: Badge(
                label: Text('$n'),
                isLabelVisible: n > 0,
                backgroundColor: AppColors.brandYellow,
                textColor: Colors.black,
                child: Icon(
                  n > 0
                      ? Icons.cloud_upload_outlined
                      : Icons.cloud_done_outlined,
                ),
              ),
              onPressed: () {
                SyncService.instance.syncAll();
                toast(
                  context,
                  n > 0
                      ? 'Uploading $n change(s)...'
                      : 'Everything is up to date.',
                );
              },
            ),
          ),

          // Notifications: unread alerts + tasks that are overdue or due within the hour
          Live<Map<String, dynamic>>(
            load: () async => {
              'n': await Q.notifications(),
              't': await Q.tasks(),
            },
            builder: (context, d) {
              final unread = (d['n'] as List<Rec>)
                  .where((n) => n['read_at'] == null)
                  .length;
              final due = (d['t'] as List<Rec>)
                  .where((t) => isOverdue(t) || isDueSoon(t))
                  .length;
              final total = unread + due;
              return IconButton(
                tooltip: 'Notifications',
                icon: Badge(
                  label: Text('$total'),
                  isLabelVisible: total > 0,
                  backgroundColor: AppColors.brandYellow,
                  textColor: Colors.black,
                  child: const Icon(Icons.notifications_none),
                ),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationsPage()),
                ),
              );
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: _i,
        children: [
          for (var i = 0; i < 5; i++)
            _opened.contains(i) ? _page(i) : const SizedBox.shrink(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _i,
        onDestinationSelected: (i) => _go(i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.tv_outlined),
            selectedIcon: Icon(Icons.tv),
            label: 'Leads',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_repeat_outlined),
            selectedIcon: Icon(Icons.event_repeat),
            label: 'Follow-ups',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu),
            selectedIcon: Icon(Icons.menu_open),
            label: 'More',
          ),
        ],
      ),
    );
  }
}

/// App bar title on the home tab: the complete logo picture (LED + TV) on a white badge.
class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Image.asset(
            'assets/images/logo_wide.png',
            height: 30,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            errorBuilder: (_, _, _) => const Text(
              'LEDiHA',
              style: TextStyle(
                color: AppColors.brandRed,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        const Flexible(
          child: Text(
            'CRM',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}
