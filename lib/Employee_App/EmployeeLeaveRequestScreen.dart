import 'package:flutter/material.dart';
import 'package:klockerapp/screens/employee-screens/components/time_management_components/leave_request_form_screen.dart';

/// Employee-shell entry point for requesting leave.
///
/// The form itself lives in [LeaveRequestFormScreen] so managers (via
/// Leave hub → Request Leave) and employees share one implementation.
class LeaveRequestScreen extends StatelessWidget {
  const LeaveRequestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const LeaveRequestFormScreen(embedded: false);
  }
}
