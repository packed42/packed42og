import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class DeliveryAdminPanel extends StatefulWidget {
  const DeliveryAdminPanel({super.key});

  @override
  State<DeliveryAdminPanel> createState() => _DeliveryAdminPanelState();
}

class _DeliveryAdminPanelState extends State<DeliveryAdminPanel> {
  String _filterStatus = 'out_for_delivery';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Delivery Management')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String>(
              initialValue: _filterStatus,
              items: const [
                DropdownMenuItem(
                  value: 'out_for_delivery',
                  child: Text('Out for Delivery'),
                ),
                DropdownMenuItem(value: 'preparing', child: Text('Preparing')),
                DropdownMenuItem(value: 'delivered', child: Text('Delivered')),
                DropdownMenuItem(value: 'all', child: Text('All Orders')),
              ],
              onChanged: (value) => setState(() => _filterStatus = value!),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _filterStatus == 'all'
                  ? FirebaseFirestore.instance.collection('orders').snapshots()
                  : FirebaseFirestore.instance
                        .collection('orders')
                        .where('status', isEqualTo: _filterStatus)
                        .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final orders = snapshot.data!.docs;
                return ListView.builder(
                  itemCount: orders.length,
                  itemBuilder: (context, index) {
                    final order = orders[index];
                    final data = order.data() as Map<String, dynamic>;
                    return _OrderCard(order: order, data: data);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  final QueryDocumentSnapshot order;
  final Map<String, dynamic> data;

  const _OrderCard({required this.order, required this.data});

  @override
  Widget build(BuildContext context) {
    final status = data['status'] ?? 'pending';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        leading: Icon(_getStatusIcon(status), color: _getStatusColor(status)),
        title: Text('Order #${order.id.substring(0, 8)}'),
        subtitle: Text(
          '${data['items']?.length ?? 0} items • BND ${(data['totalPrice'] ?? 0).toStringAsFixed(2)}',
        ),
        trailing: status == 'out_for_delivery'
            ? ElevatedButton(
                onPressed: () =>
                    _markDelivered(context, order.id, data['userId']),
                child: const Text('Deliver'),
              )
            : null,
      ),
    );
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'out_for_delivery':
        return Icons.delivery_dining;
      case 'delivered':
        return Icons.verified;
      default:
        return Icons.access_time;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'out_for_delivery':
        return Colors.orange;
      case 'delivered':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  void _markDelivered(
    BuildContext context,
    String orderId,
    String userId,
  ) async {
    try {
      final batch = FirebaseFirestore.instance.batch();
      final orderRef = FirebaseFirestore.instance
          .collection('orders')
          .doc(orderId);
      final userOrderRef = FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .collection('orders')
          .doc(orderId);

      batch.update(orderRef, {
        'status': 'delivered',
        'deliveryTimestamp': FieldValue.serverTimestamp(),
      });
      batch.update(userOrderRef, {
        'status': 'delivered',
        'deliveryTimestamp': FieldValue.serverTimestamp(),
      });

      await batch.commit();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Delivery confirmed!')));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }
}
