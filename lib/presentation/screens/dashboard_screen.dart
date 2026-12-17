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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          "Wallet",
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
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
        child: ListView(children: [_buildHeader(), _buildSourceList()]),
      ),
    );
  }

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
    return BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      boxShadow: [
        BoxShadow(
          color: baseColor.withValues(alpha: 0.12),
          blurRadius: 8,
          offset: const Offset(0, 4),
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
            size: 18,
            color: baseColor,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            source.name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
    return Container(
      key: ValueKey('${source.id}_front'),
      height: double.infinity,
      decoration: _cardDecoration(baseColor),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildCardTitleRow(source, baseColor, bgColor),
              const SizedBox(height: 12),
              Text(
                source.isBalanceHidden
                    ? "₹ ••••••••"
                    : "₹ ${format.format(source.balance.abs())}",
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: _getBalanceColor(source, usagePercent),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "Last update: ${DateFormat('dd/MM hh:mm a').format(source.lastUpdated)}",
                style: const TextStyle(fontSize: 10, color: Colors.grey),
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

    return _buildLiquidCard(
      source: source,
      baseColor: baseColor,
      progress: progress,
      liquidColor: reached ? Colors.green : baseColor,
      chipText: reached ? "🎉" : "${(progress * 100).toStringAsFixed(0)}%",
      chipColor: reached ? Colors.green.shade800 : baseColor,
      amountText: source.isBalanceHidden
          ? "₹ ••••••••"
          : "₹ ${format.format(source.balance)}",
      subText: source.isBalanceHidden
          ? "of ₹ ••••"
          : target > 0
          ? "of ₹ ${compactFormat.format(target)}"
          : "No target set",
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

    return _buildLiquidCard(
      source: source,
      baseColor: baseColor,
      progress: level,
      liquidColor: liquidColor,
      chipText: hasCredit
          ? "Credit"
          : "${(usagePercent * 100).toStringAsFixed(0)}%",
      chipColor: liquidColor,
      amountText: source.isBalanceHidden
          ? "₹ ••••••••"
          : "₹ ${format.format(source.balance.abs())}",
      subText: source.isBalanceHidden
          ? "of ₹ •••• limit"
          : limit > 0
          ? "of ₹ ${compactFormat.format(limit)} limit"
          : "No limit set",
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
    return Container(
      key: ValueKey('${source.id}_front'),
      height: double.infinity,
      decoration: _cardDecoration(liquidColor),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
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
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildCardTitleRow(
                    source,
                    baseColor,
                    Colors.white.withValues(alpha: 0.75),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        chipText,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: chipColor,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    amountText,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subText,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Colors.black54,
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
      padding: const EdgeInsets.all(11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(source.name, style: const TextStyle(fontSize: 8)),
          _buildSwitchRow(
            title: "Include in total",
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
            title: "Hide balance",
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
        Text(title, style: const TextStyle(fontSize: 13)),
        Transform.scale(
          scale: 0.65,
          child: Switch(value: value, onChanged: onChanged),
        ),
      ],
    );
  }

  Widget _buildHeader() {
    return ValueListenableBuilder<Box<Source>>(
      valueListenable: Boxes.getSources().listenable(),
      builder: (context, box, _) {
        // Calculations only happen when box updates
        final sources = box.values.toList();
        double availableBalance = sources
            .where((s) => s.isIncludedInTotal)
            .fold(0, (sum, s) => sum + s.balance);
        double totalBalance = sources.fold(0, (sum, s) => sum + s.balance);

        return RepaintBoundary(
          child: Container(
            margin: const EdgeInsets.all(12),
            padding: const EdgeInsets.all(20),
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [Colors.blue.shade600, Colors.blue.shade800],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Available Balance",
                  style: TextStyle(fontSize: 14, color: Colors.white70),
                ),
                Text(
                  "₹ ${format.format(availableBalance)}",
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                const Divider(color: Colors.white24, height: 1),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Total Balance",
                          style: TextStyle(fontSize: 14, color: Colors.white70),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _isBalanceVisible
                              ? "₹ ${format.format(totalBalance)}"
                              : "₹ ••••••••",
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: Icon(
                        _isBalanceVisible
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: Colors.white70,
                      ),
                      onPressed: () async {
                        if (_isBalanceVisible) {
                          setState(() {
                            _isBalanceVisible = false;
                          });
                          return;
                        }

                        final authenticated = await _authenticateUser();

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
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSourceList() {
    return ValueListenableBuilder<Box<Source>>(
      valueListenable: Boxes.getSources().listenable(),
      builder: (context, box, _) {
        final sortedSources = box.values.toList()
          ..sort((a, b) => a.order.compareTo(b.order));

        return Padding(
          padding: const EdgeInsets.all(12.0),
          child: ReorderableWrap(
            spacing: 12,
            runSpacing: 12,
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
                height: 130,
                key: ValueKey(source.id),
                width: MediaQuery.of(context).size.width / 2 - 20,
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
