import 'package:flutter/material.dart';

class ArchiveHelp extends StatelessWidget {
  const ArchiveHelp({super.key});

  @override
  Widget build(BuildContext context) {
    final heading = Theme.of(context).textTheme.titleLarge;
    return Scaffold(
      appBar: AppBar(title: const Text('Help and privacy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Export a WhatsApp chat', style: heading),
            const SizedBox(height: 8),
            const Text(
              'On Android, open the conversation in WhatsApp and choose '
              'More options → More → Export chat. On iPhone, tap the chat '
              'name and choose Export Chat. Choose whether to include media, '
              'then save the export where you can find it.',
            ),
            const SizedBox(height: 16),
            Text('Open it in ChatVault', style: heading),
            const SizedBox(height: 8),
            const Text(
              'On Android, choose a .txt file, ZIP, or a text export with companion files. '
              'For the browser preview, extract the .txt file from the ZIP first. '
              'In Chats, tap +, choose the file, and check the review. '
              'Select the sender who represents you, then open the chat.',
            ),
            const SizedBox(height: 16),
            Text('What the archive shows', style: heading),
            const SizedBox(height: 8),
            const Text(
              'You see the entries included in the selected export. '
              'WhatsApp may leave out older history, calls, or attachments. '
              'The archive is read-only and keeps uncertain dates visible.',
            ),
            const SizedBox(height: 16),
            Text('Move or back up your archive', style: heading),
            const SizedBox(height: 8),
            const Text(
              'On Android, Export chat is in Chat details. Settings can export '
              'all chats or restore a ChatVault backup. Choose text only or a '
              'media ZIP each time you export.',
            ),
            const SizedBox(height: 16),
            Text('Where your chats are kept', style: heading),
            const SizedBox(height: 8),
            const Text(
              'On Android, saved chats and source copies stay in private '
              'ChatVault storage. Deleting a ChatVault import leaves the '
              'original export outside the app in place. The browser '
              'stores its text archive in this browser profile. Clearing site data '
              'removes the browser archive.',
            ),
          ],
        ),
      ),
    );
  }
}
