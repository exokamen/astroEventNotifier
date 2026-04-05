import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/references.dart';

/// Full-page listing of all data sources, scientific references, and software
/// used by the app.
class ReferencesScreen extends StatelessWidget {
  const ReferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Data Sources & References'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          for (final (heading, refs) in allReferences) ...[
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 6),
              child: Text(
                heading,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(color: Colors.white70),
              ),
            ),
            ...refs.map((r) => _RefTile(ref: r)),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _RefTile extends StatelessWidget {
  final Reference ref;
  const _RefTile({required this.ref});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: ref.url != null
          ? () =>
              launchUrl(Uri.parse(ref.url!), mode: LaunchMode.externalApplication)
          : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              ref.url != null ? Icons.open_in_new : Icons.description_outlined,
              size: 14,
              color: ref.url != null
                  ? Colors.cyanAccent.withAlpha(180)
                  : Colors.white38,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ref.label,
                    style: TextStyle(
                      fontSize: 13,
                      color: ref.url != null
                          ? Colors.cyanAccent.withAlpha(200)
                          : Colors.white70,
                    ),
                  ),
                  if (ref.note != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      ref.note!,
                      style:
                          const TextStyle(fontSize: 11, color: Colors.white38),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
