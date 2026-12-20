import 'package:flutter/material.dart';

import 'package:hu_accomponist/features/guides/guideline_editor_page.dart';
import 'package:hu_accomponist/integrations/auth/auth_controller.dart';
import 'package:hu_accomponist/integrations/guidelines/guideline_models.dart';
import 'package:hu_accomponist/integrations/guidelines/guideline_repository.dart';
import 'package:hu_accomponist/integrations/server/api_client.dart';
import 'package:hu_accomponist/shared/theme/Color_Theme.dart';
import 'package:hu_accomponist/shared/theme/Design_Tokens.dart';
import 'package:hu_accomponist/shared/ui/section_heading.dart';

/// The Guides tab. Everyone reads the published how-to-play guidelines
/// here. Admins and verified contributors also get "Mine"/"All" (drafts
/// included) and the editor; the server refuses changes from anyone else.
class GuidesPage extends StatefulWidget {
  final AuthController auth;
  final GuidelineRepository repository;

  const GuidesPage({
    super.key,
    required this.auth,
    this.repository = const ApiGuidelineRepository(),
  });

  @override
  State<GuidesPage> createState() => _GuidesPageState();
}

class _GuidesPageState extends State<GuidesPage> {
  bool _mine = true;
  List<Guideline>? _guidelines;
  String? _error;

  bool get _canAuthor =>
      (widget.auth.user?.canAuthorGuidelines ?? false) &&
      widget.auth.token != null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(GuidesPage old) {
    super.didUpdateWidget(old);
    // Signing in as an author (or out) changes what the list shows.
    final wasAuthor = _authorWhenLoaded;
    if (wasAuthor != null && wasAuthor != _canAuthor) _load();
  }

  bool? _authorWhenLoaded;

  Future<void> _load() async {
    final author = _canAuthor;
    _authorWhenLoaded = author;
    setState(() => _error = null);
    try {
      final list = author
          ? await widget.repository.list(token: widget.auth.token, mine: _mine)
          : await widget.repository.list();
      if (mounted) setState(() => _guidelines = list);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  Future<void> _edit([Guideline? guideline]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => GuidelineEditorPage(
          auth: widget.auth,
          repository: widget.repository,
          initial: guideline,
        ),
      ),
    );
    if (saved == true) _load();
  }

  void _read(Guideline guideline) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: PracticePalette.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.modal)),
      ),
      builder: (_) => _GuidelineReader(guideline: guideline),
    );
  }

  void _show(bool mine) {
    if (mine == _mine) return;
    setState(() {
      _mine = mine;
      _guidelines = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final author = _canAuthor;
    return Scaffold(
      backgroundColor: PracticePalette.ivory,
      floatingActionButton: author
          ? FloatingActionButton.extended(
              onPressed: () => _edit(),
              backgroundColor: PracticePalette.gold,
              foregroundColor: PracticePalette.paper,
              icon: const Icon(Icons.edit_rounded),
              label: const Text('New guideline'),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: RefreshIndicator(
              color: PracticePalette.gold,
              onRefresh: _load,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: AppScroll.physics,
                ),
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.lg,
                      Space.lg,
                      Space.lg,
                      Space.md,
                    ),
                    sliver: SliverToBoxAdapter(child: _header(author)),
                  ),
                  ..._body(author),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(bool author) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeading('LEARNING AREA'),
        const SizedBox(height: Space.md),
        const Text(
          'How to play',
          style: TextStyle(
            color: PracticePalette.brown,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: Space.xxs),
        const Text(
          'Guidelines for eras, composers and pieces, and what the '
          'feedback listens for.',
          style: TextStyle(
            color: PracticePalette.mutedBrown,
            fontSize: 14,
            height: 1.35,
          ),
        ),
        if (author) ...[
          const SizedBox(height: Space.md),
          _MineAllToggle(mine: _mine, onChanged: _show),
        ],
      ],
    );
  }

  List<Widget> _body(bool author) {
    Widget fill(Widget child) => SliverFillRemaining(
      hasScrollBody: false,
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Center(child: child),
      ),
    );

    if (_error != null) {
      return [
        fill(
          _Notice(
            icon: Icons.cloud_off_rounded,
            message: _error!,
            action: OutlinedButton(
              onPressed: _load,
              style: OutlinedButton.styleFrom(
                foregroundColor: PracticePalette.gold,
                side: const BorderSide(color: PracticePalette.lightGold),
                shape: const StadiumBorder(),
              ),
              child: const Text('Try again'),
            ),
          ),
        ),
      ];
    }
    final guidelines = _guidelines;
    if (guidelines == null) {
      return [
        fill(
          const SizedBox.square(
            dimension: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: PracticePalette.gold,
            ),
          ),
        ),
      ];
    }
    if (guidelines.isEmpty) {
      return [
        fill(
          _Notice(
            icon: Icons.menu_book_rounded,
            message: author
                ? 'No guidelines yet. Write one for an era, a composer or a '
                      'piece, and add rubrics the feedback can check.'
                : 'No guidelines yet.',
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        // Clear of the "New guideline" button.
        padding: EdgeInsets.fromLTRB(
          Space.lg,
          0,
          Space.lg,
          author ? 96 : Space.xl,
        ),
        sliver: SliverList.separated(
          itemCount: guidelines.length,
          separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
          itemBuilder: (context, i) {
            final g = guidelines[i];
            return _GuidelineCard(
              guideline: g,
              showStatus: author,
              onTap: () => author && g.editable ? _edit(g) : _read(g),
            );
          },
        ),
      ),
    ];
  }
}

/// "Mine" or "All", for authors: a pill in the page's gold, not Material's
/// default segmented button.
class _MineAllToggle extends StatelessWidget {
  final bool mine;
  final ValueChanged<bool> onChanged;

  const _MineAllToggle({required this.mine, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget option(String label, bool value) {
      final active = mine == value;
      return Semantics(
        button: true,
        selected: active,
        child: InkWell(
          onTap: () => onChanged(value),
          borderRadius: Radii.pillRadius,
          child: AnimatedContainer(
            duration: Motion.fast,
            padding: const EdgeInsets.symmetric(
              horizontal: Space.md,
              vertical: Space.xs,
            ),
            decoration: BoxDecoration(
              color: active ? PracticePalette.gold : Colors.transparent,
              borderRadius: Radii.pillRadius,
            ),
            child: Text(
              label,
              style: TextStyle(
                color: active
                    ? PracticePalette.paper
                    : PracticePalette.mutedBrown,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: PracticePalette.paper,
          borderRadius: Radii.pillRadius,
          border: Border.all(color: PracticePalette.lightGold),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [option('Mine', true), option('All', false)],
        ),
      ),
    );
  }
}

/// One guideline in the list: its title, tags, how many rubrics it has and
/// who wrote it, and for authors whether it's published.
class _GuidelineCard extends StatelessWidget {
  final Guideline guideline;
  final bool showStatus;
  final VoidCallback onTap;

  const _GuidelineCard({
    required this.guideline,
    required this.showStatus,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final g = guideline;
    final rubrics = g.rubrics.length;
    return Material(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: PracticePalette.ivory,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.menu_book_rounded,
                  size: 20,
                  color: PracticePalette.gold,
                ),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.title,
                      style: const TextStyle(
                        color: PracticePalette.brown,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    if (g.tags.isNotEmpty) ...[
                      const SizedBox(height: Space.xs),
                      _Tags(tags: g.tags),
                    ],
                    if (rubrics > 0 || g.ownerName.isNotEmpty) ...[
                      const SizedBox(height: Space.xs),
                      Text(
                        [
                          if (rubrics > 0)
                            '$rubrics ${rubrics == 1 ? 'rubric' : 'rubrics'}',
                          if (g.ownerName.isNotEmpty) 'by ${g.ownerName}',
                        ].join('  ·  '),
                        style: const TextStyle(
                          color: PracticePalette.mutedBrown,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              if (showStatus)
                _StatusBadge(published: g.published)
              else
                const Icon(
                  Icons.chevron_right_rounded,
                  color: PracticePalette.lightGold,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small ivory pills, one per tag.
class _Tags extends StatelessWidget {
  final List<String> tags;
  const _Tags({required this.tags});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: Space.xxs,
      runSpacing: Space.xxs,
      children: [
        for (final t in tags)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xs,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: PracticePalette.ivory,
              borderRadius: Radii.pillRadius,
              border: Border.all(
                color: PracticePalette.lightGold.withValues(alpha: 0.8),
              ),
            ),
            child: Text(
              t,
              style: const TextStyle(
                color: PracticePalette.gold,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

/// An icon and a line of text in the middle of the page: empty or failed.
class _Notice extends StatelessWidget {
  final IconData icon;
  final String message;
  final Widget? action;

  const _Notice({required this.icon, required this.message, this.action});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 40, color: PracticePalette.lightGold),
        const SizedBox(height: Space.sm),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: PracticePalette.mutedBrown,
            fontSize: 14,
            height: 1.4,
          ),
        ),
        if (action != null) ...[const SizedBox(height: Space.md), action!],
      ],
    );
  }
}

/// One guideline to read: its text, what it applies to, and what the
/// feedback listens for.
class _GuidelineReader extends StatelessWidget {
  final Guideline guideline;
  const _GuidelineReader({required this.guideline});

  @override
  Widget build(BuildContext context) {
    final rubrics = guideline.rubrics.where((r) => r.enabled).toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(
          Space.lg,
          Space.sm,
          Space.lg,
          Space.xl,
        ),
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: Space.md),
              decoration: BoxDecoration(
                color: PracticePalette.lightGold,
                borderRadius: Radii.pillRadius,
              ),
            ),
          ),
          Text(
            guideline.title,
            style: const TextStyle(
              color: PracticePalette.brown,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: Space.xs),
          const GoldRule(),
          if (guideline.tags.isNotEmpty) ...[
            const SizedBox(height: Space.sm),
            _Tags(tags: guideline.tags),
          ],
          const SizedBox(height: Space.md),
          if (guideline.body.isNotEmpty)
            Text(
              guideline.body,
              style: const TextStyle(
                color: PracticePalette.brown,
                fontSize: 15,
                height: 1.45,
              ),
            ),
          if (rubrics.isNotEmpty) ...[
            const SizedBox(height: Space.lg),
            const Text(
              'WHAT THE FEEDBACK LISTENS FOR',
              style: TextStyle(
                color: PracticePalette.gold,
                fontSize: 11,
                letterSpacing: 1.6,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.xs),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: PracticePalette.ivory,
                borderRadius: Radii.cardRadius,
                border: Border.all(
                  color: PracticePalette.lightGold.withValues(alpha: 0.65),
                ),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < rubrics.length; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : Space.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.hearing_rounded,
                            size: 16,
                            color: PracticePalette.gold,
                          ),
                          const SizedBox(width: Space.xs),
                          Expanded(
                            child: Text(
                              _rubricText(rubrics[i]),
                              style: const TextStyle(
                                color: PracticePalette.brown,
                                fontSize: 13,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

String _rubricText(Rubric r) => r.sourceText.isNotEmpty
    ? r.sourceText
    : (r.label.isNotEmpty ? r.label : r.metric);

class _StatusBadge extends StatelessWidget {
  final bool published;
  const _StatusBadge({required this.published});

  @override
  Widget build(BuildContext context) {
    final color = published ? PracticePalette.gold : PracticePalette.mutedBrown;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: Radii.pillRadius,
      ),
      child: Text(
        published ? 'Published' : 'Draft',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
