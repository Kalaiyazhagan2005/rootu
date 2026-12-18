import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import '../profile/services/platform_api_service.dart';
import '../profile/settings_screen.dart';

class NotificationsScreen extends StatefulWidget {
  final List<NotificationItem>? initialNotifications;
  final bool skipInitialFetch;

  const NotificationsScreen({
    super.key,
    this.initialNotifications,
    this.skipInitialFetch = false,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String _filter = 'All'; // All | Trips | Social
  List<NotificationItem> _items = [];
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialNotifications != null) {
      _items = List.of(widget.initialNotifications!);
    }
    if (!widget.skipInitialFetch) {
      _loadNotifications();
    }
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await PlatformApiService.listNotifications();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.success && res.data != null) {
        _items = res.data!;
      } else {
        _error = res.message;
      }
    });
  }

  List<NotificationItem> get _filteredItems {
    if (_filter == 'All') return _items;
    if (_filter == 'Trips') {
      return _items.where((n) => n.category.contains('TRIP') || n.category.contains('SAFE_RIDE')).toList();
    }
    return _items.where((n) => n.category.contains('FRIEND') || n.category.contains('DM') || n.category.contains('CHAT')).toList();
  }

  IconData _iconForCategory(String category) {
    if (category.contains('SAFE_RIDE')) return Icons.shield_outlined;
    if (category.contains('TRIP')) return Icons.groups_outlined;
    if (category.contains('CHAT') || category.contains('DM')) return Icons.chat_bubble_outline;
    return Icons.notifications_none_rounded;
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredItems;

    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          RootuMountainHeader(
            title: 'Notifications',
            trailing: IconButton(
              icon: const Icon(Icons.settings_outlined, color: AppTheme.primaryDark),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
            child: Row(
              children: ['All', 'Trips', 'Social'].map((tab) {
                final selected = _filter == tab;
                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: ChoiceChip(
                    label: Text(tab),
                    selected: selected,
                    selectedColor: AppTheme.primaryDark,
                    backgroundColor: AppTheme.mintSurface,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : AppTheme.primaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                    shape: const StadiumBorder(side: BorderSide(color: Colors.transparent)),
                    onSelected: (_) => setState(() => _filter = tab),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, style: const TextStyle(color: AppTheme.textSecondary)),
                            const SizedBox(height: 8),
                            ElevatedButton(onPressed: _loadNotifications, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : visible.isEmpty
                        ? const Center(
                            child: Text(
                              'No notifications yet.',
                              style: TextStyle(color: AppTheme.textSecondary, fontSize: 15),
                            ),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadNotifications,
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: visible.length,
                              separatorBuilder: (_, __) => const Divider(color: AppTheme.inputBorder, height: 18),
                              itemBuilder: (context, index) {
                                final item = visible[index];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: CircleAvatar(
                                    radius: 24,
                                    backgroundColor: AppTheme.mintSurface,
                                    child: Icon(_iconForCategory(item.category), color: AppTheme.primaryDark),
                                  ),
                                  title: Text(
                                    item.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                      fontSize: 15,
                                    ),
                                  ),
                                  subtitle: Text(
                                    item.body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _relativeTime(item.createdAt),
                                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                      ),
                                      if (item.isUnread) ...[
                                        const SizedBox(width: 6),
                                        const Icon(Icons.circle, size: 9, color: AppTheme.primaryGreen),
                                      ],
                                    ],
                                  ),
                                  onTap: () async {
                                    if (item.isUnread) {
                                      await PlatformApiService.markNotificationRead(item.id);
                                      if (!mounted) return;
                                      _loadNotifications();
                                    }
                                  },
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}

