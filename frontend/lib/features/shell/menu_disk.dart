import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:hu_accomponist/features/shell/disk_pages.dart';
import 'package:hu_accomponist/features/shell/mini_disk.dart';
import 'package:hu_accomponist/shared/theme/Design_Tokens.dart';

/// What the menu disk needs from the shell: the page being shown and how to
/// open the disk drawer.
class MenuDiskScope extends InheritedWidget {
  final DiskPage page;
  final VoidCallback onOpen;

  const MenuDiskScope({
    super.key,
    required this.page,
    required this.onOpen,
    required super.child,
  });

  static MenuDiskScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MenuDiskScope>();

  @override
  bool updateShouldNotify(MenuDiskScope old) =>
      old.page != page || old.onOpen != onOpen;
}

/// The still disk at the top left of a page, on the same line as its tabs
/// or header. Tapping it opens the disk drawer. Outside the shell (a pushed
/// page, a test) it takes no room.
class MenuDisk extends StatelessWidget {
  static const double size = 36;

  const MenuDisk({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = MenuDiskScope.maybeOf(context);
    if (scope == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: Space.sm),
      child: Semantics(
        button: true,
        label: 'All pages',
        excludeSemantics: true,
        onTap: scope.onOpen,
        child: Tooltip(
          message: 'All pages',
          triggerMode: TooltipTriggerMode.manual,
          waitDuration: navTooltipWait,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              scope.onOpen();
            },
            child: MiniDisk(
              size: size,
              diskColor: scope.page.diskColor,
              icon: scope.page.icon,
              active: true,
            ),
          ),
        ),
      ),
    );
  }
}
