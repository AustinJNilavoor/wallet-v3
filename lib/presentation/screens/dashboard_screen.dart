import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:local_auth/local_auth.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/source_icons.dart';
import 'package:wallet/data/models/source.dart';
import 'package:reorderables/reorderables.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  final format = NumberFormat('##,##,##0.00');
  final compactFormat = NumberFormat('##,##,##0');
  Set<String> flippedCards = {};
  bool _isBalanceVisible = false;

  /// One shared controller drives the wave motion of every milestone card.
  late final AnimationController _waveController;
  final LocalAuthentication _localAuth = LocalAuthentication();

  ColorScheme get _scheme => Theme.of(context).colorScheme;

  /// A card is masked only if the user chose to hide it AND the total
  /// balance is not currently revealed. Nothing is written to Hive.
  bool _isHidden(Source source) =>
      source.isBalanceHidden && !_isBalanceVisible;

  Future<bool> _authenticateUser() async {
    try {
      return await _localAuth.authenticate(
        localizedReason: 'Authenticate to view your balance',
        biometricOnly: true,
      );
    } catch (e) {
      debugPrint('Biometric authentication failed: $e');
      return false;
    }
  }

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  Color _getBalanceColor(Source source, double usage) {
    if (source.type != SourceType.creditCard) {
      return source.balance >= 0 ? Colors.green : Colors.red;
    }
    if (source.type == SourceType.creditCard && source.balance > 0) {
      return Colors.green;
    }
    if (usage < 0.3) return Colors.blue;
    if (usage < 0.4) return Colors.orange;
    return Colors.red;
  }

  Color _getProgressColor(double usage) {
    if (usage < 0.3) return Colors.blue;
    if (usage < 0.4) return Colors.orange;
    return Colors.red;
  }

  /// Milestone progress = saved balance / target (stored in `limit`).
  double _milestoneProgress(Source source) {
    final target = source.limit ?? 0;
    if (target <= 0) return 0.0;
    return (source.balance / target).clamp(0.0, 1.0).toDouble();
  }

  // ───────────────────────── BUILD ─────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Wallet',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () {
          if (flippedCards.isNotEmpty) {
            setState(() {
              flippedCards.clear();
            });
          }
        },
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _buildHeader(),
            _buildSectionHeader(),
            _buildSourceList(),
            SizedBox(height: 60),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── HEADER ─────────────────────────

  Widget _buildHeader() {
    final scheme = _scheme;

    return ValueListenableBuilder<Box<Source>>(
      valueListenable: Boxes.getSources().listenable(),
      builder: (context, box, _) {
        // Calculations only happen when box updates
        final sources = box.values.toList();
        double availableBalance = sources
            .where((s) => s.isIncludedInTotal)
            .fold(0, (sum, s) => sum + s.balance);
        double totalBalance = sources.fold(0, (sum, s) => sum + s.balance);

        final onColor = scheme.onPrimary;

        return RepaintBoundary(
          child: Container(
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  scheme.primary,
                  Color.lerp(scheme.primary, scheme.tertiary, 0.45)!,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: scheme.primary.withValues(alpha: 0.28),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(
                children: [
                  // Soft decorative circles
                  Positioned(
                    right: -40,
                    top: -50,
                    child: _circle(160, onColor.withValues(alpha: 0.08)),
                  ),
                  Positioned(
                    right: 40,
                    bottom: -60,
                    child: _circle(120, onColor.withValues(alpha: 0.06)),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.account_balance_wallet_outlined,
                              size: 18,
                              color: onColor.withValues(alpha: 0.8),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Available balance',
                              style: TextStyle(
                                fontSize: 14,
                                color: onColor.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '₹ ${format.format(availableBalance)}',
                            style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: onColor,
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Container(
                          padding: const EdgeInsets.fromLTRB(16, 10, 6, 10),
                          decoration: BoxDecoration(
                            color: onColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Total balance',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: onColor.withValues(alpha: 0.75),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    AnimatedSwitcher(
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      // Keep old and new text pinned to the
                                      // left while they cross-fade.
                                      layoutBuilder:
                                          (currentChild, previousChildren) {
                                            return Stack(
                                              alignment: Alignment.centerLeft,
                                              children: [
                                                ...previousChildren,
                                                if (currentChild != null)
                                                  currentChild,
                                              ],
                                            );
                                          },
                                      child: Text(
                                        _isBalanceVisible
                                            ? '₹ ${format.format(totalBalance)}'
                                            : '₹ ••••••••',
                                        key: ValueKey(_isBalanceVisible),
                                        style: TextStyle(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w600,
                                          color: onColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: Icon(
                                  _isBalanceVisible
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  color: onColor.withValues(alpha: 0.85),
                                ),
                                onPressed: () async {
                                  if (_isBalanceVisible) {
                                    setState(() {
                                      _isBalanceVisible = false;
                                    });
                                    return;
                                  }

                                  final authenticated =
                                      await _authenticateUser();

                                  if (!mounted) return;

                                  if (authenticated) {
                                    setState(() {
                                      _isBalanceVisible = true;
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _circle(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );

  Widget _buildSectionHeader() {
    final scheme = _scheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 4),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              'Your sources',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ),
          Icon(Icons.touch_app_outlined, size: 15, color: scheme.outline),
          const SizedBox(width: 4),
          Text(
            'Tap to flip, hold to reorder',
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── CARDS ─────────────────────────

  Widget _buildSourceCard(Source source) {
    double usagePercent = 0.0;

    final creditLimit = source.limit ?? 0;

    if (source.type == SourceType.creditCard && creditLimit > 0) {
      usagePercent = source.balance.abs() / creditLimit;
      usagePercent = usagePercent.clamp(0.0, 1.0).toDouble();
    }

    final baseColor = Color(source.colorValue);
    final bgColor = baseColor.withValues(alpha: 0.15);
    final isFlipped = flippedCards.contains(source.id);

    Widget front;
    if (source.type == SourceType.milestone) {
      front = _buildMilestoneFrontCard(source, baseColor, bgColor);
    } else if (source.type == SourceType.creditCard) {
      front = _buildCreditCardFrontCard(
        source,
        baseColor,
        bgColor,
        usagePercent,
      );
    } else {
      front = _buildFrontCard(source, baseColor, bgColor, usagePercent);
    }

    return RepaintBoundary(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          setState(() {
            if (isFlipped) {
              flippedCards.remove(source.id);
            } else {
              flippedCards.add(source.id);
            }
          });
        },
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          transitionBuilder: (child, animation) {
            return SlideTransition(
              position: Tween(
                begin: const Offset(0.2, 0),
                end: Offset.zero,
              ).animate(animation),
              child: FadeTransition(opacity: animation, child: child),
            );
          },
          child: isFlipped ? _buildBackCard(source, baseColor) : front,
        ),
      ),
    );
  }

  BoxDecoration _cardDecoration(Color baseColor) {
    final scheme = _scheme;

    return BoxDecoration(
      color: scheme.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: baseColor.withValues(alpha: 0.22)),
      boxShadow: [
        BoxShadow(
          color: baseColor.withValues(alpha: 0.14),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
    );
  }

  Widget _buildCardTitleRow(
    Source source,
    Color baseColor,
    Color bgColor, {
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          height: 36,
          width: 36,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            SourceIcons.icons[source.iconIndex],
            size: 19,
            color: baseColor,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            source.name,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  /// Plain card for normal sources (no liquid).
  Widget _buildFrontCard(
    Source source,
    Color baseColor,
    Color bgColor,
    double usagePercent,
  ) {
    final scheme = _scheme;

    return Container(
      key: ValueKey('${source.id}_front'),
      height: double.infinity,
      decoration: _cardDecoration(baseColor),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCardTitleRow(source, baseColor, bgColor),
              const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _isHidden(source)
                      ? '₹ ••••••••'
                      : '₹ ${format.format(source.balance.abs())}',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: _getBalanceColor(source, usagePercent),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Updated ${DateFormat('dd MMM, hh:mm a').format(source.lastUpdated)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Milestone: liquid level = saved / target.
  Widget _buildMilestoneFrontCard(
    Source source,
    Color baseColor,
    Color bgColor,
  ) {
    final progress = _milestoneProgress(source);
    final target = source.limit ?? 0;
    final reached = progress >= 1.0;
    final hidden = _isHidden(source);

    return _buildLiquidCard(
      source: source,
      baseColor: baseColor,
      progress: progress,
      liquidColor: reached ? Colors.green : baseColor,
      chipText: reached ? '🎉' : '${(progress * 100).toStringAsFixed(0)}%',
      chipColor: reached ? Colors.green.shade800 : baseColor,
      amountText: hidden ? '₹ ••••••••' : '₹ ${format.format(source.balance)}',
      subText: hidden
          ? 'of ₹ ••••'
          : target > 0
          ? 'of ₹ ${compactFormat.format(target)}'
          : 'No target set',
    );
  }

  /// Credit card: liquid level = utilisation, colour follows utilisation
  /// (blue < 30%, orange < 40%, red above). Green when there is no dues.
  Widget _buildCreditCardFrontCard(
    Source source,
    Color baseColor,
    Color bgColor,
    double usagePercent,
  ) {
    final limit = source.limit ?? 0;
    final hasCredit = source.balance > 0;
    final level = hasCredit ? 0.0 : usagePercent;
    final liquidColor = hasCredit
        ? Colors.green
        : _getProgressColor(usagePercent);
    final hidden = _isHidden(source);

    return _buildLiquidCard(
      source: source,
      baseColor: baseColor,
      progress: level,
      liquidColor: liquidColor,
      chipText: hasCredit
          ? 'Credit'
          : '${(usagePercent * 100).toStringAsFixed(0)}%',
      chipColor: liquidColor,
      amountText: hidden
          ? '₹ ••••••••'
          : '₹ ${format.format(source.balance.abs())}',
      subText: hidden
          ? 'of ₹ •••• limit'
          : limit > 0
          ? 'of ₹ ${compactFormat.format(limit)} limit'
          : 'No limit set',
    );
  }

  /// Shared liquid-fill card used by milestones and credit cards.
  Widget _buildLiquidCard({
    required Source source,
    required Color baseColor,
    required double progress,
    required Color liquidColor,
    required String chipText,
    required Color chipColor,
    required String amountText,
    required String subText,
  }) {
    final scheme = _scheme;
    final glass = scheme.surface.withValues(alpha: 0.78);

    return Container(
      key: ValueKey('${source.id}_front'),
      height: double.infinity,
      decoration: _cardDecoration(liquidColor),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0, end: progress),
                  duration: const Duration(milliseconds: 1800),
                  curve: Curves.easeInOutCubicEmphasized,
                  builder: (context, level, _) {
                    // Colour also glides smoothly when utilisation changes.
                    return TweenAnimationBuilder<Color?>(
                      tween: ColorTween(end: liquidColor),
                      duration: const Duration(milliseconds: 600),
                      builder: (context, animatedColor, _) {
                        return AnimatedBuilder(
                          animation: _waveController,
                          builder: (context, _) {
                            return CustomPaint(
                              painter: _LiquidPainter(
                                level: level,
                                phase: _waveController.value * 2 * math.pi,
                                color: animatedColor ?? liquidColor,
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCardTitleRow(
                    source,
                    baseColor,
                    glass,
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: glass,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        chipText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: chipColor,
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      amountText,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBackCard(Source source, Color baseColor) {
    return Container(
      height: double.infinity,
      key: ValueKey('${source.id}_back'),
      decoration: _cardDecoration(baseColor),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 14,
                decoration: BoxDecoration(
                  color: baseColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  source.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const Spacer(),
          _buildSwitchRow(
            title: 'Include in total',
            value: source.isIncludedInTotal,
            onChanged: (v) async {
              source.isIncludedInTotal = v;
              try {
                await source.save();
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Failed to save changes')),
                );
              }
            },
          ),
          _buildSwitchRow(
            title: 'Hide balance',
            value: source.isBalanceHidden,
            onChanged: (v) async {
              // Require fingerprint only when unhiding.
              if (!v) {
                final authenticated = await _authenticateUser();

                if (!authenticated || !mounted) return;
              }

              source.isBalanceHidden = v;

              try {
                await source.save();
              } catch (e) {
                if (!mounted) return;

                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Failed to save changes')),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSwitchRow({
    required String title,
    required bool value,
    required Function(bool) onChanged,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: const TextStyle(fontSize: 12.5)),
        Transform.scale(
          scale: 0.62,
          child: Switch(value: value, onChanged: onChanged),
        ),
      ],
    );
  }

  // ───────────────────────── LIST ─────────────────────────

  Widget _buildSourceList() {
    return ValueListenableBuilder<Box<Source>>(
      valueListenable: Boxes.getSources().listenable(),
      builder: (context, box, _) {
        final sortedSources = box.values.toList()
          ..sort((a, b) => a.order.compareTo(b.order));

        if (sortedSources.isEmpty) {
          final scheme = _scheme;
          return Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              children: [
                Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 48,
                  color: scheme.outline,
                ),
                const SizedBox(height: 12),
                Text(
                  'No sources yet',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          );
        }

        const double hPadding = 16;
        const double spacing = 12;
        final cardWidth =
            (MediaQuery.of(context).size.width - hPadding * 2 - spacing) / 2 -
            0.5;

        return Padding(
          padding: const EdgeInsets.fromLTRB(hPadding, 12, hPadding, 0),
          child: ReorderableWrap(
            spacing: spacing,
            runSpacing: spacing,
            needsLongPressDraggable: true,
            onReorder: (oldIndex, newIndex) {
              HapticFeedback.mediumImpact();

              final item = sortedSources.removeAt(oldIndex);
              sortedSources.insert(newIndex, item);

              final Map<dynamic, Source> updates = {};
              for (int i = 0; i < sortedSources.length; i++) {
                sortedSources[i].order = i;
                updates[sortedSources[i].key] = sortedSources[i];
              }

              box.putAll(updates);
            },
            children: List.generate(sortedSources.length, (index) {
              final source = sortedSources[index];
              return SizedBox(
                height: 136,
                key: ValueKey(source.id),
                width: cardWidth,
                child: _buildSourceCard(source),
              );
            }),
          ),
        );
      },
    );
  }
}

/// Paints a liquid that fills the canvas up to [level] (0..1) with
/// two layered sine waves moving in opposite directions.
class _LiquidPainter extends CustomPainter {
  final double level; // 0..1
  final double phase; // 0..2π, loops seamlessly
  final Color color;

  _LiquidPainter({
    required this.level,
    required this.phase,
    required this.color,
  });

  Path _wavePath(
    Size size, {
    required double top,
    required double amplitude,
    required double frequency,
    required double phaseShift,
  }) {
    final path = Path()..moveTo(0, size.height);
    const step = 2.0;
    for (double x = 0; x <= size.width + step; x += step) {
      final y =
          top +
          math.sin((x / size.width) * 2 * math.pi * frequency + phaseShift) *
              amplitude;
      path.lineTo(x, y);
    }
    path.lineTo(size.width, size.height);
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (level <= 0.001) return;

    // Liquid surface Y. Slight overshoot space so waves never clip at 100%.
    final top = size.height * (1 - level);

    // Wave calms down near empty and full so it looks natural.
    final calm = math.sin(level.clamp(0.0, 1.0) * math.pi);
    final amp = 5.5 * calm;

    // Back wave
    final back = _wavePath(
      size,
      top: top,
      amplitude: amp * 1.2,
      frequency: 1.2,
      phaseShift: -phase + 1.5,
    );
    canvas.drawPath(
      back,
      Paint()
        ..style = PaintingStyle.fill
        ..color = color.withValues(alpha: 0.22),
    );

    // Front wave with vertical gradient
    final front = _wavePath(
      size,
      top: top,
      amplitude: amp,
      frequency: 1.6,
      phaseShift: phase,
    );
    canvas.drawPath(
      front,
      Paint()
        ..style = PaintingStyle.fill
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.34),
            color.withValues(alpha: 0.55),
          ],
        ).createShader(Rect.fromLTWH(0, top - amp, size.width, size.height)),
    );

    // Soft highlight line on the surface
    final highlight = Path();
    const step = 2.0;
    for (double x = 0; x <= size.width + step; x += step) {
      final y =
          top + math.sin((x / size.width) * 2 * math.pi * 1.6 + phase) * amp;
      if (x == 0) {
        highlight.moveTo(x, y);
      } else {
        highlight.lineTo(x, y);
      }
    }
    canvas.drawPath(
      highlight,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.35 * calm),
    );
  }

  @override
  bool shouldRepaint(covariant _LiquidPainter old) {
    return old.level != level || old.phase != phase || old.color != color;
  }
}