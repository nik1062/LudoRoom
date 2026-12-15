import 'package:flutter/material.dart';

class CreateJoinScreen extends StatelessWidget {
  final bool startOnJoinTab;
  const CreateJoinScreen({super.key, this.startOnJoinTab = false});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('CreateJoinScreen')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('CreateJoinScreen'),
            Text(startOnJoinTab ? 'Join Tab' : 'Create Tab'),
            ElevatedButton(onPressed: () {}, child: const Text('Create Room')),
            ElevatedButton(onPressed: () {}, child: const Text('Join Room')),
          ],
        ),
      ),
    );
  }
}