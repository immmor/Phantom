import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:fl_clash/common/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _supportApi = 'https://api.funbua.uk';
const _titleBarHeight = 44.0;
const _supabaseUrl = 'https://imuopmivywtlzzlwgtmi.supabase.co';
const _supabaseAnonKey =
    'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6ImltdW9wbWl2eXd0bHp6bHdndG1pIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTkxNzM0MjMsImV4cCI6MjA3NDc0OTQyM30.ItR-A59_dHmfM2eECU3ENeJxGpATPz_hnQaTwAoKQaM';

final _supabase = SupabaseClient(_supabaseUrl, _supabaseAnonKey);

Dio _supportDio() => Dio()
  ..httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () {
      final client = HttpClient();
      client.findProxy = (uri) => 'DIRECT';
      client.badCertificateCallback = (_, host, cert) => true;
      return client;
    },
  );

/// 客服对话界面。
///
/// 用户消息经 worker 转发给客服，并写入 Supabase；
/// 客服回复通过 Supabase Realtime 实时推送到本地。
class SupportChatPage extends StatefulWidget {
  final String username;

  const SupportChatPage({super.key, required this.username});

  @override
  State<SupportChatPage> createState() => _SupportChatPageState();
}

class _ChatMessage {
  final bool isUser;
  final String text;
  final DateTime time;

  _ChatMessage({
    required this.isUser,
    required this.text,
    required this.time,
  });

  Map<String, dynamic> toJson() => {
        'u': isUser,
        't': text,
        'at': time.millisecondsSinceEpoch,
      };

  factory _ChatMessage.fromJson(Map<String, dynamic> json) {
    return _ChatMessage(
      isUser: json['u'] == true,
      text: json['t']?.toString() ?? '',
      time: DateTime.fromMillisecondsSinceEpoch(
        (json['at'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

class _SupportChatPageState extends State<SupportChatPage> {
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _focusNode = FocusNode();
  final _messages = <_ChatMessage>[];
  final _shownReplyIds = <String>{};
  RealtimeChannel? _channel;
  bool _loaded = false;

  String get _storageKey => 'supportChat@${widget.username}';

  @override
  void initState() {
    super.initState();
    _focusNode.onKeyEvent = (node, event) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.enter) {
        if (HardwareKeyboard.instance.isShiftPressed) {
          return KeyEventResult.ignored;
        }
        _send();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    };
    _load();
  }

  @override
  void dispose() {
    final channel = _channel;
    if (channel != null) {
      _supabase.removeChannel(channel);
      unawaited(_supabase.realtime.disconnect());
    }
    _inputController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw != null) {
      try {
        final list = json.decode(raw) as List<dynamic>;
        _messages.addAll(
          list.map(
            (item) => _ChatMessage.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          ),
        );
      } catch (e) {
        debugPrint('读取客服消息失败：$e');
      }
    }
    if (_messages.isEmpty) {
      _messages.add(
        _ChatMessage(
          isUser: false,
          text: appLocalizations.supportWelcome,
          time: DateTime.now(),
        ),
      );
    }
    if (mounted) {
      setState(() => _loaded = true);
      _scrollToBottom();
      _subscribeReplies();
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      json.encode(_messages.map((message) => message.toJson()).toList()),
    );
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  void _send() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add(
        _ChatMessage(isUser: true, text: text, time: DateTime.now()),
      );
    });
    _inputController.clear();
    _persist();
    _scrollToBottom();
    _submit(text);
  }

  /// 通知 immmor，并写入 Supabase。
  void _submit(String text) {
    final username = widget.username;
    final payload = '[联系客服对话消息] 用户: $username\n内容: $text';
    final dio = _supportDio();
    unawaited(
      _ignoreError(
        dio.post(
          '$_supportApi/api/send-message',
          data: {'content': payload, 'target': 'single', 'username': 'immmor'},
        ),
        '客服消息转发失败(immmor)',
      ),
    );
    unawaited(
      _ignoreError(
        _supabase.from('support_messages').insert({
          'username': username,
          'from_role': 'user',
          'content': text,
        }),
        '客服消息写入 Supabase 失败',
      ),
    );
  }

  /// 订阅 Supabase 的客服回复（from_role = agent）。
  void _subscribeReplies() {
    _channel = _supabase
        .channel('support-${widget.username}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'support_messages',
          callback: (payload) {
            final row = payload.newRecord;
            if (row['username']?.toString() != widget.username) return;
            if (row['from_role']?.toString() != 'agent') return;
            final id = row['id']?.toString();
            if (id != null && !_shownReplyIds.add(id)) return;
            final content = row['content']?.toString() ?? '';
            if (content.isEmpty) return;
            _appendReply(content);
            if (id != null) {
              unawaited(
                _ignoreError(
                  _supportDio().post(
                    '$_supportApi/api/messages/read',
                    data: {'username': widget.username, 'messageId': id},
                  ),
                  '标记客服消息已读失败',
                ),
              );
            }
          },
        )
        .subscribe();
  }

  void _appendReply(String content) {
    if (!mounted) return;
    setState(() {
      _messages.add(
        _ChatMessage(isUser: false, text: content, time: DateTime.now()),
      );
    });
    _persist();
    _scrollToBottom();
  }

  Future<void> _ignoreError(Future<dynamic> future, String tag) async {
    try {
      await future;
    } catch (e) {
      debugPrint('$tag：$e');
    }
  }

  Widget _buildTitleBar(BuildContext context) {
    return SizedBox(
      height: _titleBarHeight,
      child: Stack(
        alignment: AlignmentDirectional.center,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, size: 22),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ),
          ),
          IgnorePointer(
            child: Text(
              appLocalizations.supportTitle,
              style: context.textTheme.titleMedium?.copyWith(
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: SwissBackground(
              accent: context.colorScheme.primary,
              glowAlpha: 0.09,
            ),
          ),
          SafeArea(
            bottom: false,
            // 用 viewPadding 保底：padding.top 可能被消耗或被全局钳制，
            // 会导致自绘标题栏顶进刘海区域
            minimum: EdgeInsets.only(top: MediaQuery.viewPaddingOf(context).top),
            child: Column(
              children: [
                _buildTitleBar(context),
                Expanded(
                  child: _loaded
                      ? Column(
                          children: [
                            Expanded(
                              child: ListView.builder(
                                controller: _scrollController,
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  6,
                                  16,
                                  12,
                                ),
                                itemCount: _messages.length,
                                itemBuilder: (context, index) {
                                  final message = _messages[index];
                                  return _ChatBubble(message: message);
                                },
                              ),
                            ),
                            _buildInputBar(context),
                          ],
                        )
                      : const Center(child: CircularProgressIndicator()),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputBar(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: context.colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: context.colorScheme.outline.withValues(alpha: 0.15),
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(
                  minHeight: 36,
                  maxHeight: 180,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: context.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Center(
                  heightFactor: 1.0,
                  child: ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context)
                        .copyWith(scrollbars: false),
                    child: TextField(
                      controller: _inputController,
                      focusNode: _focusNode,
                      minLines: 1,
                      maxLines: null,
                      style: const TextStyle(fontSize: 14, height: 1.2),
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: appLocalizations.supportInputHint,
                        isCollapsed: true,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _send,
              style: IconButton.styleFrom(
                minimumSize: const Size(36, 36),
                maximumSize: const Size(36, 36),
                padding: EdgeInsets.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final _ChatMessage message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final colorScheme = context.colorScheme;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.72,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? colorScheme.primary
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft: Radius.circular(isUser ? 14 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 14),
          ),
        ),
        child: Text(
          message.text,
          style: TextStyle(
            fontSize: 14,
            height: 1.4,
            color: isUser ? colorScheme.onPrimary : colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
