import 'package:flutter/material.dart';

import '../app.dart';
import '../widgets/brand_mark.dart';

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
          const SizedBox(height: 22),
          const Center(child: BrandMark(size: 74)),
          const SizedBox(height: 32),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            description,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(height: 1.7),
            textAlign: strings.isArabic ? TextAlign.right : TextAlign.left,
          ),
          const SizedBox(height: 28),
          Card(
            child: ListTile(
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(strings.designer),
              subtitle: Text(strings.designerName),
            ),
          ),
        ],
      ),
    );
  }
}
