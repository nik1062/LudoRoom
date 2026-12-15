import 'package:flutter/material.dart';
import 'package:ludo_room/state/app_state.dart';

class AuthScreen extends StatelessWidget {
  const AuthScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.instance;

    return Scaffold(
      appBar: AppBar(title: Text('Ludo Room')),
      body: Center(
        child: FilledButton(
          onPressed: () {
            final controller = TextEditingController(text: app.name.isNotEmpty ? app.name : 'Player');
            showDialog(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('What should we call you?'),
                content: TextField(
                  controller: controller,
                  decoration: const InputDecoration(hintText: 'Your name'),
                ),
                actions: [
                  FilledButton(
                    onPressed: () {
                      Navigator.of(dialogContext).pop();
                      app.signInGuest(displayName: controller.text);
                    },
                    child: const Text('Continue'),
                  ),
                ],
              ),
            );
          },
          child: const Text('Play as guest'),
        ),
      ),
    );
  }
}
