import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/discipline_provider.dart';

/// Widget hiển thị biểu tượng ngọn lửa chuỗi ngày học liên tục (Streak Flame)
/// và số ngày streak hiện tại theo chuẩn Material 3
class StreakCard extends StatefulWidget {
  const StreakCard({super.key});

  @override
  State<StreakCard> createState() => _StreakCardState();
}

class _StreakCardState extends State<StreakCard>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    // Hiệu ứng nhịp đập nhẹ nhàng cho ngọn lửa kỷ luật
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);

    _scaleAnimation = Tween<double>(begin: 0.95, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final discipline = Provider.of<DisciplineProvider>(context);

    final currentStreak = discipline.currentStreak;
    final longestStreak = discipline.longestStreak;
    final isCompleted = discipline.isTodayGoalCompleted;

    // Phân cấp trạng thái ngọn lửa theo số ngày Streak:
    // 0 ngày: tắt lửa (xám nguội, không cháy)
    // 1 - 2 ngày: chuỗi thấp (chưa cháy đỏ, chỉ hổ phách nhẹ nhàng)
    // 3 - 6 ngày: đang bén lửa (cam ấm, nhịp đập nhẹ)
    // >= 7 ngày: chuỗi cao cháy rực (cam đỏ + tỏa sáng)
    final bool hasStreak = currentStreak > 0;
    final bool isWarmStreak = currentStreak >= 3;
    final bool isHighStreak = currentStreak >= 7;

    final List<Color> cardGradientColors;
    final Color borderColor;
    final Color? shadowColor;
    final List<Color> circleGradientColors;
    final Color? circleGlowColor;
    final Color iconColor;
    final Color countTextColor;
    final Color badgeBgColor;
    final Color badgeTextColor;
    final String badgeText;

    if (!hasStreak) {
      cardGradientColors = isDark
          ? [const Color(0xFF1E293B), const Color(0xFF0F172A)]
          : [const Color(0xFFF8FAFC), const Color(0xFFF1F5F9)];
      borderColor =
          isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1);
      shadowColor = null;
      circleGradientColors = isDark
          ? [const Color(0xFF475569), const Color(0xFF334155)]
          : [const Color(0xFFCBD5E1), const Color(0xFF94A3B8)];
      circleGlowColor = null;
      iconColor = isDark ? const Color(0xFF94A3B8) : Colors.white;
      countTextColor =
          isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);
      badgeBgColor =
          (isDark ? const Color(0xFF475569) : const Color(0xFF94A3B8))
              .withValues(alpha: 0.18);
      badgeTextColor =
          isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
      badgeText = 'Chưa thắp lửa';
    } else if (!isWarmStreak) {
      cardGradientColors = isDark
          ? [const Color(0xFF1E293B), const Color(0xFF292524)]
          : [const Color(0xFFFFFBEB), const Color(0xFFFEF3C7)];
      borderColor = const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.35 : 0.3);
      shadowColor = const Color(0xFFF59E0B).withValues(alpha: isDark ? 0.12 : 0.08);
      circleGradientColors = const [Color(0xFFFBBF24), Color(0xFFD97706)];
      circleGlowColor = const Color(0xFFF59E0B).withValues(alpha: 0.22);
      iconColor = Colors.white;
      countTextColor =
          isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);
      badgeBgColor = const Color(0xFFF59E0B).withValues(alpha: 0.15);
      badgeTextColor =
          isDark ? const Color(0xFFFDE68A) : const Color(0xFFB45309);
      badgeText = 'Khởi động 🌱';
    } else if (!isHighStreak) {
      cardGradientColors = isDark
          ? [const Color(0xFF1E293B), const Color(0xFF2D1E14)]
          : [const Color(0xFFFFF7ED), const Color(0xFFFFEDD5)];
      borderColor = const Color(0xFFF97316).withValues(alpha: isDark ? 0.38 : 0.3);
      shadowColor = const Color(0xFFF97316).withValues(alpha: isDark ? 0.16 : 0.1);
      circleGradientColors = const [Color(0xFFFB923C), Color(0xFFEA580C)];
      circleGlowColor = const Color(0xFFF97316).withValues(alpha: 0.32);
      iconColor = Colors.white;
      countTextColor =
          isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);
      badgeBgColor = const Color(0xFFF97316).withValues(alpha: 0.15);
      badgeTextColor =
          isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);
      badgeText = 'Đang duy trì';
    } else {
      cardGradientColors = isDark
          ? [const Color(0xFF1E293B), const Color(0xFF332014)]
          : [const Color(0xFFFFF7ED), const Color(0xFFFFEDD5)];
      borderColor = const Color(0xFFEA580C).withValues(alpha: isDark ? 0.45 : 0.35);
      shadowColor = const Color(0xFFEA580C).withValues(alpha: isDark ? 0.22 : 0.14);
      circleGradientColors = const [Color(0xFFF97316), Color(0xFFDC2626)];
      circleGlowColor = const Color(0xFFEA580C).withValues(alpha: 0.45);
      iconColor = Colors.white;
      countTextColor =
          isDark ? const Color(0xFFFB923C) : const Color(0xFFC2410C);
      badgeBgColor = const Color(0xFFEA580C).withValues(alpha: 0.15);
      badgeTextColor =
          isDark ? const Color(0xFFFDBA74) : const Color(0xFFC2410C);
      badgeText = 'Streak 🔥';
    }

    final flameCircle = Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: circleGradientColors,
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        boxShadow: circleGlowColor == null
            ? null
            : [
                BoxShadow(
                  color: circleGlowColor,
                  blurRadius: isHighStreak ? 14 : 8,
                  spreadRadius: isHighStreak ? 2 : 0,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Center(
        child: Icon(
          Icons.local_fire_department_rounded,
          color: iconColor,
          size: 36,
        ),
      ),
    );

    final String subtitleText;
    if (isCompleted) {
      subtitleText = 'Đã thắp sáng chuỗi học hôm nay! Tuyệt vời!';
    } else if (!hasStreak && discipline.todayMinutesLearned == 0) {
      subtitleText =
          'Học ${discipline.dailyGoalMinutes} phút hôm nay để bắt đầu chuỗi!';
    } else {
      subtitleText =
          'Học thêm ${discipline.remainingMinutesToday} phút để duy trì chuỗi!';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: cardGradientColors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: borderColor,
          width: 1.5,
        ),
        boxShadow: shadowColor == null
            ? null
            : [
                BoxShadow(
                  color: shadowColor,
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Chỉ rung/cháy khi chuỗi đủ cao (>= 3 ngày); chuỗi 0/thấp giữ tĩnh
              isWarmStreak
                  ? ScaleTransition(scale: _scaleAnimation, child: flameCircle)
                  : flameCircle,
              const SizedBox(width: 16),

              // Thông tin số ngày Streak hiện tại
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '$currentStreak Ngày',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w900,
                            letterSpacing: -0.5,
                            color: countTextColor,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBgColor,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: badgeTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitleText,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF475569),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Thanh phân cách nhỏ
          Divider(
            color: borderColor.withValues(alpha: 0.6),
            thickness: 1,
            height: 1,
          ),
          const SizedBox(height: 12),

          // Kỷ lục cá nhân và thống kê phụ
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.emoji_events_rounded,
                    size: 18,
                    color: isDark
                        ? const Color(0xFFFBBF24)
                        : const Color(0xFFD97706),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Kỷ lục chuỗi: $longestStreak ngày',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? const Color(0xFF10B981).withValues(alpha: 0.15)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isCompleted
                            ? Icons.check_circle_rounded
                            : Icons.hourglass_top_rounded,
                        size: 16,
                        color: isCompleted
                            ? const Color(0xFF10B981)
                            : (isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B)),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        isCompleted ? 'Hoàn thành hôm nay' : 'Đang rèn luyện',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isCompleted
                              ? const Color(0xFF10B981)
                              : (isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
