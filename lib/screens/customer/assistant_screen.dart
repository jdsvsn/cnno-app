import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/ai_service.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

/// UI-07 AI Order Assistant (FR-AI-02).
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<ChatMessage> _messages = [
    const ChatMessage(
        fromUser: false,
        text: 'Hi! I can help with flavours, prices and how to order. What would you like to know?'),
  ];

  /// Status of each AI reply, by message index (FR-AI-03).
  final Map<int, ReplyStatus> _status = {};

  /// Thumbs up (true) or down (false) given on a reply, by index (FR-AI-04).
  final Map<int, bool> _feedback = {};
  bool _thinking = false;

  static const _quick = {
    'Prices': 'How much are your rolls?',
    'How to order': 'How do I place a pre-order?',
    'Delivery': 'How does delivery work?',
  };

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _thinking) return;
    _input.clear();
    setState(() => _messages.add(ChatMessage(fromUser: true, text: q)));
    await _getReply();
  }

  /// Asks the AI about the conversation so far. Failed replies are left out
  /// of the history sent to the AI.
  Future<void> _getReply() async {
    setState(() => _thinking = true);
    _toBottom();
    final history = <ChatMessage>[
      for (var i = 1; i < _messages.length; i++)
        if (_status[i] != ReplyStatus.failed) _messages[i],
    ];
    final reply = await context.read<AiService>().ask(history);
    if (!mounted) return;
    setState(() {
      _messages.add(ChatMessage(fromUser: false, text: reply.text));
      _status[_messages.length - 1] = reply.status;
      _thinking = false;
    });
    _toBottom();
  }

  /// FR-AI-03: removes the failed reply and asks again.
  Future<void> _retry(int index) async {
    if (_thinking) return;
    setState(() {
      _messages.removeAt(index);
      _status.remove(index);
    });
    await _getReply();
  }

  /// FR-AI-04: thumbs up or down on an AI answer.
  Future<void> _rate(int index, bool helpful) async {
    if (_feedback.containsKey(index)) return;
    setState(() => _feedback[index] = helpful);
    final question = index > 0 && _messages[index - 1].fromUser ? _messages[index - 1].text : '';
    try {
      await context.read<AiService>().sendFeedback(
            feature: 'assistant',
            question: question,
            aiText: _messages[index].text,
            helpful: helpful,
          );
      if (mounted) showMessage(context, 'Thanks for your feedback');
    } catch (_) {
      if (mounted) {
        setState(() => _feedback.remove(index));
        showMessage(context, 'Could not send feedback. Please try again.');
      }
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(_scroll.position.maxScrollExtent,
              duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return CnnoPage(
      title: 'Order Assistant',
      bottom: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              textInputAction: TextInputAction.send,
              onSubmitted: _send,
              maxLength: 500,
              decoration: InputDecoration(
                hintText: 'Ask about CNNO',
                counterText: '',
                fillColor: CnnoColors.softPink.withValues(alpha: 0.5),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
                enabledBorder:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filled(
            tooltip: 'Send',
            onPressed: _thinking ? null : () => _send(_input.text),
            icon: const Icon(Icons.arrow_forward),
          ),
        ],
      ),
      child: Column(
        children: [
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              itemCount: _messages.length + (_thinking ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == _messages.length) {
                  return _Bubble(fromUser: false, child: Text('Typing...', style: t.bodyMedium?.copyWith(color: CnnoColors.muted)));
                }
                final m = _messages[i];
                final status = _status[i];
                return Column(
                  crossAxisAlignment: m.fromUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                  children: [
                    _Bubble(
                      fromUser: m.fromUser,
                      child: Text(m.text,
                          style: t.bodyMedium?.copyWith(color: m.fromUser ? Colors.white : CnnoColors.text)),
                    ),
                    if (status == ReplyStatus.failed && i == _messages.length - 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: OutlinedButton.icon(
                          onPressed: _thinking ? null : () => _retry(i),
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Try again'),
                        ),
                      ),
                    if (status == ReplyStatus.answered || status == ReplyStatus.notSure)
                      _FeedbackRow(
                        given: _feedback[i],
                        onRate: (helpful) => _rate(i, helpful),
                      ),
                  ],
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                for (final e in _quick.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(label: Text(e.key), onPressed: () => _send(e.value)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Text('AI answers come from the CNNO menu and can be wrong. Contact CNNO if unsure.',
                style: t.bodySmall?.copyWith(color: CnnoColors.muted, fontSize: 11)),
          ),
        ],
      ),
    );
  }
}

/// FR-AI-04: "Was this helpful?" thumbs under an AI answer.
class _FeedbackRow extends StatelessWidget {
  const _FeedbackRow({required this.given, required this.onRate});
  final bool? given;
  final ValueChanged<bool> onRate;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget thumb(bool up) {
      final selected = given == up;
      return IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: up ? 'Helpful' : 'Not helpful',
        onPressed: given == null ? () => onRate(up) : null,
        icon: Icon(
          up
              ? (selected ? Icons.thumb_up : Icons.thumb_up_outlined)
              : (selected ? Icons.thumb_down : Icons.thumb_down_outlined),
          size: 18,
          color: selected ? CnnoColors.primary : CnnoColors.muted,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(given == null ? 'Was this helpful?' : 'Thanks for your feedback',
              style: t.bodySmall?.copyWith(color: CnnoColors.muted, fontSize: 11)),
          thumb(true),
          thumb(false),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.fromUser, required this.child});
  final bool fromUser;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: fromUser ? CnnoColors.primary : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: fromUser ? null : Border.all(color: CnnoColors.softPink),
          ),
          child: child,
        ),
      );
}
