import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_strings.dart';
import '../../theme/app_tokens.dart';

/// Bottom navigation bar switching between Tables explorer and SQL console.
class BottomNavBar extends StatelessWidget {
  final int selectedIndex;
  final AppStrings strings;
  final ValueChanged<int> onDestinationSelected;

  const BottomNavBar({
    super.key,
    required this.selectedIndex,
    required this.strings,
    required this.onDestinationSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppTokens.surface(context),
        border: Border(
          top: BorderSide(color: AppTokens.hairline(context), width: 0.8),
        ),
      ),
      child: NavigationBar(
        selectedIndex: selectedIndex,
        height: 60,
        backgroundColor: Colors.transparent,
        onDestinationSelected: (idx) {
          HapticFeedback.selectionClick();
          onDestinationSelected(idx);
        },
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.table_rows_outlined),
            selectedIcon: const Icon(Icons.table_rows),
            label: strings.navTables,
          ),
          NavigationDestination(
            icon: const Icon(Icons.terminal_outlined),
            selectedIcon: const Icon(Icons.terminal),
            label: strings.navSql,
          ),
        ],
      ),
    );
  }
}
