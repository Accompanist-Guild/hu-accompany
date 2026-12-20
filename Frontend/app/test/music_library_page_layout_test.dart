import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hu_accomponist/features/search/Music_Library_Page.dart';
import 'package:hu_accomponist/features/shell/disk_pages.dart';
import 'package:hu_accomponist/features/shell/section_tabs.dart';

/// The Index (the Search tab), as the shell shows it: under the tab row,
/// with the bottom bar's height as bottom inset.
void main() {
  for (final size in const [
    Size(390, 844),
    Size(320, 568),
    Size(844, 390),
    Size(800, 600),
    Size(1280, 720),
  ]) {
    testWidgets('fits without overflowing at $size', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(padding: const EdgeInsets.only(top: 28, bottom: 88)),
            child: child!,
          ),
          home: SectionTabs(
            tabs: sectionTabs[PageSlot.practiceRoom]!,
            selected: PracticeTab.search,
            onSelected: (_) {},
            pageBuilder: (_) => const Music_Library_Page(),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      expect(find.text('The Index'), findsOneWidget);
    });
  }
}
