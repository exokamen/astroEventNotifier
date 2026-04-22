import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../ephemeris/presentation/moon_phase_icon.dart';
import '../../settings/application/settings_provider.dart';
import '../../settings/domain/user_settings.dart';
import '../application/alerts_provider.dart';
import '../domain/alert_type.dart';
import '../domain/transient_alert.dart';

class AlertsScreen extends ConsumerWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alerts = ref.watch(alertsProvider);
    final unread = ref.watch(unreadAlertCountProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(
            Icons.visibility,
            color: ref.watch(settingsProvider.select((s) => s.themeMode)) ==
                    AppThemeMode.observatory
                ? Theme.of(context).colorScheme.primary
                : null,
          ),
          tooltip: 'Toggle observatory mode',
          onPressed: () {
            ref.read(settingsProvider.notifier).toggleObservatoryTheme();
          },
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MoonPhaseIcon(size: 22),
            const SizedBox(width: 8),
            Text(unread > 0 ? 'Alerts ($unread new)' : 'Alerts'),
          ],
        ),
        actions: [
          if (alerts.isNotEmpty)
            PopupMenuButton<String>(
              onSelected: (value) {
                switch (value) {
                  case 'read_all':
                    ref.read(alertsProvider.notifier).markAllRead();
                  case 'clear_all':
                    _confirmClear(context, ref);
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'read_all',
                  child: Text('Mark all as read'),
                ),
                const PopupMenuItem(
                  value: 'clear_all',
                  child: Text('Clear non-favorited'),
                ),
              ],
            ),
        ],
      ),
      body: alerts.isEmpty
          ? const _EmptyState()
          : ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: alerts.length,
              itemBuilder: (context, index) =>
                  _AlertCard(alert: alerts[index]),
            ),
    );
  }

  void _confirmClear(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear alerts?'),
        content: const Text('This will remove all non-favorited alerts. Favorites are kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              ref.read(alertsProvider.notifier).clearNonFavorited();
              Navigator.of(ctx).pop();
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.notifications_none,
              size: 64,
              color: Theme.of(context).colorScheme.primary.withAlpha(128),
            ),
            const SizedBox(height: 16),
            Text(
              'No alerts yet',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              'When transient events are detected\n'
              '(supernovae, GRBs, solar flares, etc.),\n'
              'alerts will appear here.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context)
                        .colorScheme
                        .onSurface
                        .withAlpha(179),
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AlertCard extends ConsumerWidget {
  final TransientAlert alert;

  const _AlertCard({required this.alert});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final useUtc = ref.watch(settingsProvider.select((s) => s.useUtc));
    final displayDt =
        useUtc ? alert.receivedAt : alert.receivedAt.toLocal();
    final eventDt = alert.eventTime != null
        ? (useUtc ? alert.eventTime! : alert.eventTime!.toLocal())
        : null;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: alert.read
          ? null
          : Theme.of(context).colorScheme.primaryContainer.withAlpha(40),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          ref.read(alertsProvider.notifier).markRead(alert.id);
          context.push('/alert-detail', extra: alert);
        },
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _alertTypeIcon(alert.alertType),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      alert.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight:
                                alert.read ? FontWeight.normal : FontWeight.bold,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alert.body,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _TypeChip(type: alert.alertType),
                        const Spacer(),
                        if (eventDt != null) ...[
                          Icon(Icons.access_time,
                              size: 12,
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withAlpha(153)),
                          const SizedBox(width: 3),
                          Text(
                            _formatTimestamp(eventDt),
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          _formatTime(displayDt),
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  // Favorite button
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      icon: Icon(
                        alert.favorited
                            ? Icons.favorite
                            : Icons.favorite_border,
                        size: 18,
                        color: alert.favorited
                            ? Colors.red
                            : Theme.of(context).colorScheme.onSurface,
                      ),
                      onPressed: () {
                        ref
                            .read(alertsProvider.notifier)
                            .toggleFavorite(alert.id);
                      },
                    ),
                  ),
                  if (!alert.read)
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primary,
                        shape: BoxShape.circle,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _alertTypeIcon(AlertType type) {
    final IconData icon;
    switch (type) {
      case AlertType.grb:
        icon = Icons.flash_on;
      case AlertType.gw:
        icon = Icons.waves;
      case AlertType.frb:
        icon = Icons.cell_tower;
      case AlertType.supernova:
        icon = Icons.auto_awesome;
      case AlertType.solarFlare:
        icon = Icons.wb_sunny;
      case AlertType.geomagnetic:
        icon = Icons.public;
      case AlertType.alerceSn:
        icon = Icons.auto_awesome;
      case AlertType.alerceNova:
        icon = Icons.new_releases;
    }
    return Icon(icon, size: 28, color: Colors.amber);
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return '${dt.month}/${dt.day}';
  }

  String _formatTimestamp(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '${dt.month}/${dt.day} $h:$m';
  }
}

class _TypeChip extends StatelessWidget {
  final AlertType type;

  const _TypeChip({required this.type});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        type.displayName,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}
