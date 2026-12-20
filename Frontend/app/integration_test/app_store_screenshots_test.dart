// App Store screenshots, taken from the real app on a simulator: Home, a score open in Practice, the library, and
// Hum. Run by Setup/release_scripts/app_store_screenshots.sh, which picks the simulators Apple's sizes need and saves the images
// where fastlane uploads them from (Frontend/app/ios/fastlane/screenshots).
//
// It needs the live server (library and scores), and is run without the sign-in page (LOGIN_REQUIRED=false): the
// pages behind it look the same either way.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hu_accomponist/features/onboarding/onboarding_store.dart';
import 'package:hu_accomponist/features/practice/play_along_guide.dart';
import 'package:hu_accomponist/features/shell/disk_pages.dart';
import 'package:hu_accomponist/features/shell/shell_controller.dart';
import 'package:hu_accomponist/integrations/audio/Rust_Bridge.dart';
import 'package:hu_accomponist/integrations/scores/score_repository.dart';
import 'package:hu_accomponist/main.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, Duration total) async {
    for (
      var waited = Duration.zero;
      waited < total;
      waited += const Duration(milliseconds: 100)
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('App Store screenshots', (tester) async {
    await RustBridge.ensureInitialized();
    // No tutorials over the screens.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(OnboardingStore.key, true);
    await prefs.setBool(PlayAlongGuideStore.key, true);

    final shell = ShellController();
    await tester.pumpWidget(HuAccumponistApp(shell: shell));
    await settle(tester, const Duration(seconds: 3)); // past the splash
    await binding.takeScreenshot('1_home');

    // A score open in Practice, as a player sees it before playing.
    const scores = ScoreRepository();
    final found = await tester.runAsync(() => scores.search('Fur Elise'));
    final score = await tester.runAsync(() => scores.load(found!.first));
    shell.openScore(score!);
    await settle(
      tester,
      const Duration(seconds: 6),
    ); // the score page draws the music
    await binding.takeScreenshot('2_score');

    // The library, searched.
    shell.goTo(PageSlot.practiceRoom, tab: PracticeTab.search);
    await settle(tester, const Duration(seconds: 1));
    final field = find.byType(TextField);
    if (field.evaluate().isNotEmpty) {
      await tester.enterText(field.first, 'Chopin');
      await tester.testTextInput.receiveAction(TextInputAction.search);
    }
    await settle(tester, const Duration(seconds: 4));
    await binding.takeScreenshot('3_library');

    // Hum ("ECKO"), opened from the Minigames list.
    shell.goTo(PageSlot.minigames, tab: MinigameTab.hum);
    await settle(tester, const Duration(seconds: 1));
    final hum = find.text('ECKO');
    if (hum.evaluate().isNotEmpty) await tester.tap(hum.first);
    await settle(tester, const Duration(seconds: 2));
    await binding.takeScreenshot('4_hum');
  });
}
