import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_locale.dart';
import '../core/auth_provider.dart';
import '../services/api_service.dart';
import '../services/android_update_service.dart';
import '../services/calendar_notification_service.dart';
import '../services/notification_settings.dart';
import 'change_password_screen.dart';
import 'profile_screen.dart';
import '../widgets/user_error.dart';

/// Settings page, opened from Profile > Settings.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  void _toast(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  bool _savingMute = false;

  // ---- Account ------------------------------------------------------------

  Future<void> _changePassword() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
    );
    if (mounted && changed == true) _toast(context.tr('Password changed'));
  }

  Future<void> _openAppPermissions() async {
    try {
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        await const MethodChannel('believers_palace/app_settings')
            .invokeMethod<void>('openPermissions');
        return;
      }
      if (!kIsWeb &&
          defaultTargetPlatform == TargetPlatform.iOS &&
          await launchUrl(Uri.parse('app-settings:'))) {
        return;
      }
    } catch (_) {}
    if (mounted) _toast(context.tr('Could not open app permissions.'));
  }

  Future<void> _setMuted(bool value) async {
    final userId = ref.read(authProvider).user?.id;
    if (userId == null || _savingMute) return;
    setState(() => _savingMute = true);
    try {
      final muted = await ref
          .read(apiServiceProvider)
          .setNotificationsMuted(value);
      await cacheNotificationMute(userId, muted);
      if (!mounted || ref.read(authProvider).user?.id != userId) return;
      ref.invalidate(notificationSettingsProvider);
      await CalendarNotificationService.instance.setMuted(muted);
    } catch (error) {
      if (mounted) showUserError(context, error);
    } finally {
      if (mounted) setState(() => _savingMute = false);
    }
  }

  Future<void> _logoutEverywhere() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Log out everywhere?')),
        content: Text(
          context.tr(
            'This signs you out of all devices by revoking every active session. You will need to log in again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.tr('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.tr('Log out everywhere')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(authProvider.notifier).logoutEverywhere();
      // main.dart swaps to the login screen; drop this pushed route.
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) showUserError(context, e);
    }
  }

  // ---- Other --------------------------------------------------------------

  void _legal(String title) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(
          context.tr(
            'This document has not been published yet. Please contact your church office for details.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(context.tr('Close')),
          ),
        ],
      ),
    );
  }

  Widget _section(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
    child: Text(
      title,
      style: const TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w500,
        color: Colors.black87,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mute = ref.watch(notificationSettingsProvider);
    return Scaffold(
      backgroundColor: kProfilePurple,
      body: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(bottom: 20),
            color: kProfilePurple,
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.arrow_back_ios_new,
                      color: Colors.white,
                    ),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Expanded(
                    child: Text(
                      context.tr('Settings'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),
          ),
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                color: Color(0xFFF1F0F5),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  _section(context.tr('Account')),
                  SettingsCard(
                    children: [
                      SettingsRow(
                        icon: Icons.vpn_key_outlined,
                        title: context.tr('Change Password'),
                        onTap: _changePassword,
                      ),
                      SettingsRow(
                        icon: Icons.devices_outlined,
                        title: context.tr('Log out of all devices'),
                        onTap: _logoutEverywhere,
                      ),
                    ],
                  ),
                  _section(context.tr('Preferences')),
                  SettingsCard(
                    children: [
                      SettingsRow(
                        icon: Icons.language,
                        title: context.tr('Language'),
                        value: languageName(Localizations.localeOf(context)),
                        onTap: () => showLanguagePicker(context, ref),
                      ),
                      SettingsRow(
                        icon: Icons.notifications_none,
                        title: context.tr('Mute notifications'),
                        trailing: Switch(
                          value: mute.valueOrNull ?? false,
                          onChanged: _savingMute || mute.isLoading
                              ? null
                              : _setMuted,
                        ),
                      ),
                      SettingsRow(
                        icon: Icons.shield_outlined,
                        title: context.tr('App Permissions'),
                        onTap: _openAppPermissions,
                      ),
                    ],
                  ),
                  _section(context.tr('Other')),
                  SettingsCard(
                    children: [
                      SettingsRow(
                        icon: Icons.download_outlined,
                        title: context.tr('App Update'),
                        subtitle: context.tr('Check for updates'),
                        onTap: () => ref
                            .read(androidUpdateProvider)
                            .checkManually(context),
                      ),
                      SettingsRow(
                        icon: Icons.info_outline,
                        title: context.tr('Terms & Conditions'),
                        onTap: () => _legal(context.tr('Terms & Conditions')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
