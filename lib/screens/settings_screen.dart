import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_client.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../services/widget_updater.dart';
import './admin_screen.dart';

enum SettingsResult { none, logout }

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _endpointController = TextEditingController();
  AppThemeChoice _choice = SettingsService.instance.themeChoice.value;
  bool _savingEndpoint = false;
  int _widgetInterval = SettingsService.instance.widgetIntervalMinutes;
  String _appVersion = '';

  static const Map<int, String> _widgetIntervals = {
    15: '15 min',
    30: '30 min',
    60: '1 hour',
    180: '3 hours',
    360: '6 hours',
    720: '12 hours',
    1440: 'Daily',
  };

  static const List<_ThemePreset> _presetThemes = [
    _ThemePreset(
      choice: AppThemeChoice.amoledBlue,
      label: 'AMOLED Blue',
      baseColor: Colors.black,
      accentColor: Colors.lightBlueAccent,
    ),
    _ThemePreset(
      choice: AppThemeChoice.amoledRed,
      label: 'AMOLED Red',
      baseColor: Colors.black,
      accentColor: Colors.redAccent,
    ),
    _ThemePreset(
      choice: AppThemeChoice.whiteBlue,
      label: 'Light Blue',
      baseColor: Colors.white,
      accentColor: Colors.lightBlue,
    ),
    _ThemePreset(
      choice: AppThemeChoice.whiteRed,
      label: 'Light Red',
      baseColor: Colors.white,
      accentColor: Colors.red,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _endpointController.text =
        SettingsService.instance.siteUrlOverride ??
        AuthService.instance.siteUrl ??
        '';

    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final packageInfo = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _appVersion = '${packageInfo.version} (${packageInfo.buildNumber})';
      });
    }
  }

  @override
  void dispose() {
    _endpointController.dispose();
    super.dispose();
  }

  Future<void> _saveEndpoint() async {
    final text = _endpointController.text.trim();
    if (text.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() => _savingEndpoint = true);

    final changed = await SettingsService.instance.updateSiteUrl(text);
    if (changed) {
      await AuthService.instance.updateSiteUrl(text);
    }

    if (!mounted) return;
    setState(() => _savingEndpoint = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(changed ? 'Endpoint updated' : 'Endpoint unchanged'),
      ),
    );
  }

  Future<void> _openGithub() async {
    const url = 'https://github.com/seanwlk/mywatchcalendar-app';
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Future<void> _selectTheme(AppThemeChoice choice) async {
    if (_choice == choice) return;
    setState(() => _choice = choice);
    await SettingsService.instance.updateTheme(choice);
  }

  Future<void> _selectWidgetInterval(int minutes) async {
    setState(() => _widgetInterval = minutes);
    await SettingsService.instance.updateWidgetInterval(minutes);
    await WidgetUpdater.initialize(intervalMinutes: minutes);
  }

  void _logout() {
    Navigator.of(context).pop(SettingsResult.logout);
  }

  Future<void> _showChangePasswordDialog() async {
    final success = await showDialog<bool>(
      context: context,
      builder: (_) => const _ChangePasswordDialog(),
    );

    if (!mounted || success == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Password changed successfully'
              : 'Failed to change password',
        ),
      ),
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, IconData icon) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Row(
        children: [
          Icon(icon, size: 18, color: colorScheme.primary),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard(BuildContext context, {required Widget child}) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      elevation: 0,
      color: theme.colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: child,
    );
  }

  Widget _buildDualSwatch(Color baseColor, Color accentColor) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.grey.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      child: ClipOval(
        child: Transform.rotate(
          angle: -math.pi / 4,
          child: Column(
            children: [
              Expanded(child: Container(color: baseColor)),
              Expanded(child: Container(color: accentColor)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThemePresetTile(BuildContext context, _ThemePreset preset) {
    final theme = Theme.of(context);
    final isSelected = _choice == preset.choice;

    return Material(
      color: isSelected
          ? theme.colorScheme.primary.withValues(alpha: 0.12)
          : theme.colorScheme.surface.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected
              ? theme.colorScheme.primary
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _selectTheme(preset.choice),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              _buildDualSwatch(preset.baseColor, preset.accentColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  preset.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMaterialYouTile(BuildContext context) {
    final theme = Theme.of(context);
    final isSelected = _choice == AppThemeChoice.materialYou;

    return Material(
      color: isSelected
          ? theme.colorScheme.primary.withValues(alpha: 0.12)
          : theme.colorScheme.surface.withValues(alpha: 0.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected
              ? theme.colorScheme.primary
              : theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
          width: isSelected ? 1.5 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _selectTheme(AppThemeChoice.materialYou),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [
                      theme.colorScheme.primary,
                      theme.colorScheme.tertiary,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(
                  Icons.auto_awesome,
                  size: 15,
                  color: theme.colorScheme.onPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Material You',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    Text(
                      'Adapts automatically to system light & dark mode',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_circle,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThemeChooser(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 560 ? 4 : 2;
          const spacing = 10.0;
          final tileWidth =
              (constraints.maxWidth - (spacing * (columns - 1))) / columns;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: _presetThemes
                    .map(
                      (preset) => SizedBox(
                        width: tileWidth,
                        child: _buildThemePresetTile(context, preset),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: spacing),
              _buildMaterialYouTile(context),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeInterval = _widgetIntervals.containsKey(_widgetInterval)
        ? _widgetInterval
        : 60;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // APPEARANCE
          _buildSectionHeader(context, 'APPEARANCE', Icons.palette_outlined),
          _buildSectionCard(context, child: _buildThemeChooser(context)),
          const SizedBox(height: 24),

          // CONNECTION
          if (!kIsWeb) ...[
            _buildSectionHeader(context, 'CONNECTION', Icons.dns_outlined),
            _buildSectionCard(
              context,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _endpointController,
                        autocorrect: false,
                        keyboardType: TextInputType.url,
                        onSubmitted: (_) => _saveEndpoint(),
                        decoration: InputDecoration(
                          labelText: 'Server URL',
                          hintText: 'https://...',
                          isDense: true,
                          prefixIcon: const Icon(Icons.link, size: 20),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton(
                      onPressed: _savingEndpoint ? null : _saveEndpoint,
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 14,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _savingEndpoint
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Save'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          // HOME SCREEN WIDGET
          if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) ...[
            _buildSectionHeader(
              context,
              'HOME SCREEN WIDGET',
              Icons.widgets_outlined,
            ),
            _buildSectionCard(
              context,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                leading: const Icon(Icons.sync),
                title: const Text('Refresh interval'),
                subtitle: const Text('Background update frequency'),
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<int>(
                      value: activeInterval,
                      borderRadius: BorderRadius.circular(12),
                      onChanged: (value) {
                        if (value != null) _selectWidgetInterval(value);
                      },
                      items: _widgetIntervals.entries
                          .map(
                            (e) => DropdownMenuItem<int>(
                              value: e.key,
                              child: Text(
                                e.value,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          // ACCOUNT & ADMIN
          _buildSectionHeader(context, 'ACCOUNT', Icons.person_outline),
          _buildSectionCard(
            context,
            child: Column(
              children: [
                if (AuthService.instance.isAdmin) ...[
                  ListTile(
                    leading: Icon(
                      Icons.admin_panel_settings_outlined,
                      color: theme.colorScheme.primary,
                    ),
                    title: Text(
                      'Admin Dashboard',
                      style: TextStyle(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: Icon(
                      Icons.chevron_right,
                      color: theme.colorScheme.primary,
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const AdminScreen()),
                      );
                    },
                  ),
                  Divider(
                    height: 1,
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.35,
                    ),
                  ),
                ],
                ListTile(
                  leading: const Icon(Icons.lock_reset_outlined),
                  title: const Text('Change Password'),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: _showChangePasswordDialog,
                ),
                Divider(
                  height: 1,
                  color: theme.colorScheme.outlineVariant.withValues(
                    alpha: 0.35,
                  ),
                ),
                ListTile(
                  leading: Icon(Icons.logout, color: theme.colorScheme.error),
                  title: Text(
                    'Logout',
                    style: TextStyle(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _logout,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // ABOUT
          _buildSectionHeader(context, 'ABOUT', Icons.info_outline),
          _buildSectionCard(
            context,
            child: ListTile(
              leading: const Icon(Icons.code),
              title: const Text('GitHub Repository'),
              subtitle: const Text('Source code, issues & releases'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: _openGithub,
            ),
          ),

          if (_appVersion.isNotEmpty) ...[
            const SizedBox(height: 20),
            Center(
              child: Text(
                'MyWatchCalendar v$_appVersion',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                ),
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _ThemePreset {
  final AppThemeChoice choice;
  final String label;
  final Color baseColor;
  final Color accentColor;

  const _ThemePreset({
    required this.choice,
    required this.label,
    required this.baseColor,
    required this.accentColor,
  });
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSubmitting = false;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  String? _errorText;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final newPassword = _passwordController.text;
    final confirmPassword = _confirmController.text;

    if (newPassword.length < 8) {
      setState(() => _errorText = 'Password must be at least 8 characters');
      return;
    }

    if (newPassword != confirmPassword) {
      setState(() => _errorText = 'Passwords do not match');
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    final result = await ApiClient.instance.selfChangePassword(newPassword);
    if (mounted) {
      Navigator.pop(context, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change Password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _passwordController,
            obscureText: _obscureNew,
            enabled: !_isSubmitting,
            decoration: InputDecoration(
              labelText: 'New Password',
              hintText: 'Min. 8 characters',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureNew ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () => setState(() => _obscureNew = !_obscureNew),
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _confirmController,
            obscureText: _obscureConfirm,
            enabled: !_isSubmitting,
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Confirm Password',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirm ? Icons.visibility_off : Icons.visibility,
                ),
                onPressed: () =>
                    setState(() => _obscureConfirm = !_obscureConfirm),
              ),
            ),
          ),
          if (_errorText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorText!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}