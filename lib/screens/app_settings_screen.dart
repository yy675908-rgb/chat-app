import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;

import '../models/user_profile.dart';
import '../services/backup_service.dart';
import '../services/location_context_service.dart';
import 'model_output_settings_screen.dart';
import 'proactive_message_settings_screen.dart';
import 'web_search_settings.dart';

class AppSettingsScreen extends StatefulWidget {
  const AppSettingsScreen({
    required this.reasoningExpanded,
    required this.contextTokenBudget,
    required this.autoMemoryEnabled,
    required this.userProfile,
    required this.onSave,
    super.key,
  });

  final bool reasoningExpanded;
  final int contextTokenBudget;
  final bool autoMemoryEnabled;
  final UserProfile userProfile;
  final Future<void> Function(
    bool reasoningExpanded,
    int contextTokenBudget,
    bool autoMemoryEnabled,
    UserProfile userProfile,
  )
  onSave;

  @override
  State<AppSettingsScreen> createState() => _AppSettingsScreenState();
}

class _AppSettingsScreenState extends State<AppSettingsScreen> {
  static const _app = MethodChannel('linjian/app');
  late final Future<String?> _installedVersion =
      _app.invokeMethod<String>('installedVersion');

  late bool _reasoningExpanded;
  late int _contextTokenBudget;
  late bool _autoMemoryEnabled;
  bool _saving = false;
  bool _backupBusy = false;
  bool _locationEnabled = false;
  bool _locationBusy = false;
  bool _checkingLocation = false;
  String? _locationPreview;
  final _locationService = const LocationContextService();
  final _backupService = BackupService();
  late final TextEditingController _userNameController;
  late final TextEditingController _userGenderController;
  late final TextEditingController _userDescriptionController;

  static const _budgets = <int, String>{
    16000: '轻量 · 约 16K',
    32000: '平衡 · 约 32K',
    64000: '长记忆 · 约 64K',
    128000: '超长 · 约 128K',
  };

  @override
  void initState() {
    super.initState();
    _reasoningExpanded = widget.reasoningExpanded;
    _contextTokenBudget = _budgets.containsKey(widget.contextTokenBudget)
        ? widget.contextTokenBudget
        : 32000;
    _autoMemoryEnabled = widget.autoMemoryEnabled;
    _userNameController = TextEditingController(text: widget.userProfile.name);
    _userGenderController = TextEditingController(
      text: widget.userProfile.gender,
    );
    _userDescriptionController = TextEditingController(
      text: widget.userProfile.description,
    );
    _loadLocationSetting();
  }

  Future<void> _loadLocationSetting() async {
    final enabled = await _locationService.isEnabled();
    if (!mounted) return;
    setState(() => _locationEnabled = enabled);
    if (enabled) await _checkLocation();
  }

  Future<void> _setLocationEnabled(bool enabled) async {
    if (_locationBusy) return;
    setState(() => _locationBusy = true);
    try {
      if (enabled && !await _locationService.requestPermission()) {
        _notice('未获得定位权限，可在系统设置中允许后再开启');
        return;
      }
      await _locationService.setEnabled(enabled);
      if (mounted) {
        setState(() {
          _locationEnabled = enabled;
          if (!enabled) _locationPreview = null;
        });
        if (enabled) await _checkLocation();
      }
    } finally {
      if (mounted) setState(() => _locationBusy = false);
    }
  }

  Future<void> _checkLocation() async {
    if (_checkingLocation) return;
    setState(() => _checkingLocation = true);
    final place = await _locationService.currentPlace();
    if (!mounted) return;
    setState(() {
      _checkingLocation = false;
      _locationPreview = place ?? '暂未获取到位置，请检查定位权限和系统定位开关';
    });
  }

  UserProfile get _userProfileDraft => UserProfile(
    name: _userNameController.text.trim(),
    gender: _userGenderController.text.trim(),
    description: _userDescriptionController.text.trim(),
  );

  Future<void> _persistSettings() async {
    await widget.onSave(
      _reasoningExpanded,
      _contextTokenBudget,
      _autoMemoryEnabled,
      _userProfileDraft,
    );
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    await _persistSettings();
    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _exportBackup() async {
    if (_backupBusy) return;
    final scope = await showModalBottomSheet<BackupScope>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text(
                  '选择导出范围',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('全部数据'),
                subtitle: const Text('包含角色、聊天记录、记忆、世界书和设置'),
                onTap: () => Navigator.pop(context, BackupScope.full),
              ),
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('仅角色与设置'),
                subtitle: const Text('不包含聊天记录；保留角色卡、模型提示词、用户信息等'),
                onTap: () => Navigator.pop(context, BackupScope.configuration),
              ),
            ],
          ),
        ),
      ),
    );
    if (scope == null || !mounted) return;
    setState(() => _backupBusy = true);
    try {
      await _persistSettings();
      final data = await _backupService.createBackup(scope: scope);
      final now = DateTime.now();
      String two(int value) => value.toString().padLeft(2, '0');
      final kind = scope == BackupScope.full ? 'full' : 'settings';
      final fileName =
          'linjian-$kind-${now.year}${two(now.month)}'
          '${two(now.day)}-${two(now.hour)}${two(now.minute)}.json';
      final path = await FilePicker.saveFile(
        dialogTitle: '保存林间备份',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['json'],
        bytes: Uint8List.fromList(utf8.encode(data)),
      );
      if (path != null) _notice('备份已保存');
    } on Object catch (error) {
      _notice('备份失败：$error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_backupBusy) return;
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (file == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('恢复这份备份？'),
        content: const Text('备份中包含的角色和设置会写入当前应用；只有完整备份会替换对话。API Key 不受影响。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _backupBusy = true);
    try {
      final bytes = await file.readAsBytes();
      await _backupService.restoreBackup(utf8.decode(bytes));
      if (!mounted) return;
      _notice('恢复完成');
      Navigator.pop(context, true);
    } on Object catch (error) {
      _notice('恢复失败：$error');
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  void dispose() {
    _userNameController.dispose();
    _userGenderController.dispose();
    _userDescriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('设置'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? '保存中…' : '保存'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
        children: [
          FutureBuilder<String?>(
            future: _installedVersion,
            builder: (context, snapshot) {
              final version = snapshot.connectionState == ConnectionState.done
                  ? snapshot.data ?? '请在手机的应用信息中查看'
                  : '读取中…';
              return Text(
                '林间 · 当前版本 $version',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          const Text(
            '显示',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            child: SwitchListTile(
              title: const Text('思考过程默认展开'),
              subtitle: const Text('只有模型实际返回思考内容时才会显示'),
              value: _reasoningExpanded,
              onChanged: (value) {
                setState(() => _reasoningExpanded = value);
              },
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            '对话上下文',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int>(
            initialValue: _contextTokenBudget,
            decoration: const InputDecoration(
              labelText: '最近对话预算',
              filled: true,
              border: OutlineInputBorder(),
            ),
            items: _budgets.entries
                .map(
                  (entry) => DropdownMenuItem<int>(
                    value: entry.key,
                    child: Text(entry.value),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _contextTokenBudget = value);
              }
            },
          ),
          const SizedBox(height: 10),
          Text(
            '应用会从最新消息向前保留，直到接近所选 token 预算；共同记忆和命中的世界书另外加入。',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 0,
            child: SwitchListTile(
              title: const Text('自动沉淀共同记忆'),
              subtitle: const Text(
                '单聊每约 24 次发言检查共同记忆和回应偏好。明确说“记住”等会提前检查，额外调用模型。核对原话、确认后才保存。',
              ),
              value: _autoMemoryEnabled,
              onChanged: (value) {
                setState(() => _autoMemoryEnabled = value);
              },
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 0,
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('让角色感知我的位置'),
                  subtitle: const Text('开启后，回复和主动消息会参考当前位置的大致区域；仅使用时获取，关闭即停止。位置会随对话发给所选模型。'),
                  value: _locationEnabled,
                  onChanged: _locationBusy ? null : _setLocationEnabled,
                ),
                if (_locationEnabled)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _checkingLocation ? null : _checkLocation,
                      child: Text(_checkingLocation ? '定位中…' : '查看识别位置'),
                    ),
                  ),
                if (_locationEnabled && _locationPreview != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('当前识别：$_locationPreview'),
                    ),
                  ),
                if (_locationEnabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '上次提供给角色：${_locationService.lastSharedPlace ?? (_locationService.hasSharedWithCharacter ? '本次未取得实时位置' : '暂无')}',
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: ListTile(
              leading: const Icon(Icons.language_rounded),
              title: const Text('自动联网'),
              subtitle: const Text('让角色按需查找实时信息和资料'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const WebSearchSettings()),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: const Text('主动消息与通知'),
              subtitle: const Text('设置哪些角色可以主动找你、频率和安静时段'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ProactiveMessageSettingsScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 0,
            child: ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Anthropic 输出上限'),
              subtitle: const Text('按模型设置最大输出 tokens；旧配置默认 4096'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const ModelOutputSettingsScreen(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            '用户人物信息',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _userNameController,
                  autofocus: false,
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  decoration: const InputDecoration(
                    labelText: '名字',
                    filled: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _userGenderController,
                  autofocus: false,
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  decoration: const InputDecoration(
                    labelText: '性别',
                    filled: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _userDescriptionController,
            autofocus: false,
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            minLines: 3,
            maxLines: 7,
            decoration: const InputDecoration(
              labelText: '设定',
              hintText: '例如：性格、身份、与角色的关系等',
              alignLabelWithHint: true,
              filled: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '会作为用户资料告诉角色，不显示在聊天消息中。',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 24),
          const Text(
            '本地数据',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Card(
            elevation: 0,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.file_upload_outlined),
                  title: const Text('导出备份'),
                  subtitle: const Text('可选全部导出，或仅导出角色与设置'),
                  enabled: !_backupBusy,
                  onTap: _exportBackup,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.settings_backup_restore_rounded),
                  title: const Text('从备份恢复'),
                  subtitle: const Text('选择以前导出的 JSON 文件'),
                  enabled: !_backupBusy,
                  onTap: _restoreBackup,
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '备份文件不包含 API Key，应用不会主动上传；文件保存位置由你选择。',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}
