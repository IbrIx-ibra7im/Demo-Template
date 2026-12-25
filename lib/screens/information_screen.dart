import 'package:flutter/material.dart';

import '../app.dart';

class InformationScreen extends StatelessWidget {
  const InformationScreen({
    super.key,
    required this.strings,
    required this.title,
    required this.description,
  });

  final AppStrings strings;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 12),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                description,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.75),
                textAlign: TextAlign.right,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
