import 'package:flutter/material.dart';

import 'package:hu_accomponist/shared/theme/Color_Theme.dart';
import 'package:hu_accomponist/shared/theme/Design_Tokens.dart';

/// A page's heading word ("MINIGAMES", "LEARNING AREA"): large, bold and
/// brown, with a short gold rule tucked under it as its accent.
class SectionHeading extends StatelessWidget {
  final String text;

  const SectionHeading(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Shrinks rather than overflows on a very narrow phone.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            maxLines: 1,
            style: const TextStyle(
              color: PracticePalette.brown,
              fontSize: 24,
              letterSpacing: 3,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ),
        const SizedBox(height: Space.xxs),
        const GoldRule(),
      ],
    );
  }
}

/// The short gold rule under a heading.
class GoldRule extends StatelessWidget {
  const GoldRule({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 36,
    height: 3,
    decoration: BoxDecoration(
      color: PracticePalette.gold,
      borderRadius: Radii.pillRadius,
    ),
  );
}
