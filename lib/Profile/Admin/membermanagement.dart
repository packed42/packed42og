import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class MembersOnlyPage extends StatefulWidget {
  const MembersOnlyPage({super.key});

  @override
  State<MembersOnlyPage> createState() => _MembersOnlyPageState();
}

class _MembersOnlyPageState extends State<MembersOnlyPage> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Members Analytics')),
      body: _buildMembersList(),
    );
  }

  Widget _buildMembersList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('isMember', isEqualTo: true)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.people_outline, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('No members found'),
                Text(
                  'Users with membership will appear here',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          );
        }

        final members = snapshot.data!.docs;

        return ListView.builder(
          itemCount: members.length,
          itemBuilder: (context, index) {
            final member = members[index];
            final data = member.data() as Map<String, dynamic>;
            return _MemberCard(userId: member.id, userData: data);
          },
        );
      },
    );
  }
}

class _MemberCard extends StatelessWidget {
  final String userId;
  final Map<String, dynamic> userData;

  const _MemberCard({required this.userId, required this.userData});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: Colors.purple,
                  child: Icon(Icons.verified_user, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        userData['username'] ?? 'Unknown User',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        userData['email'] ?? 'No email',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                StreamBuilder<QuerySnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('orders')
                      .where('userId', isEqualTo: userId)
                      .snapshots(),
                  builder: (context, snapshot) {
                    final orderCount = snapshot.data?.docs.length ?? 0;
                    return Chip(
                      label: Text('$orderCount orders'),
                      backgroundColor: Colors.purple.shade100,
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildMemberStats(userId),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberStats(String userId) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('userId', isEqualTo: userId)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Text(
            'Loading orders...',
            style: TextStyle(fontSize: 12),
          );
        }

        final orders = snapshot.data!.docs;
        double totalSpent = 0;

        for (final order in orders) {
          final data = order.data() as Map<String, dynamic>;
          final totalPrice = data['totalPrice'] ?? 0;
          totalSpent += totalPrice is int
              ? totalPrice.toDouble()
              : (totalPrice as double? ?? 0.0);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Total Orders: ${orders.length}',
              style: const TextStyle(fontSize: 12),
            ),
            Text(
              'Total Spent: BND ${totalSpent.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 12),
            ),
            if (orders.isNotEmpty)
              Text(
                'Avg Order: BND ${(totalSpent / orders.length).toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 12),
              ),
          ],
        );
      },
    );
  }
}
