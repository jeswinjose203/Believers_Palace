import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/auth_provider.dart';
import 'api_service.dart';

final notificationSettingsProvider = FutureProvider<bool>((ref) async {
  final userId = ref.watch(authProvider.select((state) => state.user?.id));
  if (userId == null) return false;
  final api = ref.watch(apiServiceProvider);
  final preferences = await SharedPreferences.getInstance();
  final key = 'notifications_muted.$userId';
  try {
    final muted = await api.notificationsMuted();
    await preferences.setBool(key, muted);
    return muted;
  } catch (_) {
    return preferences.getBool(key) ?? false;
  }
});

Future<void> cacheNotificationMute(String userId, bool muted) async {
  final preferences = await SharedPreferences.getInstance();
  await preferences.setBool('notifications_muted.$userId', muted);
}
