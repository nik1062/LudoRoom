import 'package:flutter/material.dart';
import 'package:ludo_room/state/game_controller.dart';

/// Slide-over chat panel that sits on the right side of the GameScreen.
class ChatPanel extends StatefulWidget {
  const ChatPanel({
    required this.controller,
    required this.onClose,
    required this.isOpen,
    super.key,
  });

  final GameController controller;
  final VoidCallback onClose;
  final bool isOpen;

  @override
  State<ChatPanel> createState() => _ChatPanelState();
}

class _ChatPanelState extends State<ChatPanel> {
  late final TextEditingController _textController = TextEditingController();

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.of(context).size.width;
    final double panelWidth = screenWidth * 0.88;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final chat = widget.controller.chat;

    return AnimatedPositioned(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      left: widget.isOpen ? screenWidth * 0.12 : screenWidth,
      top: 0,
      bottom: 0,
      width: panelWidth,
      child: Material(
        elevation: 8,
        child: Container(
          color: isDark ? Colors.grey.shade900 : Colors.white,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Chat',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: widget.onClose,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: AnimatedBuilder(
                  animation: chat,
                  builder: (BuildContext context, Widget? child) {
                    final messages = chat.messages;
                    if (messages.isEmpty) {
                      return const Center(child: Text('No messages yet'));
                    }
                    return ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.all(8),
                      itemCount: messages.length,
                      itemBuilder: (BuildContext context, int index) {
                        final message = messages[messages.length - 1 - index];
                        return ListTile(
                          title: Text(
                            message.name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(message.text),
                        );
                      },
                    );
                  },
                ),
              ),
              Container(
                color: isDark ? Colors.grey.shade900 : Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        decoration: const InputDecoration(
                          hintText: 'Type a message...',
                          border: OutlineInputBorder(),
                        ),
                        onSubmitted: (_) => _sendAndClose(),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send),
                      onPressed: _sendAndClose,
                      tooltip: 'Send',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _sendAndClose() {
    final String text = _textController.text.trim();
    if (text.isNotEmpty) {
      widget.controller.sendChat(text);
      _textController.clear();
    }
    widget.onClose();
  }
}
