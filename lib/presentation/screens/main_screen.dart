import 'dart:ui';
 
import 'package:flutter/material.dart';
import 'package:flutter_sms_inbox/flutter_sms_inbox.dart';
import 'package:hive_flutter/hive_flutter.dart';
 
import 'package:wallet/data/models/transaction.dart';
 
import 'package:wallet/presentation/screens/dashboard_screen.dart';
import 'package:wallet/presentation/screens/history_screen.dart';
import 'package:wallet/presentation/screens/input_screen.dart';
import 'package:wallet/presentation/screens/reports_screen.dart';
import 'package:wallet/presentation/screens/settings_screen.dart';
import 'package:wallet/services/permission_helper.dart';
 
import 'package:wallet/services/sms_transaction_service.dart';
 
class _CenteredInBarFabLocation extends FloatingActionButtonLocation {
  const _CenteredInBarFabLocation(this.offsetY);
 
  /// How far to move the FAB down from the bar's top edge.
  final double offsetY;
 
  @override
  Offset getOffset(ScaffoldPrelayoutGeometry geometry) {
    final fab = geometry.floatingActionButtonSize;
 
    final x = (geometry.scaffoldSize.width - fab.width) / 2;
    final y = geometry.contentBottom - fab.height / 2 + offsetY;
    final maxY = geometry.scaffoldSize.height - fab.height;
 
    // snackBarSize is deliberately not used, so the FAB stays put.
    return Offset(x, y > maxY ? maxY : y);
  }
}
 
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});
 
  @override
  State<MainScreen> createState() => _MainScreenState();
}
 
class _MainScreenState extends State<MainScreen> {
  // ===========================================================================
  // NAVIGATION
  // ===========================================================================
 
  int _currentIndex = 0;
 
  late PageController _pageController;
 
  // ===========================================================================
  // SMS
  // ===========================================================================
 
  final SmsQuery _smsQuery = SmsQuery();
 
  final SmsTransactionService _transactionService =
      const SmsTransactionService();
 
  /// True while the SMS dialog is currently displayed.
  bool _isSmsDialogOpen = false;
 
  /// True when the user explicitly dismissed the SMS dialog.
  ///
  /// This prevents the dialog from appearing again during the
  /// current app session. When the application is restarted, this value
  /// becomes false again.
  bool _smsDialogDismissed = false;
 
  /// Prevents multiple SMS processing operations at the same time.
  bool _isProcessingSms = false;
 
  // ===========================================================================
  // PAGES
  // ===========================================================================
 
  final List<Widget> _pages = const [
    DashboardScreen(),
    HistoryScreen(),
    ReportsScreen(),
    SettingsScreen(),
  ];
 
  // ===========================================================================
  // INIT
  // ===========================================================================
 
  @override
  void initState() {
    super.initState();
 
    _pageController = PageController();
 
    // Wait until the Dashboard has been rendered before opening
    // the SMS dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showRecentSmsDialog();
    });
  }
 
  // ===========================================================================
  // DISPOSE
  // ===========================================================================
 
  @override
  void dispose() {
    _pageController.dispose();
 
    super.dispose();
  }
 
  // ===========================================================================
  // TAB NAVIGATION
  // ===========================================================================
 
  void _onTabTapped(int index) {
    _pageController.jumpToPage(index);
 
    setState(() {
      _currentIndex = index;
    });
  }
 
  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
  }
 
  // ===========================================================================
  // ADD MANUAL TRANSACTION
  // ===========================================================================
 
  void _onAddTransaction() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const InputScreen()),
    );
  }
 
  // ===========================================================================
  // SHOW RECENT SMS DIALOG
  // ===========================================================================
 
  Future<void> _showRecentSmsDialog() async {
    // Don't show if the user explicitly dismissed it during this session.
    if (_smsDialogDismissed) {
      return;
    }
 
    // Don't open the same dialog multiple times.
    if (_isSmsDialogOpen) {
      return;
    }
 
    // Only show it on Dashboard.
    if (_currentIndex != 0) {
      return;
    }
 
    // Load latest SMS.
    final messages = await _getRecentTransactionSms();
 
    if (!mounted) {
      return;
    }
 
    // Nothing to show.
    if (messages.isEmpty) {
      return;
    }
 
    _isSmsDialogOpen = true;
 
    // barrierDismissible is false because we need to know when the user
    // taps outside the modal.
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogContext) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
 
          // User tapped outside the modal.
          onTap: () {
            Navigator.of(dialogContext).pop('dismissed');
          },
 
          child: Center(
            child: GestureDetector(
              // Consume taps inside the modal so they don't reach the
              // outer GestureDetector.
              onTap: () {},
 
              child: Material(
                color: Colors.transparent,
 
                child: _RecentSmsDialog(
                  messages: messages,
 
                  onSmsSelected: (sms) async {
                    await _addSmsAsTransaction(sms, dialogContext);
                  },
 
                  onClose: () {
                    Navigator.of(dialogContext).pop('dismissed');
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
 
    _isSmsDialogOpen = false;
 
    // User explicitly dismissed the modal (tap outside or close button).
    // It will not appear again until the app is restarted.
    if (result == 'dismissed') {
      _smsDialogDismissed = true;
    }
  }
 
  // ===========================================================================
  // GET RECENT TRANSACTION SMS
  // ===========================================================================
 
  Future<List<_RecentSms>> _getRecentTransactionSms() async {
    try {
      // SMS permission
      final hasPermission = await PermissionHelper.requestSmsPermission();
 
      if (!hasPermission) {
        return [];
      }
 
      // Transaction box
      final transactionBox = Hive.box<Transaction>('transactions');
 
      // Hashes of SMS that have already been added
      final addedSmsHashes = transactionBox.values
          .map((transaction) => transaction.smsHash)
          .whereType<String>()
          .toSet();
 
      // Date range
      final now = DateTime.now();
 
      final todayStart = DateTime(now.year, now.month, now.day);
 
      final yesterdayStart = todayStart.subtract(const Duration(days: 1));
 
      // Read SMS
      final smsList = await _smsQuery.querySms(
        kinds: [SmsQueryKind.inbox],
        count: 1000,
        sort: true,
      );
 
      final result = <_RecentSms>[];
 
      final seenIds = <String>{};
 
      // Filter SMS
      for (int index = 0; index < smsList.length; index++) {
        final sms = smsList[index];
 
        final date = sms.date ?? DateTime.now();
 
        // Only today and yesterday.
        if (date.isBefore(yesterdayStart)) {
          continue;
        }
 
        // Ignore future SMS.
        if (date.isAfter(now)) {
          continue;
        }
 
        final body = (sms.body ?? '').trim();
 
        final sender = (sms.sender ?? 'Unknown').trim();
 
        // Ignore empty SMS.
        if (body.isEmpty) {
          continue;
        }
 
        // Generate SMS hash.
        final smsHash = SmsHashUtil.generate(
          sender: sender,
          body: body,
          date: date,
        );
 
        // IMPORTANT: if this SMS was already saved as a transaction,
        // don't show it.
        if (addedSmsHashes.contains(smsHash)) {
          continue;
        }
 
        // Check whether this SMS is a transaction SMS. The keyword detection
        // remains inside SmsTransactionService.
        if (!_transactionService.isTransactionSms(body)) {
          continue;
        }
 
        // Create unique UI ID.
        final id = '${sender}_${date.millisecondsSinceEpoch}_$index';
 
        if (seenIds.contains(id)) {
          continue;
        }
 
        seenIds.add(id);
 
        result.add(_RecentSms(id: id, sender: sender, body: body, date: date));
      }
 
      // Newest first.
      result.sort((a, b) => b.date.compareTo(a.date));
 
      return result;
    } catch (e) {
      //TODO: Handle error appropriately, e.g., log it or show a message to the user.
 
      return [];
    }
  }
 
  // ===========================================================================
  // SMS -> TRANSACTION -> INPUT SCREEN
  // ===========================================================================
 
  Future<void> _addSmsAsTransaction(
    _RecentSms sms,
    BuildContext dialogContext,
  ) async {
    // Prevent multiple taps.
    if (_isProcessingSms) {
      return;
    }
 
    setState(() {
      _isProcessingSms = true;
    });
 
    try {
      // Convert SMS to Transaction.
      final result = _transactionService.createTransaction(
        sender: sms.sender,
        body: sms.body,
        date: sms.date,
      );
 
      // Conversion failed.
      if (!result.isSuccess) {
        if (!mounted) {
          return;
        }
 
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.errorMessage ?? 'Unable to create transaction from SMS.',
            ),
          ),
        );
 
        return;
      }
 
      // Get generated transaction.
      final transaction = result.transaction!;
 
      // Close SMS dialog.
      //
      // IMPORTANT: We DO NOT set _smsDialogDismissed here. This is a
      // selection, not a dismissal, so the dialog can appear again after
      // InputScreen.
      if (dialogContext.mounted) {
        Navigator.of(dialogContext).pop('sms_selected');
      }
 
      // Open InputScreen, which displays/edits/saves the transaction.
      if (!mounted) {
        return;
      }
 
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              InputScreen(editTransaction: transaction, isSmsTransaction: true),
        ),
      );
 
      // User returned from InputScreen. Reload SMS list and show the dialog
      // again. The newly saved SMS is excluded because its smsHash is stored
      // in the Transaction.
      if (!mounted) {
        return;
      }
 
      if (!_smsDialogDismissed) {
        _isProcessingSms = false;
        await _showRecentSmsDialog();
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
 
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to process this SMS.')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isProcessingSms = false;
        });
      }
    }
  }
 
  static const double _navBarHeight = 64;
 
  // ===========================================================================
  // BUILD
  // ===========================================================================
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
 
    return PopScope(
      canPop: _currentIndex == 0,
 
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          return;
        }
 
        if (_currentIndex != 0) {
          _onTabTapped(0);
        }
      },
 
      child: Scaffold(
        extendBody: true, // <-- add this
        backgroundColor: Colors.transparent,
        // Page content
        body: PageView(
          controller: _pageController,
          onPageChanged: _onPageChanged,
          children: _pages,
        ),
 
        // Floating pill-style bottom navigation.
        // Floating pill-style bottom navigation.
        bottomNavigationBar: Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              top: _navBarHeight / 2,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 1.5, sigmaY: 1.5),
                  child: ColoredBox(
                    color: Theme.of(
                      context,
                    ).scaffoldBackgroundColor.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ),
            SafeArea(
              minimum: const EdgeInsets.only(bottom: 2),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Material(
                  // Light tint of the theme's primary color.
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: 0.10),
                    scheme.surface,
                  ),
                  elevation: 6,
                  shadowColor: scheme.primary.withValues(alpha: 0.35),
                  surfaceTintColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(32),
                    // side: BorderSide(
                    //   // color: scheme.primary.withValues(alpha: 0.22),
                    // ),
                  ),
                  child: SizedBox(
                    height: _navBarHeight,
                    child: Row(
                      children: [
                        _NavItem(
                          icon: Icons.dashboard_rounded,
                          selectedIcon: Icons.dashboard_rounded,
                          label: 'Dashboard',
                          selected: _currentIndex == 0,
                          onTap: () => _onTabTapped(0),
                        ),
                        _NavItem(
                          icon: Icons.receipt_long_rounded,
                          selectedIcon: Icons.receipt_long_rounded,
                          label: 'History',
                          selected: _currentIndex == 1,
                          onTap: () => _onTabTapped(1),
                        ),
                        // Gap for the add button.
                        const SizedBox(width: 72),
                        _NavItem(
                          icon: Icons.bar_chart_rounded,
                          selectedIcon: Icons.bar_chart_rounded,
                          label: 'Reports',
                          selected: _currentIndex == 2,
                          onTap: () => _onTabTapped(2),
                        ),
                        _NavItem(
                          icon: Icons.settings_rounded,
                          selectedIcon: Icons.settings_rounded,
                          label: 'Settings',
                          selected: _currentIndex == 3,
                          onTap: () => _onTabTapped(3),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
 
        // Add transaction
        floatingActionButton: FloatingActionButton(
          onPressed: _onAddTransaction,
          tooltip: 'Add transaction',
          elevation: 2,
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          shape: const CircleBorder(),
          child: const Icon(Icons.add_rounded, size: 28),
        ),
 
        // Centered inside the floating bar.
        floatingActionButtonLocation: const _CenteredInBarFabLocation(
          _navBarHeight / 3.5,
        ),
      ),
    );
  }
}
 
// =============================================================================
// NAV ITEM
// =============================================================================
 
class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
 
  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
 
    return Expanded(
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        highlightShape: BoxShape.circle,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              width: selected ? 46 : 28,
              height: 28,
              decoration: BoxDecoration(
                color: selected ? scheme.primary : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                selected ? selectedIcon : icon,
                size: 20,
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 250),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}
 
// =============================================================================
// RECENT SMS MODEL
// =============================================================================
 
class _RecentSms {
  final String id;
 
  final String sender;
 
  final String body;
 
  final DateTime date;
 
  const _RecentSms({
    required this.id,
    required this.sender,
    required this.body,
    required this.date,
  });
}
 
// =============================================================================
// CUSTOM SMS DIALOG
// =============================================================================
 
class _RecentSmsDialog extends StatelessWidget {
  final List<_RecentSms> messages;
 
  final Future<void> Function(_RecentSms sms) onSmsSelected;
 
  final VoidCallback onClose;
 
  const _RecentSmsDialog({
    required this.messages,
    required this.onSmsSelected,
    required this.onClose,
  });
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
 
    // Screen size
    final screenSize = MediaQuery.sizeOf(context);
 
    // Maximum modal size
    const maxDialogWidth = 500.0;
    const maxDialogHeight = 650.0;
 
    // Dynamic size
    final calculatedWidth = screenSize.width * 0.90;
    final calculatedHeight = screenSize.height * 0.75;
 
    final dialogWidth = calculatedWidth > maxDialogWidth
        ? maxDialogWidth
        : calculatedWidth;
 
    final dialogHeight = calculatedHeight > maxDialogHeight
        ? maxDialogHeight
        : calculatedHeight;
 
    return Container(
      width: dialogWidth,
      height: dialogHeight,
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: 32,
            spreadRadius: 2,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Column(
          children: [
            // Header
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
              color: scheme.primaryContainer.withValues(alpha: 0.45),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      Icons.sms_outlined,
                      color: scheme.onPrimary,
                      size: 23,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Recent transactions',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Detected from your SMS',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Close',
                    onPressed: onClose,
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
            ),
 
            // Count row
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Row(
                children: [
                  Text(
                    '${messages.length} ${messages.length == 1 ? 'message' : 'messages'}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Today and yesterday',
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
 
            // SMS list
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                itemCount: messages.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  return _SmsDialogCard(
                    sms: messages[index],
                    onTap: () {
                      onSmsSelected(messages[index]);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
 
// =============================================================================
// SMS CARD
// =============================================================================
 
class _SmsDialogCard extends StatelessWidget {
  final _RecentSms sms;
 
  final VoidCallback onTap;
 
  const _SmsDialogCard({required this.sms, required this.onTap});
 
  /// Pulls an amount like "Rs.1,250.00", "INR 500" or "₹99" out of the SMS
  /// for display only. The real amount is still parsed by
  /// SmsTransactionService.
  String? _extractAmount(String body) {
    final match = RegExp(
      r'(?:rs\.?|inr|₹)\s*([\d,]+(?:\.\d+)?)',
      caseSensitive: false,
    ).firstMatch(body);
 
    if (match == null) return null;
 
    return '₹${match.group(1)}';
  }
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = sms.body.toLowerCase();
 
    // Detect income/expense only for UI icon. The actual transaction type is
    // still determined by SmsTransactionService.
    final isIncome =
        body.contains('credited') ||
        body.contains('credit') ||
        body.contains('deposited') ||
        body.contains('received');
 
    final icon = isIncome ? Icons.south_west_rounded : Icons.north_east_rounded;
 
    final iconColor = isIncome
        ? const Color(0xFF2E7D32)
        : const Color(0xFFD32F2F);
 
    final amount = _extractAmount(sms.body);
 
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: iconColor, size: 21),
              ),
 
              const SizedBox(width: 12),
 
              // SMS content
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            sms.sender,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _formatDate(sms.date),
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
 
                    const SizedBox(height: 6),
 
                    Text(
                      sms.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.4,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
 
                    const SizedBox(height: 10),
 
                    Row(
                      children: [
                        if (amount != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: iconColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Text(
                              '${isIncome ? '+' : '-'} $amount',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: iconColor,
                              ),
                            ),
                          ),
                        const Spacer(),
                        Text(
                          'Add',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: scheme.primary,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: scheme.primary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
 
  // ===========================================================================
  // DATE FORMAT
  // ===========================================================================
 
  String _formatDate(DateTime date) {
    final now = DateTime.now();
 
    final today = DateTime(now.year, now.month, now.day);
 
    final smsDate = DateTime(date.year, date.month, date.day);
 
    if (smsDate == today) {
      return '${date.hour.toString().padLeft(2, '0')}:'
          '${date.minute.toString().padLeft(2, '0')}';
    }
 
    return 'Yesterday';
  }
}
 