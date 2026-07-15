import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
// Import the scaling utilityimport 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import 'cart_models.dart';
import '../Menu/menubook.dart';

class AddItemsScreen extends StatefulWidget {
  final List<MenuItem> items;
  final DateTime initialDate;
  final String initialTime;
  final String initialLocation;

  const AddItemsScreen({
    super.key,
    required this.items,
    required this.initialDate,
    required this.initialTime,
    required this.initialLocation,
  });

  @override
  _AddItemsScreenState createState() => _AddItemsScreenState();
}

class _AddItemsScreenState extends State<AddItemsScreen>
    with SingleTickerProviderStateMixin {
  bool _isCartExpanded = false;
  late AnimationController _animationController;
  late Animation<double> _heightAnimation;
  late Animation<double> _opacityAnimation;
  final Set<String> _expandedCategories = {
    'Meals',
    'Sides',
    'Beverages',
    'Desserts',
  };
  final TextEditingController _descriptionController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _heightAnimation = Tween<double>(begin: 60, end: 400).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeInOut),
    );
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
  }

  @override
  void dispose() {
    if (mounted) {
      _animationController.dispose();
    }
    _descriptionController.dispose();
    super.dispose();
  }

  void _toggleCart() {
    setState(() {
      _isCartExpanded = !_isCartExpanded;
      if (_isCartExpanded) {
        _animationController.forward();
      } else {
        _animationController.reverse();
      }
    });
  }

  void _toggleCategory(String category) {
    setState(() {
      if (_expandedCategories.contains(category)) {
        _expandedCategories.remove(category);
      } else {
        _expandedCategories.add(category);
      }
    });
  }

  Future<String?> _uploadImageToFirebase(XFile image, String itemId) async {
    try {
      final storageRef = FirebaseStorage.instance.ref().child(
        'menu_items/$itemId/image.jpg',
      );
      await storageRef.putFile(File(image.path));
      return await storageRef.getDownloadURL();
    } catch (e) {
      print('Error uploading image: $e');
      return null;
    }
  }

  Future<void> _changeMenuItemImage(MenuItem item) async {
    final picker = ImagePicker();
    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
    if (image != null) {
      final imageUrl = await _uploadImageToFirebase(image, item.title);
      if (imageUrl != null) {
        await FirebaseFirestore.instance
            .collection('menu_items')
            .doc(item.title)
            .update({'imageUrl': imageUrl});
        // Refresh the items list to reflect the updated imageUrl
        setState(() {
          final index = widget.items.indexWhere((i) => i.title == item.title);
          if (index != -1) {
            // Create a new MenuItem instance with updated imageUrl
            widget.items[index] = MenuItem(
              title: item.title,
              price: item.price,
              calories: item.calories,
              protein: item.protein,
              carbs: item.carbs,
              fats: item.fats,
              category: item.category,
              icon: item.icon,
              imageUrl: imageUrl,
            );
          }
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Image updated successfully!'),
            backgroundColor: Colors.green,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to upload image.'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _updateMenuItemDescription(MenuItem item) async {
    final descriptionController = TextEditingController(
      text: item.description ?? '',
    );

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Edit Description for ${item.title}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: descriptionController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: 'Enter item description...',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Describe the ingredients, preparation method, or special features of this item.',
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.grey.shade600,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: GoogleFonts.poppins()),
          ),
          ElevatedButton(
            onPressed: () async {
              final newDescription = descriptionController.text.trim();
              try {
                await FirebaseFirestore.instance
                    .collection('menu_items')
                    .doc(item.title)
                    .update({'description': newDescription});

                // Update local item
                setState(() {
                  final index = widget.items.indexWhere(
                    (i) => i.title == item.title,
                  );
                  if (index != -1) {
                    widget.items[index] = MenuItem(
                      title: item.title,
                      price: item.price,
                      calories: item.calories,
                      protein: item.protein,
                      carbs: item.carbs,
                      fats: item.fats,
                      category: item.category,
                      icon: item.icon,
                      imageUrl: item.imageUrl,
                      description: newDescription,
                    );
                  }
                });

                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Description updated for ${item.title}!'),
                    backgroundColor: Colors.green,
                  ),
                );
              } catch (e) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Error updating description: $e'),
                    backgroundColor: Colors.red,
                  ),
                );
              }
            },
            child: Text('Save Description', style: GoogleFonts.poppins()),
          ),
        ],
      ),
    );
  }

  Future<void> _saveCartToFirestore(CartModel cart) async {
    if (cart.items.isEmpty) return;

    final userId = FirebaseAuth.instance.currentUser?.uid ?? "guest";
    final now = DateTime.now();
    final docId = "${userId}_${DateFormat('yyyyMMdd_HHmmss').format(now)}";

    final orderData = {
      "items": cart.items
          .map(
            (c) => {
              "title": c.item.title,
              "quantity": c.quantity,
              "price": c.item.price,
              "calories": c.item.calories,
              "protein": c.item.protein,
              "carbs": c.item.carbs,
              "fats": c.item.fats,
              "category": c.item.category,
              "imageUrl": c.item.imageUrl,
              "description": c.item.description,
            },
          )
          .toList(),
      "totalPrice": cart.totalPrice,
      "totalCalories": cart.totalCalories,
      "timestamp": FieldValue.serverTimestamp(),
      "scheduledDate": widget.initialDate.toIso8601String(),
      "scheduledTime": widget.initialTime,
      "scheduledLocation": widget.initialLocation,
      "isScheduled": true,
      "orderDescription": _descriptionController.text.trim(),
    };

    await FirebaseFirestore.instance
        .collection("users")
        .doc(userId)
        .collection("orders")
        .doc(docId)
        .set(orderData);

    cart.clearCart();
    _descriptionController.clear();
  }

  @override
  Widget build(BuildContext context) {
    final cart = Provider.of<CartModel>(context);
    final categoryOrder = ['Meals', 'Sides', 'Beverages', 'Desserts'];
    final groupedItems = <String, List<MenuItem>>{};
    for (var category in categoryOrder) {
      groupedItems[category] = widget.items
          .where((item) => item.category == category)
          .toList();
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Add Items to Order',
          style: GoogleFonts.poppins(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            color: Colors.black,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              if (cart.items.isNotEmpty) {
                await _saveCartToFirestore(cart);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Order saved successfully!'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
              Navigator.pop(context, cart.items);
              cart.clearCart();
            },
            child: Text(
              'Done',
              style: GoogleFonts.poppins(fontSize: 16, color: Colors.blue),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(
                top: 14.0,
                left: 20,
                right: 20,
                bottom: 80,
              ),
              child: ListView(
                children: [
                  // Order Description Section
                  if (cart.items.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.1),
                            blurRadius: 5,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.description,
                                color: Colors.blue.shade700,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Order Notes',
                                style: GoogleFonts.poppins(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            controller: _descriptionController,
                            maxLines: 3,
                            decoration: InputDecoration(
                              hintText:
                                  'Add special instructions, dietary requirements, or notes for this order...',
                              hintStyle: GoogleFonts.poppins(
                                fontSize: 14,
                                color: Colors.grey.shade500,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(
                                  color: Colors.grey.shade300,
                                ),
                              ),
                              contentPadding: const EdgeInsets.all(12),
                            ),
                            style: GoogleFonts.poppins(fontSize: 14),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Optional: This will be included with your order',
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              color: Colors.grey.shade500,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Menu Items Section
                  ...categoryOrder.map((category) {
                    if (groupedItems[category]!.isEmpty) {
                      return const SizedBox.shrink();
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () => _toggleCategory(category),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8.0),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  category,
                                  style: GoogleFonts.poppins(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                Icon(
                                  _expandedCategories.contains(category)
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                  color: Colors.black87,
                                ),
                              ],
                            ),
                          ),
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                          child: _expandedCategories.contains(category)
                              ? Column(
                                  children: groupedItems[category]!
                                      .asMap()
                                      .entries
                                      .map((entry) {
                                        final index = widget.items.indexOf(
                                          entry.value,
                                        );
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 8.0,
                                          ),
                                          child: _buildMenuItemCard(
                                            context: context,
                                            item: entry.value,
                                            index: index,
                                          ),
                                        );
                                      })
                                      .toList(),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),
            Positioned(
              bottom: 0,
              left: 20,
              right: 20,
              child: AnimatedBuilder(
                animation: _animationController,
                builder: (context, child) {
                  return GestureDetector(
                    onTap: _toggleCart,
                    child: Container(
                      height: _heightAnimation.value,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.grey.withOpacity(0.2),
                            blurRadius: 10,
                            offset: const Offset(0, -2),
                          ),
                        ],
                      ),
                      child: _isCartExpanded
                          ? Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        'Selected Items (${cart.totalItems})',
                                        style: GoogleFonts.poppins(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black,
                                        ),
                                      ),
                                      const Icon(
                                        Icons.expand_less,
                                        color: Colors.black,
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: FadeTransition(
                                    opacity: _opacityAnimation,
                                    child: ListView.builder(
                                      itemCount: cart.items.length,
                                      itemBuilder: (context, index) {
                                        final cartItem = cart.items[index];
                                        return ListTile(
                                          title: Text(
                                            '${cartItem.item.title} (x${cartItem.quantity})',
                                            style: GoogleFonts.poppins(
                                              fontSize: 16,
                                            ),
                                          ),
                                          subtitle: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Price: BND ${(cartItem.item.price * cartItem.quantity).toStringAsFixed(2)}\n'
                                                'Calories: ${cartItem.item.calories * cartItem.quantity} kcal\n'
                                                'Category: ${cartItem.item.category}',
                                                style: GoogleFonts.poppins(
                                                  fontSize: 14,
                                                  color: Colors.grey[700],
                                                ),
                                              ),
                                              if (cartItem.item.description !=
                                                      null &&
                                                  cartItem
                                                      .item
                                                      .description!
                                                      .isNotEmpty)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 4,
                                                      ),
                                                  child: Text(
                                                    'Description: ${cartItem.item.description}',
                                                    style: GoogleFonts.poppins(
                                                      fontSize: 12,
                                                      color:
                                                          Colors.blue.shade700,
                                                      fontStyle:
                                                          FontStyle.italic,
                                                    ),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                            ],
                                          ),
                                          trailing: IconButton(
                                            icon: const Icon(
                                              Icons.delete,
                                              color: Colors.red,
                                            ),
                                            onPressed: () {
                                              cart.removeItem(
                                                cartItem.item.title,
                                              );
                                              if (cart.items.isEmpty &&
                                                  _isCartExpanded) {
                                                _toggleCart();
                                              }
                                            },
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Total: BND ${cart.totalPrice.toStringAsFixed(2)}',
                                            style: GoogleFonts.poppins(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (_descriptionController
                                              .text
                                              .isNotEmpty)
                                            Text(
                                              'With notes',
                                              style: GoogleFonts.poppins(
                                                fontSize: 12,
                                                color: Colors.green.shade600,
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            )
                          : Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cart.isNotEmpty
                                              ? cart.items.first.item.title
                                              : 'No items in cart',
                                          style: GoogleFonts.poppins(
                                            fontSize: 14,
                                            color: Colors.grey[700],
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        if (_descriptionController
                                            .text
                                            .isNotEmpty)
                                          Text(
                                            'Order has notes',
                                            style: GoogleFonts.poppins(
                                              fontSize: 10,
                                              color: Colors.blue.shade600,
                                              fontStyle: FontStyle.italic,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Row(
                                    children: [
                                      const SizedBox(width: 20),
                                      Text(
                                        '${cart.totalItems} item${cart.totalItems == 1 ? '' : 's'}',
                                        style: GoogleFonts.poppins(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Colors.black,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      const Icon(
                                        Icons.expand_more,
                                        color: Colors.black,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMenuItemCard({
    required BuildContext context,
    required MenuItem item,
    required int index,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: RadialGradient(
          colors: [
            const Color.fromARGB(255, 226, 226, 226).withOpacity(0.4),
            Colors.white,
          ],
          center: Alignment.center,
          radius: 1.4,
          stops: const [0.2, 0.7],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(8),
                ),
                child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.network(
                          item.imageUrl!,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Center(
                              child: CircularProgressIndicator(
                                value:
                                    loadingProgress.expectedTotalBytes != null
                                    ? loadingProgress.cumulativeBytesLoaded /
                                          loadingProgress.expectedTotalBytes!
                                    : null,
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: Colors.grey[200],
                              child: Icon(
                                Icons.fastfood,
                                color: Colors.grey[400],
                                size: 40,
                              ),
                            );
                          },
                        ),
                      )
                    : Container(
                        color: Colors.grey[200],
                        child: Icon(
                          Icons.fastfood,
                          color: Colors.grey[400],
                          size: 40,
                        ),
                      ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.description,
                        color: Colors.green,
                        size: 18,
                      ),
                      onPressed: () => _updateMenuItemDescription(item),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.edit,
                        color: Colors.blue,
                        size: 18,
                      ),
                      onPressed: () => _changeMenuItemImage(item),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      item.icon,
                      size: 27,
                      color: const Color.fromARGB(255, 89, 89, 89),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        item.title,
                        style: GoogleFonts.poppins(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),

                // Description (if available)
                if (item.description != null && item.description!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      item.description!,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.blue.shade700,
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),

                Text(
                  'Calories: ${item.calories} kcal',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.grey[700],
                  ),
                ),
                Text(
                  'Protein: ${item.protein}g | Carbs: ${item.carbs}g | Fats: ${item.fats}g',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.grey[700],
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'BND ${item.price.toStringAsFixed(2)}',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          Provider.of<CartModel>(
                            context,
                            listen: false,
                          ).addItem(item);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${item.title} added to selection!',
                              ),
                              backgroundColor: Colors.green,
                            ),
                          );
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color.fromARGB(
                            255,
                            255,
                            154,
                            104,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          'Add to Selection',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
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
