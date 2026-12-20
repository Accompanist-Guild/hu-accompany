import 'package:flutter/material.dart';

import 'package:hu_accomponist/features/discussion/discussion_page.dart';
import 'package:hu_accomponist/features/guides/guides_page.dart';
import 'package:hu_accomponist/features/home/home_page.dart';
import 'package:hu_accomponist/features/hum/hum_page.dart';
import 'package:hu_accomponist/features/onboarding/onboarding_store.dart';
import 'package:hu_accomponist/features/quiz/Quiz_Home_Page.dart';
import 'package:hu_accomponist/features/search/Music_Library_Page.dart';
import 'package:hu_accomponist/features/settings/settings_page.dart';
import 'package:hu_accomponist/features/shell/disk_bar.dart';
import 'package:hu_accomponist/features/shell/disk_drawer.dart';
import 'package:hu_accomponist/features/shell/disk_pages.dart';
import 'package:hu_accomponist/features/shell/menu_disk.dart';
import 'package:hu_accomponist/features/shell/minigame_hub.dart';
import 'package:hu_accomponist/features/shell/section_tabs.dart';
import 'package:hu_accomponist/features/shell/shell_controller.dart';
import 'package:hu_accomponist/features/shell/tutorial_overlay.dart';
import 'package:hu_accomponist/features/shelf/Shelf_Page.dart';
import 'package:hu_accomponist/integrations/auth/auth_controller.dart';
import 'package:hu_accomponist/main.dart' show ScoreViewerPage;
import 'package:hu_accomponist/shared/theme/Color_Theme.dart';
import 'package:hu_accomponist/shared/theme/Design_Tokens.dart';

/// The signed-in app: the current page, the disk bar along the bottom, the
/// disk drawer and, the first time, the tutorial.
///
/// Pages are hosted here rather than pushed, so changing page doesn't stack
/// routes. The Practice Room, and Practice inside it, is kept alive once
/// built (a score, an exercise and a recording in progress should survive a
/// look at User Account); every other
/// page is built when shown and dropped when left, as it was when each was a
/// pushed route, so a hum doesn't keep playing from another page.
class AppShell extends StatefulWidget {
  final AuthController auth;
  final ShellController controller;
  final OnboardingStore onboarding;

  /// Builds the page for a slot and, in a section with tabs, the tab;
  /// tests stand in for the real pages, which need the microphone, a
  /// WebView and the server.
  @visibleForTesting
  final Widget Function(int slot, int tab)? pageBuilder;

  const AppShell({
    super.key,
    required this.auth,
    required this.controller,
    this.onboarding = const OnboardingStore(),
    this.pageBuilder,
  });

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with SingleTickerProviderStateMixin {
  ShellController get _shell => widget.controller;

  late final AnimationController _fade;

  bool _drawerOpen = false;

  /// The tutorial step being shown, or null when there is no tutorial.
  int? _tutorialStep;
  int _tutorialRequestsSeen = 0;
  int _lastIndex = PageSlot.home;

  /// The Practice Room is built the first time it is shown and kept after
  /// that.
  bool _practiceBuilt = false;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(vsync: this, duration: Motion.base, value: 1);
    _lastIndex = _shell.index;
    _practiceBuilt = _shell.index == PageSlot.practiceRoom;
    _tutorialRequestsSeen = _shell.tutorialRequests;
    _shell.addListener(_onShellChanged);
    widget.auth.addListener(_onAuthChanged);
    _startTutorialIfFirstRun();
  }

  @override
  void dispose() {
    _shell.removeListener(_onShellChanged);
    widget.auth.removeListener(_onAuthChanged);
    _fade.dispose();
    super.dispose();
  }

  // ── Tutorial ───────────────────────────────────────────────────────

  Future<void> _startTutorialIfFirstRun() async {
    final done = await widget.onboarding.hasCompleted();
    if (!done && mounted && _tutorialStep == null) _beginTutorial();
  }

  void _beginTutorial() {
    _shell.goTo(PageSlot.home);
    setState(() {
      _drawerOpen = false;
      _tutorialStep = TutorialStep.welcome;
    });
  }

  void _setStep(int step) {
    if (!mounted || _tutorialStep == null) return;
    setState(() => _tutorialStep = step);
  }

  void _nextStep() {
    final step = _tutorialStep;
    if (step == null) return;
    if (step == TutorialStep.hold) {
      // Skipping the hold: show what it would have done.
      _openDrawer();
      return;
    }
    if (step == TutorialStep.drawer) {
      setState(() => _drawerOpen = false);
    }
    _setStep(step + 1);
    if (step + 1 == TutorialStep.tour) _shell.goTo(PageSlot.home);
  }

  /// Ends the tour, finished or skipped, and remembers it so it doesn't
  /// start by itself again.
  Future<void> _endTutorial() async {
    setState(() {
      _tutorialStep = null;
      _drawerOpen = false;
    });
    _shell.goTo(PageSlot.home);
    await widget.onboarding.setCompleted(true);
  }

  // ── Shell changes ──────────────────────────────────────────────────

  List<DiskPage> get _pages => diskPages;

  /// Roles arrive with the account: the Guides tab shows its editing
  /// tools only to authors, so it rebuilds when they change.
  void _onAuthChanged() {
    if (mounted) setState(() {});
  }

  void _onShellChanged() {
    if (_shell.tutorialRequests != _tutorialRequestsSeen) {
      _tutorialRequestsSeen = _shell.tutorialRequests;
      _beginTutorial();
    }
    if (_shell.index == PageSlot.practiceRoom) _practiceBuilt = true;
    if (_shell.index != _lastIndex) {
      _lastIndex = _shell.index;
      _fade.forward(from: 0);
    }
    if (mounted) setState(() {});
  }

  void _openDrawer() {
    if (_drawerOpen) return;
    setState(() {
      _drawerOpen = true;
      if (_tutorialStep == TutorialStep.hold) {
        _tutorialStep = TutorialStep.drawer;
      }
    });
  }

  void _closeDrawer() {
    if (!_drawerOpen) return;
    setState(() {
      _drawerOpen = false;
      if (_tutorialStep == TutorialStep.drawer) {
        _tutorialStep = TutorialStep.tour;
      }
    });
    if (_tutorialStep == TutorialStep.tour) _shell.goTo(PageSlot.home);
  }

  void _pickFromDrawer(int index) {
    _shell.goTo(index);
    _closeDrawer();
  }

  // ── Build ──────────────────────────────────────────────────────────

  Widget _page(int slot) {
    final tabs = sectionTabs[slot];
    // Minigames has no tab row: pick a game, exit it to pick another.
    if (slot == PageSlot.minigames && tabs != null) {
      return MinigameHub(
        games: tabs,
        gameBuilder: (game) => _leaf(slot, game),
        hideChrome: _shell.immersive,
      );
    }
    if (tabs == null) {
      // Home has the menu disk in its header; other pages without tabs get
      // a top line for it.
      if (slot == PageSlot.home) return _leaf(slot, 0);
      return MenuDiskStrip(child: _leaf(slot, 0));
    }
    return SectionTabs(
      tabs: tabs,
      selected: _shell.tabOf(slot),
      onSelected: (tab) => _shell.goTo(slot, tab: tab),
      pageBuilder: (tab) => _leaf(slot, tab),
      keepAliveTab: slot == PageSlot.practiceRoom ? PracticeTab.practice : null,
      hideTabs: _shell.immersive,
    );
  }

  Widget _leaf(int slot, int tab) =>
      widget.pageBuilder?.call(slot, tab) ?? _realPage(slot, tab);

  Widget _realPage(int slot, int tab) => switch ((slot, tab)) {
    (PageSlot.home, _) => HomePage(userName: widget.auth.user?.displayName),
    (PageSlot.practiceRoom, PracticeTab.search) => const Music_Library_Page(),
    (PageSlot.practiceRoom, PracticeTab.shelf) => const Shelf_Page(),
    (PageSlot.practiceRoom, _) => ScoreViewerPage(
      selected: _shell.practiceScore,
    ),
    (PageSlot.discussion, _) => const DiscussionPage(),
    (PageSlot.learning, _) => GuidesPage(auth: widget.auth),
    (PageSlot.minigames, MinigameTab.quiz) => const Quiz_Home_Page(),
    (PageSlot.minigames, _) => const HumPage(),
    _ => SettingsPage(auth: widget.auth),
  };

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The bar steps aside for the keyboard rather than riding up on it, and
    // for a page that wants the whole screen.
    final barVisible = media.viewInsets.bottom == 0 && !_shell.immersive;
    final barHeight = DiskBar.heightFor(context);
    final pages = _pages;
    // A slot not offered shows Home meanwhile. User Account is a page with
    // no disk: while it shows, no disk is marked.
    final index = _shell.index < PageSlot.count ? _shell.index : PageSlot.home;
    final blocking = _drawerOpen || _tutorialStep != null;

    // Pages are told the bar's height is part of the bottom inset, so their
    // SafeAreas and scroll views already keep clear of it.
    final pageMedia = media.copyWith(
      padding: media.padding.copyWith(
        bottom: barVisible ? barHeight : media.padding.bottom,
      ),
      viewPadding: media.viewPadding.copyWith(
        bottom: barVisible ? barHeight : media.viewPadding.bottom,
      ),
    );

    return PopScope(
      // Back closes the drawer or the tour first, then returns to Home,
      // and only then leaves the app.
      canPop: !blocking && index == PageSlot.home,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_drawerOpen) {
          _closeDrawer();
        } else if (_tutorialStep != null) {
          _endTutorial();
        } else {
          _shell.goTo(PageSlot.home);
        }
      },
      child: ColoredBox(
        color: TurntablePalette.background,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MediaQuery(
              data: pageMedia,
              child: MenuDiskScope(
                page: pageFor(_shell.index),
                onOpen: _openDrawer,
                child: InShellPage(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (var slot = 0; slot < PageSlot.count; slot++)
                        if ((slot == PageSlot.practiceRoom && _practiceBuilt) ||
                            slot == index)
                          _hosted(slot, active: slot == index),
                    ],
                  ),
                ),
              ),
            ),
            if (barVisible)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: DiskBar(
                  index: index,
                  onSelected: _shell.goTo,
                  onHold: _openDrawer,
                  pages: pages,
                ),
              ),
            DiskDrawer(
              open: _drawerOpen,
              index: index,
              onSelected: _pickFromDrawer,
              onClose: _closeDrawer,
              pages: pages,
            ),
            if (_tutorialStep case final step?)
              Positioned.fill(
                child: TutorialOverlay(
                  step: step,
                  barHeight: barHeight,
                  onNext: _nextStep,
                  onSkip: _endTutorial,
                  onDone: _endTutorial,
                  pages: pages,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// One page of the shell. The Practice Room stays in the tree while
  /// another page is shown, hidden and with its animations stopped. The
  /// wrapper widgets are the same whether or not the page is active, so
  /// switching never rebuilds the page from scratch.
  Widget _hosted(int slot, {required bool active}) {
    return Offstage(
      key: ValueKey(slot),
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: FadeTransition(
          opacity: active ? _fade : const AlwaysStoppedAnimation<double>(1),
          child: _page(slot),
        ),
      ),
    );
  }
}
