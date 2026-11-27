import '../../constants/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../constants/api_constants.dart';
import '../../provider/attendance_provider.dart';
import '../../routes/app_routes.dart';
import '../../services/api_service.dart';
import '../../services/session_manager.dart';
import 'field_excutive_attendance.dart';
import 'field_executive_feedback.dart';
import 'field_executive_personal_info.dart';
import 'field_executive_privacy_policy.dart';
import 'field_executive_stock_in_hand.dart';
import '../Delivery_person/delivery_track_order.dart';
import '../reimbursement/reimbursement_screen.dart';
import '../wallet/wallet_screen.dart';
import '../../widgets/placeholder.dart';

class CombinedProfileScreen extends StatefulWidget {
  final String userName;
  final int roleId;
  final String roleName;

  const CombinedProfileScreen({
    super.key,
    this.userName = 'Jenny Doe',
    required this.roleId,
    required this.roleName,
  });

  @override
  State<CombinedProfileScreen> createState() => _CombinedProfileScreenState();
}

class _CombinedProfileScreenState extends State<CombinedProfileScreen> {
  static const Color midGreen = AppColors.primary;
  static const Color darkGreen = AppColors.primary;
  bool _isLoggingOut = false;
  late String _displayName;

  @override
  void initState() {
    super.initState();
    _displayName = widget.userName.trim();
    _loadProfileName();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AttendanceProvider>().initialize(roleId: widget.roleId);
    });
  }

  String _readString(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return '';
  }

  Future<void> _loadProfileName() async {
    try {
      final profile = await ApiService.fetchFieldExecutivePersonalInfo(
        roleId: widget.roleId,
      );
      if (!mounted) return;

      final firstName = _readString(profile, const ['first_name']);
      final lastName = _readString(profile, const ['last_name']);
      final fullName = [
        firstName,
        lastName,
      ].where((part) => part.isNotEmpty).join(' ').trim();
      final fallbackName = _readString(profile, const [
        'name',
        'full_name',
        'user_name',
        'username',
      ]);
      final resolvedName = fullName.isNotEmpty ? fullName : fallbackName;

      if (resolvedName.isEmpty || resolvedName == _displayName) {
        return;
      }

      setState(() {
        _displayName = resolvedName;
      });
    } catch (_) {
      // Keep the existing fallback name if the profile request fails.
    }
  }

  String _formatTime(DateTime dateTime) {
    return DateFormat('hh:mm a').format(dateTime.toLocal());
  }

  Future<void> _handleClockIn() async {
    try {
      final response = await context.read<AttendanceProvider>().clockIn(
        roleId: widget.roleId,
        apiCall: () => ApiService.instance.clockIn(roleId: widget.roleId),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(response)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Something went wrong during clock-in. Please try again.',
          ),
        ),
      );
    }
  }

  Future<void> _handleClockOut() async {
    try {
      final response = await context.read<AttendanceProvider>().clockOut(
        roleId: widget.roleId,
        apiCall: () => ApiService.instance.clockOut(roleId: widget.roleId),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(response)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Something went wrong during clock-out. Please try again.',
          ),
        ),
      );
    }
  }

  Future<void> _handleLogout() async {
    if (_isLoggingOut) return;

    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Log out'),
          content: const Text('Are you sure you want to log out?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Log out'),
            ),
          ],
        );
      },
    );

    if (shouldLogout != true || !mounted) return;

    setState(() => _isLoggingOut = true);

    try {
      final response = await ApiService.instance.logout(roleId: widget.roleId);
      if (!mounted) return;

      if (!response.success) {
        setState(() => _isLoggingOut = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              response.message ?? 'Logout failed. Please try again.',
            ),
          ),
        );
        return;
      }

      await SessionManager.logoutAndNavigate(roleId: widget.roleId);
      if (!mounted) return;
      return;
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoggingOut = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Something went wrong during logout. Please try again.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final attendanceProvider = context.watch<AttendanceProvider>();
    final loginTime = attendanceProvider.attendance.clockInAt == null
        ? '00:00 AM'
        : _formatTime(attendanceProvider.attendance.clockInAt!);
    final logoutTime = attendanceProvider.attendance.clockOutAt == null
        ? '00:00 PM'
        : _formatTime(attendanceProvider.attendance.clockOutAt!);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0,
        toolbarHeight: 76,
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: false,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [midGreen, darkGreen],
            ),
          ),
        ),
        titleSpacing: 18,
        title: Text(
          "Hi, $_displayName",
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () {
              // intentionally left empty — navigation disabled per request
            },
            icon: const Icon(Icons.notifications_none, color: Colors.white),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Attendance header cards (compact)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: Colors.black12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _TimeCard(
                        title: "Clockin",
                        time: loginTime,
                        bg: AppColors.primarySurface,
                        iconBg: AppColors.primary,
                        icon: attendanceProvider.isUpdating
                            ? Icons.sync
                            : Icons.login,
                        titleColor: AppColors.primary,
                        onTap: attendanceProvider.canClockIn
                            ? _handleClockIn
                            : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _TimeCard(
                        title: "Clockout",
                        time: logoutTime,
                        bg: const Color(0xFFFFE9E9),
                        iconBg: const Color(0xFFEE2D2A),
                        icon: attendanceProvider.isUpdating
                            ? Icons.sync
                            : Icons.logout,
                        titleColor: const Color(0xFFEE2D2A),
                        onTap: attendanceProvider.canClockOut
                            ? _handleClockOut
                            : null,
                      ),
                    ),
                  ],
                ),
              ),

              // All options (combined from both screenshots)
              _OptionTile(
                icon: Icons.person,
                label: "Personal Information",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => FieldExecutivePersonalInfo(
                        roleId: widget.roleId,
                        roleName: widget.roleName,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.account_balance_wallet_outlined,
                label: "Reimbursement",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ReimbursementScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.event_available,
                label: "Attendance",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => field_executive_attendance(
                        roleId: widget.roleId,
                        roleName: widget.roleName,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.local_shipping,
                label: "Pick up request",
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.DeliveryRequestListScreen,
                    arguments: deliveryrequestlistArguments(
                      roleId: widget.roleId,
                      roleName: widget.roleName,
                      deliveryType: DeliveryRequestTypes.pickup,
                      showCompletedOnly: true,
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.handyman,
                label: "Repair part request",
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.DeliveryRequestListScreen,
                    arguments: deliveryrequestlistArguments(
                      roleId: widget.roleId,
                      roleName: widget.roleName,
                      deliveryType: DeliveryRequestTypes.part,
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.location_on_outlined,
                label: "Track Your Work",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => TotalDeliveryScreen(
                        roleId: widget.roleId,
                        roleName: widget.roleName,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.warehouse,
                label: "Stock in Hand",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          StockInHandScreen(roleId: 0, roleName: ''),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.privacy_tip_outlined,
                label: "Privacy policy",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => fieldexecutivePrivacyPolicyScreen(
                        roleId: 0,
                        roleName: '',
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.privacy_tip_outlined,
                label: "Feedbacks ",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          fieldexecutiveFeedbackScreen(roleId: 0, roleName: ''),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.privacy_tip_outlined,
                label: "Help & Support",
                onTap: () {},
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.payment_rounded,
                label: "Payment",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ComingSoonScreen(
                        roleId: widget.roleId,
                        roleName: widget.roleName,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.payments_outlined,
                label: "Wallet",
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => WalletScreen(
                        roleId: widget.roleId,
                        roleName: widget.roleName,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              _OptionTile(
                icon: Icons.logout,
                label: _isLoggingOut ? "Logging out..." : "Log out",
                iconColor: const Color(0xFFEE2D2A),
                textColor: const Color(0xFFEE2D2A),
                trailing: _isLoggingOut
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            Color(0xFFEE2D2A),
                          ),
                        ),
                      )
                    : const Icon(Icons.arrow_forward, color: Color(0xFFEE2D2A)),
                onTap: _isLoggingOut ? () {} : _handleLogout,
              ),
            ],
          ),
        ),
      ),
      // bottom navigation removed as requested — screen is static and will not navigate
    );
  }
}

class _TimeCard extends StatelessWidget {
  final String title;
  final String time;
  final Color bg;
  final Color iconBg;
  final IconData icon;
  final Color titleColor;
  final VoidCallback? onTap;

  const _TimeCard({
    required this.title,
    required this.time,
    required this.bg,
    required this.iconBg,
    required this.icon,
    required this.titleColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          height: 74,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.black12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: iconBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Icon(icon, color: Colors.white, size: 16),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    title,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Text(
                time,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color iconColor;
  final Color textColor;

  const _OptionTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.iconColor = AppColors.primary,
    this.textColor = Colors.black,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.black12),
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
            trailing ??
                const Icon(Icons.arrow_forward, color: AppColors.primary),
          ],
        ),
      ),
    );
  }
}
