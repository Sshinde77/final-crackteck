import 'package:flutter/material.dart';

import '../notification_center_screen.dart';

class EnigneerNotificationScreen extends StatelessWidget {
  final int roleId;
  final String roleName;

  const EnigneerNotificationScreen({
    super.key,
    required this.roleId,
    required this.roleName,
  });

  @override
  Widget build(BuildContext context) =>
      NotificationCenterScreen(roleId: roleId, roleName: roleName);
}
