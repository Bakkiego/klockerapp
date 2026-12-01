import 'package:flutter/material.dart';
import 'leave_screen.dart';
import 'leave_request_form_screen.dart';

/// Manager/admin leave workspace: approve company requests, or apply for
/// their own leave. Nested under Time Management → Leave.
class LeaveHubScreen extends StatelessWidget {
  const LeaveHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isWeb = MediaQuery.of(context).size.width > 800;

    // Own TabController so this doesn't fight Time Management's outer tabs.
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: theme.scaffoldBackgroundColor,
            child: TabBar(
              tabAlignment: isWeb ? TabAlignment.center : TabAlignment.fill,
              isScrollable: isWeb,
              indicatorColor: scheme.primary,
              labelColor: scheme.primary,
              unselectedLabelColor: scheme.onSurfaceVariant,
              tabs: const [
                Tab(text: 'Approve'),
                Tab(text: 'Request Leave'),
              ],
            ),
          ),
          const Expanded(
            child: TabBarView(
              children: [
                LeaveScreen(),
                LeaveRequestFormScreen(embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
