import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_locale.dart';
import '../core/auth_provider.dart';
import '../services/calendar_reminder_sync.dart';
import '../services/calendar_notification_service.dart';
import '../services/chat_notification_service.dart';
import '../services/chat_push_service.dart';
import '../services/notification_settings.dart';
import 'admin_users_screen.dart';
import 'communities_screen.dart';
import 'social_screen.dart';
import 'home_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';

class MainScreen extends ConsumerStatefulWidget {
  const MainScreen({super.key});

  @override
  ConsumerState<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends ConsumerState<MainScreen>
    with WidgetsBindingObserver {
  int _index = 0;
  Timer? _chatTimer;
  late final _chatNotifications = ref.read(chatNotificationServiceProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncReminders());
    _startChatPush();
    _startChatNotifications();
  }

  @override
  void dispose() {
    _stopChatNotifications();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(notificationSettingsProvider);
      _syncReminders();
      _startChatPush();
      _startChatNotifications();
    } else {
      _stopChatNotifications();
    }
  }

  void _startChatNotifications() {
    _chatTimer?.cancel();
    _chatTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      final user = ref.read(authProvider).user;
      if (user == null) return;
      _chatNotifications.poll(user.id, (title, body) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('$title\n$body',
                  maxLines: 3, overflow: TextOverflow.ellipsis)),
        );
      }, notify: !ref.read(chatPushProvider).registered);
    });
  }

  void _startChatPush() {
    final user = ref.read(authProvider).user;
    if (user != null) {
      unawaited(ref.read(chatPushProvider).start(user.id));
    }
  }

  void _stopChatNotifications() {
    _chatTimer?.cancel();
    _chatNotifications.pause();
  }

  Future<void> _syncReminders() async {
    if (!mounted || !ref.read(authProvider).isAuthenticated) return;
    try {
      final muted = await ref.read(notificationSettingsProvider.future);
      if (!mounted || !ref.read(authProvider).isAuthenticated) return;
      await CalendarNotificationService.instance.setMuted(muted);
      if (!muted && mounted) await syncCalendarReminders(ref);
    } catch (error) {
      debugPrint('Could not sync calendar reminders: ${error.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(notificationSettingsProvider, (previous, next) {
      final muted = next.asData?.value;
      if (muted == null) return;
      if (muted) ScaffoldMessenger.of(context).clearSnackBars();
      final wasMuted = previous?.valueOrNull;
      if (wasMuted != null && wasMuted != muted) {
        unawaited(_syncReminders());
      }
    });
    ref.listen(
      authProvider.select((state) => state.user?.id),
      (_, next) {
        _chatNotifications.pause();
        _startChatPush();
        ScaffoldMessenger.of(context).clearSnackBars();
      },
    );
    ref.listen(
      authProvider.select((state) => state.user?.churchId),
      (previous, next) {
        if (previous != next) setState(() => _index = 0);
      },
    );
    final user = ref.watch(authProvider).user;
    final isSuperAdmin = user?.role == 'super_admin';
    // Members start in Search. Their Home tab appears after they select a
    // church, and then shows only that church's details.
    final useHome = user?.role == 'user';
    final churchId = user?.churchId;

    final tabs = <(Widget, BottomNavigationBarItem)>[
      if (useHome && churchId != null && churchId.isNotEmpty)
        (
          HomeScreen(),
          BottomNavigationBarItem(icon: Icon(Icons.home), label: context.tr('Home'))
        ),
      (
        SearchScreen(),
        BottomNavigationBarItem(icon: Icon(Icons.search), label: context.tr('Search'))
      ),
      (
        CommunitiesScreen(key: ValueKey((user?.id, churchId))),
        BottomNavigationBarItem(
            icon: Icon(Icons.groups), label: context.tr('Communities'))
      ),
      (
        SocialScreen(key: ValueKey(user?.id)),
        BottomNavigationBarItem(
            icon: Icon(Icons.dynamic_feed_outlined), label: context.tr('Feed')),
      ),
      if (isSuperAdmin)
        (
          AdminUsersScreen(),
          BottomNavigationBarItem(
              icon: Icon(Icons.admin_panel_settings), label: context.tr('Users'))
        ),
      (
        ProfileScreen(),
        BottomNavigationBarItem(icon: Icon(Icons.person), label: context.tr('Profile'))
      ),
    ];

    // Guard against an out-of-range index if the tab set changes (e.g. role
    // changes while the screen is mounted).
    final safeIndex = _index.clamp(0, tabs.length - 1);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: tabs[safeIndex].$1,
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: safeIndex,
        onTap: (i) => setState(() => _index = i),
        type: BottomNavigationBarType.fixed,
        selectedItemColor: const Color(0xFF5B35A0),
        unselectedItemColor: const Color(0xFF776D82),
        backgroundColor: const Color(0xFFFAF7FD),
        selectedIconTheme: const IconThemeData(size: 26),
        items: [for (final tab in tabs) tab.$2],
      ),
    );
  }
}
