import 'package:flutter/material.dart';
import 'logic.dart';
import 'theme.dart';

class CategoryBadge extends StatelessWidget {
  const CategoryBadge(this.category, {super.key, this.size = 46});
  final String category;
  final double size;

  @override
  Widget build(BuildContext context) {
    final style = categoryStyle[category] ?? categoryStyle['Other']!;
    final dark = context.isDark;
    final fg = dark ? Color.lerp(style.fg, Colors.white, 0.35)! : style.fg;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: dark ? style.fg.withAlpha(60) : style.bg,
        borderRadius: BorderRadius.circular(size * 0.36),
      ),
      child: Icon(style.icon, color: fg, size: size * 0.5),
    );
  }
}

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.icon, this.color});
  final String text;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? context.cs.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
          color: c.withAlpha(34), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: c),
            const SizedBox(width: 4),
          ],
          Text(text,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c)),
        ],
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.icon});
  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: context.cs.primary),
              const SizedBox(width: 8),
            ],
            Text(text,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.message, {super.key, this.icon = Icons.eco_rounded});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                  color: context.cs.secondaryContainer, shape: BoxShape.circle),
              child: Icon(icon, size: 34, color: context.cs.secondary),
            ),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(color: context.cs.onSurfaceVariant)),
          ],
        ),
      );
}

class ActionTile extends StatelessWidget {
  const ActionTile(
      {super.key, required this.icon, required this.label, required this.onTap, this.sage = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool sage;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final bg = sage ? cs.secondaryContainer : cs.primaryContainer;
    final fg = sage ? cs.onSecondaryContainer : cs.onPrimaryContainer;
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Icon(icon, size: 28, color: fg),
              const SizedBox(height: 6),
              Text(label,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.w800, color: fg, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}

class BloomCard extends StatelessWidget {
  const BloomCard({super.key, required this.done, required this.pending});
  final int done;
  final int pending;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final total = done + pending;
    final progress = total == 0 ? 0.0 : done / total;
    final icon = total == 0
        ? Icons.spa_rounded
        : progress >= 1
            ? Icons.local_florist_rounded
            : progress >= 0.5
                ? Icons.local_florist_outlined
                : progress > 0
                    ? Icons.grass_rounded
                    : Icons.eco_rounded;
    final headline = total == 0 ? 'A day to breathe' : '${(progress * 100).round()}% bloomed';
    final supporting = total == 0
        ? 'No planned items today · rest is allowed'
        : '$done completed today  ·  $pending to go';
    final ink = cs.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: LinearGradient(
            colors: [cs.primaryContainer, cs.secondaryContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(headline,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: ink)),
                const SizedBox(height: 4),
                Text(supporting, style: TextStyle(color: ink)),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 12,
                      color: cs.primary,
                      backgroundColor: cs.surfaceContainerLowest.withAlpha(190)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Container(
            width: 74,
            height: 74,
            decoration: BoxDecoration(
                color: cs.surfaceContainerLowest.withAlpha(190), shape: BoxShape.circle),
            child: Icon(icon, size: 38, color: cs.primary),
          ),
        ],
      ),
    );
  }
}

class ActivityCard extends StatelessWidget {
  const ActivityCard(this.activity,
      {super.key,
      this.onTap,
      this.status = 'Upcoming',
      this.onDone,
      this.isDone = false,
      this.onReschedule});
  final Activity activity;
  final VoidCallback? onTap;
  final String status;
  final VoidCallback? onDone;
  final bool isDone;
  final VoidCallback? onReschedule;

  Color _statusColor(BuildContext context) {
    final cs = context.cs;
    switch (status) {
      case 'Done':
        return cs.secondary;
      case 'Happening now':
        return cs.primary;
      case 'Missed':
        return cs.onSurfaceVariant;
      default:
        return cs.onSurfaceVariant;
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final a = activity;
    final statusColor = _statusColor(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CategoryBadge(a.category),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(a.title,
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text(a.timeRange,
                            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (a.taskId != null)
                    Checkbox(
                      value: isDone,
                      shape: const CircleBorder(),
                      onChanged: onDone == null ? null : (_) => onDone!(),
                    ),
                  Tag(status, icon: status == 'Done'
                      ? Icons.check_circle_rounded
                          : status == 'Missed'
                              ? Icons.event_busy_rounded
                              : status == 'Happening now'
                                  ? Icons.play_circle_rounded
                                  : Icons.schedule_rounded,
                      color: statusColor),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (a.fixed)
                    Tag('Fixed', icon: Icons.lock_rounded, color: cs.primary)
                  else
                    Tag('Flexible', icon: Icons.swap_horiz_rounded, color: cs.secondary),
                  if (a.repeat == 'daily')
                    Tag('Daily', icon: Icons.repeat_rounded, color: cs.onSurfaceVariant),
                  if (a.repeat == 'weekly')
                    Tag('Weekly', icon: Icons.repeat_rounded, color: cs.onSurfaceVariant),
                  if (a.changed)
                    Tag('Adjusted today', icon: Icons.tune_rounded, color: cs.secondary),
                  if (a.taskId != null)
                    Tag('Linked task', icon: Icons.link_rounded, color: cs.secondary),
                ],
              ),
              if (onDone != null || onReschedule != null) ...[
                const SizedBox(height: 5),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    if (onDone != null && a.taskId == null)
                      OutlinedButton.icon(
                        onPressed: onDone,
                        icon: const Icon(Icons.check_circle_outline_rounded),
                        label: const Text('Mark done'),
                      ),
                    if (onReschedule != null)
                      TextButton.icon(
                        onPressed: onReschedule,
                        icon: const Icon(Icons.event_repeat_rounded),
                        label: const Text('Reschedule'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
