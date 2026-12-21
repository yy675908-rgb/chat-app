import 'package:flutter/material.dart';

import '../services/web_search.dart';

class WebSearchSettings extends StatefulWidget {
  const WebSearchSettings({super.key});

  @override
  State<WebSearchSettings> createState() => _WebSearchSettingsState();
}

class _WebSearchSettingsState extends State<WebSearchSettings> {
  final _controller = TextEditingController();
  bool _enabled = false;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final active = await WebSearch.enabled();
      final key = await WebSearch.key();
      if (!mounted) return;
      _controller.text = key;
      setState(() {
        _enabled = active;
        _busy = false;
      });
    } on Object {
      if (mounted) setState(() => _error = '无法读取搜索密钥，请稍后再试');
    }
  }

  Future<void> _save() async {
    if (_enabled && _controller.text.trim().isEmpty) {
      setState(() => _error = '请填写 Tavily API Key');
      return;
    }
    setState(() => _busy = true);
    try {
      await WebSearch.configure(_enabled, _controller.text);
      if (mounted) Navigator.pop(context);
    } on Object {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '未能保存设置，请重试';
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('自动联网'),
      actions: [TextButton(onPressed: _busy ? null : _save, child: const Text('保存'))],
    ),
    body: ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Card(
          child: SwitchListTile(
            title: const Text('由角色判断是否搜索'),
            subtitle: const Text('适用于支持工具调用的 DeepSeek 和 OpenAI 兼容聊天模型。'),
            value: _enabled,
            onChanged: _busy ? null : (v) => setState(() => _enabled = v),
          ),
        ),
        const SizedBox(height: 22),
        TextField(
          controller: _controller,
          enabled: !_busy,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: 'Tavily API Key',
            errorText: _error,
            helperText: '单独申请搜索密钥，清空并关闭后保存即可删除。',
            helperMaxLines: 2,
          ),
        ),
        const SizedBox(height: 12),
        const SelectableText('申请地址  https://app.tavily.com'),
        const SizedBox(height: 18),
        const Text('角色决定搜索时，模型生成的关键词会发送给 Tavily，可能包含聊天中的信息。搜索结果会交给当前模型组织回复。每条回复最多查一次，可能产生搜索及模型费用。'),
        const SizedBox(height: 10),
        const Text('仅聊天回复可用。记忆提取、摘要和定时主动消息不会调用搜索。'),
      ],
    ),
  );
}
