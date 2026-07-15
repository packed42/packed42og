import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';

class OrdersManagementPage extends StatefulWidget {
  const OrdersManagementPage({super.key});

  @override
  State<OrdersManagementPage> createState() => _OrdersManagementPageState();
}

class _OrdersManagementPageState extends State<OrdersManagementPage> {
  String _filterStatus = 'all';
  final Set<String> _expandedOrders = {};

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Order Management')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: DropdownButtonFormField<String>(
              initialValue: _filterStatus,
              items: const [
                DropdownMenuItem(value: 'all', child: Text('All Orders')),
                DropdownMenuItem(value: 'pending', child: Text('Pending')),
                DropdownMenuItem(value: 'confirmed', child: Text('Confirmed')),
                DropdownMenuItem(value: 'preparing', child: Text('Preparing')),
                DropdownMenuItem(
                  value: 'out_for_delivery',
                  child: Text('Out for Delivery'),
                ),
                DropdownMenuItem(value: 'delivered', child: Text('Delivered')),
                DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
              ],
              onChanged: (value) => setState(() => _filterStatus = value!),
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _filterStatus == 'all'
                  ? FirebaseFirestore.instance
                        .collection('orders')
                        .orderBy('createdAt', descending: true)
                        .snapshots()
                  : FirebaseFirestore.instance
                        .collection('orders')
                        .where('status', isEqualTo: _filterStatus)
                        .orderBy('createdAt', descending: true)
                        .snapshots(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final orders = snapshot.data!.docs;
                if (orders.isEmpty) {
                  return const Center(child: Text('No orders found'));
                }

                return ListView.builder(
                  itemCount: orders.length,
                  itemBuilder: (context, index) {
                    final order = orders[index];
                    final data = order.data() as Map<String, dynamic>;
                    return OrderItem(
                      order: order,
                      data: data,
                      isExpanded: _expandedOrders.contains(order.id),
                      onTap: () => setState(() {
                        if (_expandedOrders.contains(order.id)) {
                          _expandedOrders.remove(order.id);
                        } else {
                          _expandedOrders.add(order.id);
                        }
                      }),
                    );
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

class OrderItem extends StatefulWidget {
  final QueryDocumentSnapshot order;
  final Map<String, dynamic> data;
  final bool isExpanded;
  final VoidCallback onTap;

  const OrderItem({
    super.key,
    required this.order,
    required this.data,
    required this.isExpanded,
    required this.onTap,
  });

  @override
  State<OrderItem> createState() => _OrderItemState();
}

class _OrderItemState extends State<OrderItem> {
  @override
  Widget build(BuildContext context) {
    final status = widget.data['status'] ?? 'pending';
    final timestamp = widget.data['createdAt'] as Timestamp?;
    final date = timestamp != null
        ? DateFormat('MMM dd, yyyy - HH:mm').format(timestamp.toDate())
        : 'Unknown date';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        children: [
          // Header - Always visible
          ListTile(
            leading: Icon(
              _getStatusIcon(status),
              color: _getStatusColor(status),
            ),
            title: Text('Order #${widget.order.id.substring(0, 8)}'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.data['items']?.length ?? 0} items • BND ${(widget.data['totalPrice'] ?? 0).toStringAsFixed(2)}',
                ),
                Text(
                  date,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_buildActionButton(
                      status,
                      widget.order.id,
                      widget.data['userId'],
                    ) !=
                    null)
                  _buildActionButton(
                    status,
                    widget.order.id,
                    widget.data['userId'],
                  )!,
                const SizedBox(width: 8),
                Icon(
                  widget.isExpanded ? Icons.expand_less : Icons.expand_more,
                  color: Colors.grey,
                ),
              ],
            ),
            onTap: widget.onTap,
          ),

          // Expandable details
          if (widget.isExpanded) _buildOrderDetails(),
        ],
      ),
    );
  }

  Widget _buildOrderDetails() {
    final items = widget.data['items'] as List<dynamic>? ?? [];
    final userInfo = widget.data['userInfo'] as Map<String, dynamic>? ?? {};
    final deliveryInfo =
        widget.data['deliveryInfo'] as Map<String, dynamic>? ?? {};
    final specialInstructions = widget.data['specialInstructions'] as String?;
    final paymentMethod = widget.data['paymentMethod'] as String? ?? 'Unknown';

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Customer Information
          _buildDetailSection(
            title: 'CUSTOMER INFORMATION',
            children: [
              _buildDetailRow('Name', userInfo['name'] ?? 'Not provided'),
              _buildDetailRow('Email', userInfo['email'] ?? 'Not provided'),
              _buildDetailRow('Phone', userInfo['phone'] ?? 'Not provided'),
            ],
          ),

          const SizedBox(height: 16),

          // Delivery Information
          _buildDetailSection(
            title: 'DELIVERY INFORMATION',
            children: [
              _buildDetailRow(
                'Address',
                deliveryInfo['address'] ?? 'Not provided',
              ),
              _buildDetailRow('Area', deliveryInfo['area'] ?? 'Not provided'),
              _buildDetailRow(
                'Instructions',
                deliveryInfo['instructions'] ?? 'None',
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Order Items
          _buildDetailSection(
            title: 'ORDER ITEMS (${items.length})',
            children: [
              ...items.asMap().entries.map((entry) {
                final index = entry.key;
                final item = entry.value as Map<String, dynamic>;
                return _buildOrderItemRow(index + 1, item);
              }),
              const SizedBox(height: 8),
              _buildDetailRow(
                'Subtotal',
                'BND ${(widget.data['subtotal'] ?? 0).toStringAsFixed(2)}',
              ),
              _buildDetailRow(
                'Delivery Fee',
                'BND ${(widget.data['deliveryFee'] ?? 0).toStringAsFixed(2)}',
              ),
              _buildDetailRow(
                'Total',
                'BND ${(widget.data['totalPrice'] ?? 0).toStringAsFixed(2)}',
                isBold: true,
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Order Details
          _buildDetailSection(
            title: 'ORDER DETAILS',
            children: [
              _buildDetailRow('Payment Method', paymentMethod.toUpperCase()),
              _buildDetailRow(
                'Special Instructions',
                specialInstructions ?? 'None',
              ),
              _buildStatusTimeline(widget.data),
            ],
          ),

          const SizedBox(height: 8),

          // Quick Actions
          _buildQuickActions(),
        ],
      ),
    );
  }

  Widget _buildDetailSection({
    required String title,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: Colors.grey,
          ),
        ),
        const SizedBox(height: 8),
        ...children,
      ],
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              '$label:',
              style: TextStyle(
                fontSize: 12,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOrderItemRow(int number, Map<String, dynamic> item) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(
            '$number.',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              item['title'] ?? 'Unknown Item',
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Text(
            'x${item['quantity'] ?? 1}',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(width: 8),
          Text(
            'BND ${((item['price'] ?? 0) * (item['quantity'] ?? 1)).toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTimeline(Map<String, dynamic> data) {
    final status = data['status'] ?? 'pending';
    final statusHistory = data['statusHistory'] as Map<String, dynamic>? ?? {};

    final statuses = [
      'pending',
      'confirmed',
      'preparing',
      'out_for_delivery',
      'delivered',
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Status Timeline:',
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        ...statuses.map((statusKey) {
          final isCompleted =
              statuses.indexOf(statusKey) <= statuses.indexOf(status);
          final timestamp = statusHistory[statusKey] as Timestamp?;
          final time = timestamp != null
              ? DateFormat('MMM dd, HH:mm').format(timestamp.toDate())
              : 'Pending';

          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Icon(
                  isCompleted
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked,
                  size: 12,
                  color: isCompleted ? Colors.green : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  '${statusKey.replaceAll('_', ' ').toUpperCase()}: $time',
                  style: TextStyle(
                    fontSize: 10,
                    color: isCompleted ? Colors.green : Colors.grey,
                    fontWeight: isCompleted
                        ? FontWeight.bold
                        : FontWeight.normal,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildQuickActions() {
    final status = widget.data['status'] ?? 'pending';

    return Row(
      children: [
        if (status == 'pending') ...[
          _buildQuickActionButton(
            'Confirm',
            Colors.blue,
            () => _updateStatus('confirmed'),
          ),
          const SizedBox(width: 8),
          _buildQuickActionButton(
            'Cancel',
            Colors.red,
            () => _updateStatus('cancelled'),
          ),
        ],
        if (status == 'confirmed') ...[
          _buildQuickActionButton(
            'Start Preparing',
            Colors.orange,
            () => _updateStatus('preparing'),
          ),
        ],
        if (status == 'preparing') ...[
          _buildQuickActionButton(
            'Out for Delivery',
            Colors.purple,
            () => _updateStatus('out_for_delivery'),
          ),
        ],
        if (status == 'out_for_delivery') ...[
          _buildQuickActionButton(
            'Mark Delivered',
            Colors.green,
            () => _updateStatus('delivered'),
          ),
        ],
      ],
    );
  }

  Widget _buildQuickActionButton(
    String text,
    Color color,
    VoidCallback onPressed,
  ) {
    return ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 12, color: Colors.white),
      ),
    );
  }

  Widget? _buildActionButton(String status, String orderId, String userId) {
    return null; // Moved to quick actions in expanded view
  }

  void _updateStatus(String newStatus) async {
    try {
      final statusHistory = {
        ...widget.data['statusHistory'] as Map<String, dynamic>? ?? {},
        newStatus: FieldValue.serverTimestamp(),
      };

      await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.order.id)
          .update({
            'status': newStatus,
            'updatedAt': FieldValue.serverTimestamp(),
            'statusHistory': statusHistory,
          });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Order status updated to $newStatus')),
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status) {
      case 'pending':
        return Icons.access_time;
      case 'confirmed':
        return Icons.check_circle;
      case 'preparing':
        return Icons.restaurant;
      case 'out_for_delivery':
        return Icons.delivery_dining;
      case 'delivered':
        return Icons.verified;
      case 'cancelled':
        return Icons.cancel;
      default:
        return Icons.question_mark;
    }
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
        return Colors.orange;
      case 'confirmed':
        return Colors.blue;
      case 'preparing':
        return Colors.purple;
      case 'out_for_delivery':
        return Colors.deepPurple;
      case 'delivered':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }
}
