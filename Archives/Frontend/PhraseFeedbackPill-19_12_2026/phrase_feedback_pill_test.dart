// Archived from Frontend/app/test/guidelines_test.dart on 19_12_2026, together with the widget it
// tests (Phrase_Feedback_Pill.dart), which the app no longer shows. To bring it back, move both
// files into the app (lib/features/practice/ and test/) and restore the import below.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hu_accomponist/features/practice/Phrase_Feedback_Pill.dart';
import 'package:hu_accomponist/integrations/feedback/Pull_back_phrase.dart';

PhraseReport reportWith(List<Map<String, dynamic>> findings) =>
    PhraseReport.fromJson({
      'phrase': 2,
      'bpm': 96.0,
      'time_signature': '4/4',
      'bars': [2, 2],
      'scores': {'overall': 88, 'pitch': 90, 'guidelines': 0},
      'feedback': findings,
      'session_id': 's',
      'guidelines_applied': [
        {'id': 1, 'version': 2, 'title': 'Baroque: detached touch'},
      ],
    });

const guidelineFinding = {
  'bars': 2,
  'category': 'guideline',
  'severity': 'minor',
  'confidence': 1.0,
  'message': 'Detach the notes more.',
  'details': {
    'guideline_title': 'Baroque: detached touch',
    'suggestion': 'Lift between notes.',
  },
};

void main() {
  testWidgets('the pill marks a guideline finding as a style guideline', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PhraseFeedbackPill(
            report: reportWith([guidelineFinding]),
            onDismiss: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Guideline · Baroque: detached touch'), findsOneWidget);
    expect(find.text('Detach the notes more.'), findsOneWidget);
    expect(find.text('Lift between notes.'), findsOneWidget);
    // The guideline score is not shown as a dimension.
    expect(find.textContaining('Guidelines 0'), findsNothing);
  });
}
