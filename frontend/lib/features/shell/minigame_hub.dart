import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:hu_accomponist/features/shell/disk_pages.dart';
import 'package:hu_accomponist/features/shell/menu_disk.dart';
import 'package:hu_accomponist/shared/theme/Color_Theme.dart';
import 'package:hu_accomponist/shared/theme/Design_Tokens.dart';
import 'package:hu_accomponist/shared/ui/section_heading.dart';

/// Minigames: a list of games to pick from, and the picked game.
///
/// There is no tab row. Arriving on Minigames always shows the list (the
/// shell builds this page fresh on each visit), and a game is left with its
/// Exit button, back to the list, before another can be picked.
class MinigameHub extends StatefulWidget {
  /// The games, in list order ([MinigameTab]).
  final List<DiskPage> games;

  /// Builds the game at an index of [games].
  final Widget Function(int game) gameBuilder;

  /// The game wants the whole screen: the Exit bar steps aside.
  final bool hideChrome;

  const MinigameHub({
    super.key,
    required this.games,
    required this.gameBuilder,
    this.hideChrome = false,
  });

  @override
  State<MinigameHub> createState() => _MinigameHubState();
}

class _MinigameHubState extends State<MinigameHub> {
  /// The game being played, or null while the list shows.
  int? _open;

  void _play(int game) {
    HapticFeedback.selectionClick();
    setState(() => _open = game);
  }

  void _exit() {
    HapticFeedback.selectionClick();
    setState(() => _open = null);
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    // Material gives the text a style; without one Flutter draws its
    // fallback, a bright yellow double underline.
    return Material(
      color: PracticePalette.ivory,
      child: AnimatedSwitcher(
        duration: Motion.base,
        switchInCurve: Motion.enter,
        child: open == null
            ? _Picker(
                key: const ValueKey('picker'),
                games: widget.games,
                onPick: _play,
              )
            : _Playing(
                key: ValueKey('game-$open'),
                game: widget.games[open],
                hideChrome: widget.hideChrome,
                onExit: _exit,
                child: widget.gameBuilder(open),
              ),
      ),
    );
  }
}

class _Picker extends StatelessWidget {
  final List<DiskPage> games;
  final ValueChanged<int> onPick;

  const _Picker({super.key, required this.games, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            physics: AppScroll.physics,
            padding: const EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.xl,
            ),
            children: [
              Row(
                children: [
                  const MenuDisk(),
                  const Flexible(child: SectionHeading('MINIGAMES')),
                ],
              ),
              const SizedBox(height: Space.lg),
              for (var i = 0; i < games.length; i++) ...[
                if (i > 0) const SizedBox(height: Space.sm),
                _GameCard(game: games[i], onTap: () => onPick(i)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  final DiskPage game;
  final VoidCallback onTap;

  const _GameCard({required this.game, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Play ${game.title}',
      excludeSemantics: true,
      child: Material(
        color: PracticePalette.paper,
        borderRadius: Radii.cardRadius,
        child: InkWell(
          onTap: onTap,
          borderRadius: Radii.cardRadius,
          child: Container(
            padding: const EdgeInsets.all(Space.md),
            decoration: BoxDecoration(
              borderRadius: Radii.cardRadius,
              border: Border.all(
                color: PracticePalette.lightGold.withValues(alpha: 0.65),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    color: PracticePalette.ivory,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(game.icon, size: 28, color: PracticePalette.gold),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game.title,
                        style: const TextStyle(
                          color: PracticePalette.brown,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: Space.xxs),
                      Text(
                        game.caption,
                        style: const TextStyle(
                          color: PracticePalette.mutedBrown,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.play_arrow_rounded,
                  color: PracticePalette.gold,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A game, under a top line with the menu disk, an Exit button and the
/// game's name.
class _Playing extends StatelessWidget {
  final DiskPage game;
  final bool hideChrome;
  final VoidCallback onExit;
  final Widget child;

  const _Playing({
    super.key,
    required this.game,
    required this.hideChrome,
    required this.onExit,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final showBar = !hideChrome;
    // The tree keeps its shape whether or not the bar shows, so hiding it
    // never rebuilds the game from scratch.
    return Column(
      children: [
        if (showBar)
          Material(
            color: PracticePalette.paper,
            child: SafeArea(
              bottom: false,
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: PracticePalette.lightGold.withValues(alpha: 0.65),
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.md,
                  vertical: Space.xs,
                ),
                child: Row(
                  children: [
                    const MenuDisk(),
                    TextButton.icon(
                      onPressed: onExit,
                      icon: const Icon(Icons.arrow_back_rounded, size: 18),
                      label: const Text('Exit'),
                      style: TextButton.styleFrom(
                        foregroundColor: PracticePalette.gold,
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Icon(
                      game.icon,
                      size: 16,
                      color: PracticePalette.mutedBrown,
                    ),
                    const SizedBox(width: Space.xxs),
                    Flexible(
                      child: Text(
                        game.title,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: PracticePalette.brown,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          const SizedBox.shrink(),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: showBar,
            child: child,
          ),
        ),
      ],
    );
  }
}
