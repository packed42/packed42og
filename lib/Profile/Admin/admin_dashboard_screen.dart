import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:packed42/Profile/Admin/user_management_page.dart';
import 'delivery_admin_panel.dart';
import 'menumanager.dart';
import 'order_management_page.dart';
import 'membermanagement.dart';
import 'home_image_management.dart';
import 'events_challenges_admin.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _pendingOrdersCount = 0;
  int _totalOrdersCount = 0;
  int _menuItemsCount = 0;
  int _totalUsersCount = 0;
  int _membersCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    try {
      // Use batch loading for better performance
      final futures = await Future.wait([
        FirebaseFirestore.instance
            .collection('orders')
            .where('status', isEqualTo: 'pending')
            .get(),
        FirebaseFirestore.instance.collection('orders').get(),
        FirebaseFirestore.instance.collection('menu_items').get(),
        FirebaseFirestore.instance.collection('users').get(),
        FirebaseFirestore.instance
            .collection('users')
            .where('isMember', isEqualTo: true)
            .get(),
      ]);

      if (mounted) {
        setState(() {
          _pendingOrdersCount = futures[0].docs.length;
          _totalOrdersCount = futures[1].docs.length;
          _menuItemsCount = futures[2].docs.length;
          _totalUsersCount = futures[3].docs.length;
          _membersCount = futures[4].docs.length;
        });
      }
    } catch (e) {
      // Handle error silently or show snackbar
      debugPrint('Error loading dashboard data: $e');
    }
  }

  // Dashboard card definitions — builders are evaluated lazily on tap
  List<Map<String, dynamic>> get _dashboardCards => [
    {
      'icon': Icons.list_alt,
      'label': 'Orders',
      'description': 'Manage orders',
      'color': Colors.blue,
      'builder': (_) => const OrdersManagementPage(),
      'badgeKey': 'pendingOrders',
    },
    {
      'icon': Icons.event,
      'label': 'Events & Challenges',
      'description': 'Manage events and challenges',
      'color': Colors.teal,
      'builder': (_) => const EventsChallengesAdmin(),
    },
    {
      'icon': Icons.menu_book,
      'label': 'Menu',
      'description': 'Edit menu items',
      'color': Colors.deepPurple,
      'builder': (_) => const MenuManagementScreen(),
      'badgeKey': 'menuItems',
    },
    {
      'icon': Icons.delivery_dining,
      'label': 'Delivery',
      'description': 'Track deliveries',
      'color': Colors.green,
      'builder': (_) => const DeliveryAdminPanel(),
    },
    {
      'icon': Icons.admin_panel_settings,
      'label': 'Users',
      'description': 'Manage users',
      'color': Colors.orange,
      'builder': (_) => const UserManagementPage(),
      'badgeKey': 'totalUsers',
    },
    {
      'icon': Icons.people,
      'label': 'Members',
      'description': 'Member analytics',
      'color': Colors.purple,
      'builder': (_) => const MembersOnlyPage(),
      'badgeKey': 'members',
    },
    {
      'icon': Icons.photo_library,
      'label': 'Home Images',
      'description': 'Manage images',
      'color': Colors.pink,
      'builder': (_) => const HomeImageManagement(),
    },
  ];

  int _getStatCount(String key) {
    switch (key) {
      case 'pendingOrders':
        return _pendingOrdersCount;
      case 'menuItems':
        return _menuItemsCount;
      case 'totalUsers':
        return _totalUsersCount;
      case 'members':
        return _membersCount;
      case 'totalOrders':
        return _totalOrdersCount;
      default:
        return 0;
    }
  }

  int _getCardBadgeCount(Map<String, dynamic> card) {
    final badgeKey = card['badgeKey'];
    return badgeKey != null ? _getStatCount(badgeKey) : 0;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadDashboardData,
          ),
        ],
      ),
      body: ListView(
        children: [
          // Quick stats as simple row
          Container(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _SimpleStat(_pendingOrdersCount, 'Pending', Colors.orange),
                _SimpleStat(_menuItemsCount, 'Menu', Colors.purple),
                _SimpleStat(_totalUsersCount, 'Users', Colors.blue),
                _SimpleStat(_membersCount, 'Members', Colors.green),
              ],
            ),
          ),
          const Divider(),

          // Management list
          ..._dashboardCards.map((item) {
            final badgeCount = _getCardBadgeCount(item);

            return ListTile(
              leading: Icon(item['icon'], color: item['color']),
              title: Text(item['label']),
              subtitle: Text(item['description']),
              trailing: (item['badgeKey'] != null && badgeCount > 0)
                  ? Chip(
                      label: Text(badgeCount.toString()),
                      backgroundColor: item['color'],
                      labelStyle: const TextStyle(color: Colors.white),
                    )
                  : null,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: item['builder']),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _SimpleStat extends StatelessWidget {
  final int count;
  final String label;
  final Color color;

  const _SimpleStat(this.count, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          count.toString(),
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
      ],
    );
  }
}
