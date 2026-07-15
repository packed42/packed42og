import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class UserManagementPage extends StatefulWidget {
  const UserManagementPage({super.key});

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> {
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('User Management')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search users...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) => setState(() => _searchQuery = value),
            ),
          ),
          Expanded(child: _buildUsersList()),
        ],
      ),
    );
  }

  Widget _buildUsersList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance.collection('users').snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text('No users found'));
        }

        final users = snapshot.data!.docs.where((doc) {
          if (_searchQuery.isEmpty) return true;

          final user = doc.data() as Map<String, dynamic>;
          final email = user['email']?.toString().toLowerCase() ?? '';
          final username = user['username']?.toString().toLowerCase() ?? '';
          final query = _searchQuery.toLowerCase();

          return email.contains(query) || username.contains(query);
        }).toList();

        return ListView.builder(
          itemCount: users.length,
          itemBuilder: (context, index) {
            final user = users[index].data() as Map<String, dynamic>;
            final userId = users[index].id;
            return _UserCard(user: user, userId: userId);
          },
        );
      },
    );
  }
}

class _UserCard extends StatelessWidget {
  final Map<String, dynamic> user;
  final String userId;

  const _UserCard({required this.user, required this.userId});

  @override
  Widget build(BuildContext context) {
    final isAdmin = user['isAdmin'] == true;
    final isMember = user['isMember'] == true;

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isAdmin ? Colors.green : Colors.grey,
          child: Icon(
            isAdmin ? Icons.admin_panel_settings : Icons.person,
            color: Colors.white,
          ),
        ),
        title: Text(user['username'] ?? 'Unknown User'),
        subtitle: Text(user['email'] ?? 'No email'),
        trailing: Wrap(
          spacing: 4,
          children: [
            if (isAdmin)
              const Chip(label: Text('ADMIN', style: TextStyle(fontSize: 10))),
            if (isMember)
              const Chip(label: Text('MEMBER', style: TextStyle(fontSize: 10))),
          ],
        ),
        onTap: () => _showRoleDialog(context, user, userId),
      ),
    );
  }

  void _showRoleDialog(
    BuildContext context,
    Map<String, dynamic> user,
    String userId,
  ) {
    bool isAdmin = user['isAdmin'] ?? false;
    bool isMember = user['isMember'] ?? false;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Manage Roles'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: const Text('Admin'),
                value: isAdmin,
                onChanged: (value) => setState(() => isAdmin = value),
              ),
              SwitchListTile(
                title: const Text('Member'),
                value: isMember,
                onChanged: (value) => setState(() => isMember = value),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => _updateRoles(context, userId, isAdmin, isMember),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _updateRoles(
    BuildContext context,
    String userId,
    bool isAdmin,
    bool isMember,
  ) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(userId).update({
        'isAdmin': isAdmin,
        'isMember': isMember,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // ignore: use_build_context_synchronously
      Navigator.pop(context);
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Roles updated successfully')),
      );
    } catch (e) {
      // ignore: use_build_context_synchronously
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error updating roles: $e')));
    }
  }
}
