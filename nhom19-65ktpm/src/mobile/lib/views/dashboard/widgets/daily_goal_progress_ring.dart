import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../providers/discipline_provider.dart';

/// Widget Vòng tròn tiến độ mục tiêu ngày (Daily Goal Progress Ring)
/// Trực quan hóa số phút học hôm nay (ví dụ: hoàn thành 25/30 phút học)
/// Cập nhật hoạt họa mượt mà khi người dùng hoàn thành phiên học
class DailyGoalProgressRing extends StatelessWidget {
  const DailyGoalProgressRing({super.key});

  Future<void> _showEditGoalDialog(
    BuildContext context,
    DisciplineProvider discipline,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final updatedMinutes = await showDialog<int>(
      context: context,
      builder: (_) => _EditDailyGoalDialog(
        initialMinutes: discipline.dailyGoalMinutes,
      ),
    );
    if (updatedMinutes == null) return;
    discipline.setDailyGoalMinutes(updatedMinutes);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Đã cập nhật mục tiêu học mỗi ngày: $updatedMinutes phút',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final discipline = Provider.of<DisciplineProvider>(context);

    final todayMinutes = discipline.todayMinutesLearned;
    final goalMinutes = discipline.dailyGoalMinutes;
    final progressRate = discipline.todayProgressRate;
    final percent = discipline.todayProgressPercent;
    final isCompleted = discipline.isTodayGoalCompleted;

    // Màu sắc tiến độ: Nếu đã hoàn thành chuyển sang xanh lục (Emerald),
    // nếu chưa thì chuyển từ Indigo sang Orange
    final progressColor = isCompleted
        ? const Color(0xFF10B981)
        : (progressRate >= 0.75
            ? const Color(0xFF4F46E5)
            : const Color(0xFF6366F1));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Tiêu đề phân hệ mục tiêu ngày
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.track_changes_rounded,
                        size: 20,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Mục tiêu học hôm nay',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () => _showEditGoalDialog(context, discipline),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isCompleted
                        ? const Color(0xFF10B981).withValues(alpha: 0.15)
                        : const Color(0xFF4F46E5).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isCompleted
                        ? 'Hoàn thành 🎉'
                        : '$todayMinutes / $goalMinutes phút',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isCompleted
                          ? const Color(0xFF10B981)
                          : (isDark
                              ? const Color(0xFF818CF8)
                              : const Color(0xFF4F46E5)),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Đổi mục tiêu học mỗi ngày',
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.edit_rounded,
                  size: 18,
                  color: isDark
                      ? const Color(0xFF94A3B8)
                      : const Color(0xFF64748B),
                ),
                onPressed: () => _showEditGoalDialog(context, discipline),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Vòng tròn tiến độ (Daily Goal Progress Ring) có Animation
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: progressRate),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (context, animatedProgress, child) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  // Vòng tròn ngoài phát sáng nhẹ khi đạt mục tiêu
                  if (isCompleted)
                    Container(
                      width: 170,
                      height: 170,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF10B981).withValues(alpha: 0.2),
                            blurRadius: 32,
                            spreadRadius: 4,
                          ),
                        ],
                      ),
                    ),

                  // Vòng tròn tiến độ Custom vẽ tròn với nét bo góc Material 3
                  SizedBox(
                    width: 160,
                    height: 160,
                    child: CircularProgressIndicator(
                      value: animatedProgress,
                      strokeWidth: 14,
                      strokeCap: StrokeCap.round,
                      backgroundColor: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFEEF2F6),
                      valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                    ),
                  ),

                  // Nội dung trung tâm vòng tròn: Phần trăm & Số phút học
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$percent',
                            style: TextStyle(
                              fontSize: 38,
                              fontWeight: FontWeight.w900,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                              letterSpacing: -1,
                            ),
                          ),
                          Text(
                            '%',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: progressColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$todayMinutes / $goalMinutes phút',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                      if (isCompleted) ...[
                        const SizedBox(height: 4),
                        const Icon(
                          Icons.check_circle_rounded,
                          color: Color(0xFF10B981),
                          size: 18,
                        ),
                      ],
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),

          // Trạng thái khích lệ & chi tiết
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                  : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155).withValues(alpha: 0.5)
                    : const Color(0xFFE2E8F0),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  isCompleted
                      ? Icons.verified_rounded
                      : Icons.lightbulb_outline_rounded,
                  color: isCompleted
                      ? const Color(0xFF10B981)
                      : const Color(0xFFF59E0B),
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isCompleted
                        ? 'Xuất sắc! Bạn đã vượt chỉ tiêu học tập hôm nay!'
                        : 'Chỉ còn ${discipline.remainingMinutesToday} phút để thắp sáng mục tiêu!',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EditDailyGoalDialog extends StatefulWidget {
  const _EditDailyGoalDialog({required this.initialMinutes});

  final int initialMinutes;

  @override
  State<_EditDailyGoalDialog> createState() => _EditDailyGoalDialogState();
}

class _EditDailyGoalDialogState extends State<_EditDailyGoalDialog> {
  static const List<int> _presets = [15, 30, 45, 60, 90, 120];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;
  late int _selectedMinutes;

  @override
  void initState() {
    super.initState();
    _selectedMinutes = widget.initialMinutes;
    _controller = TextEditingController(text: '${widget.initialMinutes}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Mục tiêu học mỗi ngày'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Chọn nhanh hoặc nhập số phút mục tiêu mỗi ngày:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _presets.map((preset) {
                  return ChoiceChip(
                    label: Text('$preset phút'),
                    selected: _selectedMinutes == preset,
                    onSelected: (_) {
                      setState(() {
                        _selectedMinutes = preset;
                        _controller.text = '$preset';
                      });
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _controller,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Số phút mỗi ngày',
                  suffixText: 'phút',
                  prefixIcon: Icon(Icons.timer_outlined),
                ),
                onChanged: (value) {
                  final parsed = int.tryParse(value.trim());
                  if (parsed != null) {
                    setState(() {
                      _selectedMinutes = parsed;
                    });
                  }
                },
                validator: (value) {
                  final parsed = int.tryParse(value?.trim() ?? '');
                  if (parsed == null || parsed < 5 || parsed > 600) {
                    return 'Nhập số phút từ 5 đến 600';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () {
            if (!(_formKey.currentState?.validate() ?? false)) return;
            final parsed = int.parse(_controller.text.trim());
            Navigator.of(context).pop(parsed);
          },
          child: const Text('Lưu mục tiêu'),
        ),
      ],
    );
  }
}
