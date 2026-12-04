import 'package:flutter/material.dart';
import 'package:dart_tournament_manager/app/app_theme.dart';

class SportSection<T> {
  const SportSection(this.value, this.label, this.icon);
  final T value;
  final String label;
  final IconData icon;
}

class SportSectionNavigation<T> extends StatelessWidget {
  const SportSectionNavigation({
    super.key,
    required this.label,
    required this.sections,
    required this.selected,
    required this.onChanged,
  });
  final String label;
  final List<SportSection<T>> sections;
  final T selected;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      if (constraints.maxWidth < 840 * scale) {
        final currentSection =
            sections
                .where((section) => section.value == selected)
                .firstOrNull ??
            (sections.isNotEmpty ? sections.first : null);
        return DropdownButtonFormField<T>(
          key: ValueKey(selected),
          initialValue: currentSection?.value,
          isExpanded: true,
          isDense: false,
          itemHeight: null,
          decoration: InputDecoration(
            labelText: label,
            prefixIcon: currentSection != null
                ? Icon(currentSection.icon, color: appAccentColor(context))
                : null,
          ),
          items: [
            for (final section in sections)
              DropdownMenuItem(
                value: section.value,
                child: Row(
                  children: [
                    Icon(section.icon, color: appAccentColor(context)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(section.label)),
                  ],
                ),
              ),
          ],
          onChanged: (value) {
            if (value != null) onChanged(value);
          },
        );
      }
      return Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final section in sections)
              ChoiceChip(
                showCheckmark: false,
                avatar: Icon(
                  section.icon,
                  size: 20,
                  color: appAccentColor(context),
                ),
                label: Text(section.label),
                selected: section.value == selected,
                onSelected: (_) => onChanged(section.value),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
              ),
          ],
        ),
      );
    },
  );
}
