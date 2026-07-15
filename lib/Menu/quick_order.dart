import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../scaling_utils.dart';
import 'cart_models.dart';
import 'checkout.dart';
import 'menubook.dart';

class QuickOrder extends StatefulWidget {
  final List<MenuItem> items;
  final String? userId;
  final void Function(int index)? onItemAdded;

  const QuickOrder({
    super.key,
    required this.items,
    this.onItemAdded,
    this.userId,
  });

  @override
  _QuickOrderState createState() => _QuickOrderState();
}

class _QuickOrderState extends State<QuickOrder> with TickerProviderStateMixin {
  bool _isCartExpanded = false;
  late AnimationController _animationController;
  late Animation<double> _heightAnimation;
  late Animation<double> _opacityAnimation;

  int _selectedCategoryIndex = 0;
  final PageController _pageController = PageController();

  final List<String> categories = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Sides',
    'Beverages',
    'Desserts',
  ];

  @override
  void initState() {
    super.initState();
    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _heightAnimation =
        Tween<double>(
          begin: ScalingUtils.getResponsiveDimension(95),
          end: ScalingUtils.getResponsiveDimension(400),
        ).animate(
          CurvedAnimation(
            parent: _animationController,
            curve: Curves.easeInOut,
          ),
        );
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeIn),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    _pageController.dispose();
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

  void _addToCart(MenuItem item, int index) {
    final cart = Provider.of<CartModel>(context, listen: false);
    cart.addItem(item);
    widget.onItemAdded?.call(index);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: const Color(0xFFFF7B39),
        content: Text(
          '${item.title} added to cart',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w500,
            fontSize: ScalingUtils.getResponsiveFontSize(14.0),
          ),
        ),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            ScalingUtils.getResponsiveDimension(8),
          ),
        ),
      ),
    );
  }

  List<MenuItem> _getItemsByCategory(String category) {
    return widget.items.where((item) => item.category == category).toList();
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);
    final cart = Provider.of<CartModel>(context);

    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 255, 255, 255),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 1,
        shadowColor: Colors.black12,
        title: Text(
          'Quick Order',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(25.0),
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Category Tabs
            Container(
              height: ScalingUtils.getResponsiveDimension(60),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                itemBuilder: (context, index) {
                  final isSelected = _selectedCategoryIndex == index;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedCategoryIndex = index;
                      });
                      _pageController.animateToPage(
                        index,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                      );
                    },
                    child: Container(
                      width: ScalingUtils.getResponsiveDimension(120),
                      padding: EdgeInsets.symmetric(
                        horizontal: ScalingUtils.getResponsiveDimension(5),
                      ),
                      margin: EdgeInsets.symmetric(
                        vertical: ScalingUtils.getResponsiveDimension(8),
                        horizontal: ScalingUtils.getResponsiveDimension(4),
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFFFF7B39)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(25),
                        ),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFFFF7B39)
                              : Colors.grey.withOpacity(0.3),
                          width: 1.5,
                        ),
                      ),
                      child: Center(
                        child: Text(
                          categories[index],
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(17.0),
                            fontWeight: FontWeight.w600,
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            // Items List - Full Width
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() {
                    _selectedCategoryIndex = index;
                  });
                },
                itemCount: categories.length,
                itemBuilder: (context, pageIndex) {
                  final categoryItems = _getItemsByCategory(
                    categories[pageIndex],
                  );

                  if (categoryItems.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.fastfood_outlined,
                            size: ScalingUtils.getResponsiveDimension(64),
                            color: Colors.grey[400],
                          ),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(16),
                          ),
                          Text(
                            'No items available',
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                16.0,
                              ),
                              color: Colors.grey[600],
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: EdgeInsets.all(
                      ScalingUtils.getResponsiveDimension(16),
                    ),
                    itemCount: categoryItems.length,
                    itemBuilder: (context, index) {
                      final item = categoryItems[index];
                      return Container(
                        margin: EdgeInsets.only(
                          bottom: ScalingUtils.getResponsiveDimension(12),
                        ),
                        child: _buildMenuItemCard(
                          item: item,
                          index: widget.items.indexOf(item),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      // Bottom Cart
      bottomNavigationBar: AnimatedBuilder(
        animation: _animationController,
        builder: (context, child) {
          return Container(
            margin: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
            child: GestureDetector(
              onTap: _toggleCart,
              child: Container(
                height: _heightAnimation.value,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(16),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.1),
                      blurRadius: 20,
                      offset: const Offset(0, -2),
                    ),
                  ],
                  border: Border.all(
                    color: Colors.grey.withOpacity(0.1),
                    width: 1,
                  ),
                ),
                child: _isCartExpanded
                    ? Column(
                        children: [
                          // Cart Header
                          Container(
                            padding: EdgeInsets.symmetric(
                              vertical: ScalingUtils.getResponsiveDimension(12),
                              horizontal: ScalingUtils.getResponsiveDimension(
                                16,
                              ),
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FA),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(16),
                                topRight: Radius.circular(16),
                              ),
                              border: Border(
                                bottom: BorderSide(
                                  color: Colors.grey.withOpacity(0.1),
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Your Cart (${cart.totalItems})',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(
                                          20.0,
                                        ),
                                    fontWeight: FontWeight.w600,
                                    color: Colors.black87,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      'BND ${cart.totalPrice.toStringAsFixed(2)}',
                                      style: GoogleFonts.poppins(
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              16.0,
                                            ),
                                        fontWeight: FontWeight.w600,
                                        color: const Color(0xFFFF7B39),
                                      ),
                                    ),
                                    SizedBox(
                                      width:
                                          ScalingUtils.getResponsiveDimension(
                                            8,
                                          ),
                                    ),
                                    Icon(
                                      Icons.expand_less,
                                      color: Colors.black54,
                                      size: ScalingUtils.getResponsiveDimension(
                                        20,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          // Cart Items
                          Expanded(
                            child: FadeTransition(
                              opacity: _opacityAnimation,
                              child: cart.items.isEmpty
                                  ? Center(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.shopping_cart_outlined,
                                            size:
                                                ScalingUtils.getResponsiveDimension(
                                                  48,
                                                ),
                                            color: Colors.grey[400],
                                          ),
                                          SizedBox(
                                            height:
                                                ScalingUtils.getResponsiveDimension(
                                                  8,
                                                ),
                                          ),
                                          Text(
                                            'Your cart is empty',
                                            style: GoogleFonts.poppins(
                                              fontSize:
                                                  ScalingUtils.getResponsiveFontSize(
                                                    14.0,
                                                  ),
                                              color: Colors.grey[600],
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : ListView.builder(
                                      padding: EdgeInsets.all(
                                        ScalingUtils.getResponsiveDimension(8),
                                      ),
                                      itemCount: cart.items.length,
                                      itemBuilder: (context, index) {
                                        final cartItem = cart.items[index];
                                        return Container(
                                          margin: EdgeInsets.only(
                                            bottom:
                                                ScalingUtils.getResponsiveDimension(
                                                  6,
                                                ),
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(
                                              ScalingUtils.getResponsiveDimension(
                                                12,
                                              ),
                                            ),
                                            border: Border.all(
                                              color: Colors.grey.withOpacity(
                                                0.1,
                                              ),
                                            ),
                                          ),
                                          child: ListTile(
                                            contentPadding: EdgeInsets.symmetric(
                                              horizontal:
                                                  ScalingUtils.getResponsiveDimension(
                                                    12,
                                                  ),
                                              vertical:
                                                  ScalingUtils.getResponsiveDimension(
                                                    4,
                                                  ),
                                            ),
                                            leading: Container(
                                              width:
                                                  ScalingUtils.getResponsiveDimension(
                                                    40,
                                                  ),
                                              height:
                                                  ScalingUtils.getResponsiveDimension(
                                                    40,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(
                                                  0xFFFF7B39,
                                                ).withOpacity(0.1),
                                                borderRadius: BorderRadius.circular(
                                                  ScalingUtils.getResponsiveDimension(
                                                    8,
                                                  ),
                                                ),
                                              ),
                                              child: Icon(
                                                cartItem.item.icon,
                                                color: const Color(0xFFFF7B39),
                                                size:
                                                    ScalingUtils.getResponsiveDimension(
                                                      20,
                                                    ),
                                              ),
                                            ),
                                            title: Text(
                                              cartItem.item.title,
                                              style: GoogleFonts.poppins(
                                                fontSize:
                                                    ScalingUtils.getResponsiveFontSize(
                                                      14.0,
                                                    ),
                                                fontWeight: FontWeight.w500,
                                                color: Colors.black87,
                                              ),
                                            ),
                                            subtitle: Text(
                                              'BND ${(cartItem.item.price * cartItem.quantity).toStringAsFixed(2)} • ${cartItem.quantity}x',
                                              style: GoogleFonts.poppins(
                                                fontSize:
                                                    ScalingUtils.getResponsiveFontSize(
                                                      12.0,
                                                    ),
                                                color: Colors.grey[600],
                                              ),
                                            ),
                                            trailing: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                IconButton(
                                                  icon: Icon(
                                                    Icons.remove_circle_outline,
                                                    color: Colors.red,
                                                    size:
                                                        ScalingUtils.getResponsiveDimension(
                                                          20,
                                                        ),
                                                  ),
                                                  onPressed: () {
                                                    if (cartItem.quantity > 1) {
                                                      cart.updateQuantity(
                                                        cartItem.item.title,
                                                        cartItem.quantity - 1,
                                                      );
                                                    } else {
                                                      cart.removeItem(
                                                        cartItem.item.title,
                                                      );
                                                    }
                                                  },
                                                ),
                                                Text(
                                                  '${cartItem.quantity}',
                                                  style: GoogleFonts.poppins(
                                                    fontSize:
                                                        ScalingUtils.getResponsiveFontSize(
                                                          14.0,
                                                        ),
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                IconButton(
                                                  icon: Icon(
                                                    Icons.add_circle_outline,
                                                    color: const Color(
                                                      0xFFFF7B39,
                                                    ),
                                                    size:
                                                        ScalingUtils.getResponsiveDimension(
                                                          20,
                                                        ),
                                                  ),
                                                  onPressed: () {
                                                    cart.updateQuantity(
                                                      cartItem.item.title,
                                                      cartItem.quantity + 1,
                                                    );
                                                  },
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ),
                          // Cart Actions
                          Container(
                            padding: EdgeInsets.all(
                              ScalingUtils.getResponsiveDimension(16),
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF8F9FA),
                              borderRadius: const BorderRadius.only(
                                bottomLeft: Radius.circular(16),
                                bottomRight: Radius.circular(16),
                              ),
                              border: Border(
                                top: BorderSide(
                                  color: Colors.grey.withOpacity(0.1),
                                ),
                              ),
                            ),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    TextButton(
                                      onPressed: cart.items.isNotEmpty
                                          ? () => cart.clearCart()
                                          : null,
                                      style: TextButton.styleFrom(
                                        foregroundColor: Colors.red,
                                        backgroundColor: Colors.red.withOpacity(
                                          0.1,
                                        ),
                                        padding: EdgeInsets.symmetric(
                                          horizontal:
                                              ScalingUtils.getResponsiveDimension(
                                                16,
                                              ),
                                          vertical:
                                              ScalingUtils.getResponsiveDimension(
                                                8,
                                              ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            ScalingUtils.getResponsiveDimension(
                                              8,
                                            ),
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        'Clear All',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                14.0,
                                              ),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    ElevatedButton(
                                      onPressed: cart.items.isNotEmpty
                                          ? () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (context) => Checkout(
                                                  totalPrice: cart.totalPrice,
                                                  userId: widget.userId ?? '',
                                                  username: '',
                                                  backgroundColor: const Color(
                                                    0xFFF5F5F5,
                                                  ),
                                                  scheduledDates: null,
                                                ),
                                              ),
                                            )
                                          : null,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(
                                          0xFFFF7B39,
                                        ),
                                        padding: EdgeInsets.symmetric(
                                          horizontal:
                                              ScalingUtils.getResponsiveDimension(
                                                24,
                                              ),
                                          vertical:
                                              ScalingUtils.getResponsiveDimension(
                                                12,
                                              ),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            ScalingUtils.getResponsiveDimension(
                                              12,
                                            ),
                                          ),
                                        ),
                                        elevation: 0,
                                      ),
                                      child: Text(
                                        'Checkout',
                                        style: GoogleFonts.poppins(
                                          fontSize:
                                              ScalingUtils.getResponsiveFontSize(
                                                17.0,
                                              ),
                                          fontWeight: FontWeight.w600,
                                          color: Colors.white,
                                        ),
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
                        padding: EdgeInsets.all(
                          ScalingUtils.getResponsiveDimension(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Your Order',
                                  style: GoogleFonts.poppins(
                                    fontSize:
                                        ScalingUtils.getResponsiveFontSize(
                                          22.0,
                                        ),
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFFFF7B39),
                                  ),
                                ),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal:
                                        ScalingUtils.getResponsiveDimension(14),
                                    vertical:
                                        ScalingUtils.getResponsiveDimension(4),
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFFFF7B39,
                                    ).withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(
                                      ScalingUtils.getResponsiveDimension(12),
                                    ),
                                  ),
                                  child: Text(
                                    '${cart.totalItems} item${cart.totalItems == 1 ? "" : "s"}',
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            17.0,
                                          ),
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFFFF7B39),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            SizedBox(
                              height: ScalingUtils.getResponsiveDimension(5),
                            ),
                            Text(
                              cart.isNotEmpty
                                  ? _generateCartSummary(cart.items)
                                  : 'Add items to get started',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  15.0,
                                ),
                                color: Colors.grey[700],
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (cart.isNotEmpty) ...[
                              SizedBox(
                                height: ScalingUtils.getResponsiveDimension(3),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Total: BND ${cart.totalPrice.toStringAsFixed(2)}',
                                    style: GoogleFonts.poppins(
                                      fontSize:
                                          ScalingUtils.getResponsiveFontSize(
                                            16.0,
                                          ),
                                      fontWeight: FontWeight.w600,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  Icon(
                                    Icons.expand_less,
                                    color: Colors.black54,
                                    size: ScalingUtils.getResponsiveDimension(
                                      20,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
            ),
          );
        },
      ),
    );
  }

  String _generateCartSummary(List<CartItem> items) {
    if (items.isEmpty) return 'Cart is empty';
    if (items.length == 1) {
      return items.first.quantity > 1
          ? '${items.first.item.title} (x${items.first.quantity})'
          : items.first.item.title;
    }

    String firstItem = items.first.item.title;
    if (items.first.quantity > 1) {
      firstItem += ' (x${items.first.quantity})';
    }

    return '$firstItem +${items.length - 1} more';
  }

  Widget _buildMenuItemCard({required MenuItem item, required int index}) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(color: Colors.transparent),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Image takes half the card
            Expanded(
              flex: 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(12),
                ),
                child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                    ? Image.network(item.imageUrl!, fit: BoxFit.cover)
                    : Container(
                        color: const Color(0xFFFF7B39).withOpacity(0.1),
                        child: Center(
                          child: Icon(
                            item.icon,
                            color: const Color(0xFFFF7B39),
                            size: ScalingUtils.getResponsiveDimension(36),
                          ),
                        ),
                      ),
              ),
            ),

            SizedBox(width: ScalingUtils.getResponsiveDimension(12)),

            // Content Section (half card)
            Expanded(
              flex: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title + Price
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(19.0),
                            fontWeight: FontWeight.w600,
                            color: Colors.black87,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        'BND ${item.price.toStringAsFixed(2)}',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(14.0),
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFFFF7B39),
                        ),
                      ),
                    ],
                  ),

                  // Description
                  if (item.description != null && item.description!.isNotEmpty)
                    Padding(
                      padding: EdgeInsets.only(
                        top: ScalingUtils.getResponsiveDimension(6.0),
                        bottom: ScalingUtils.getResponsiveDimension(8.0),
                      ),
                      child: Text(
                        item.description!,
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(13.0),
                          color: Colors.grey[700],
                          height: 1.3,
                        ),
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(22)),
                  // Nutrition Info (compact list)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildBulletText('${item.calories} kcal'),
                      _buildBulletText('${item.protein}g protein'),
                      _buildBulletText('${item.carbs}g carbs'),
                      _buildBulletText('${item.fats}g fats'),
                    ],
                  ),

                  const Spacer(),

                  // Add to Cart Button
                  Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      height: ScalingUtils.getResponsiveDimension(36),
                      child: ElevatedButton(
                        onPressed: () => _addToCart(item, index),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFF7B39),
                          padding: EdgeInsets.symmetric(
                            horizontal: ScalingUtils.getResponsiveDimension(20),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(6),
                            ),
                          ),
                          elevation: 0,
                        ),
                        child: Text(
                          'Add',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper for bullet points (reduced spacing + font)
  Widget _buildBulletText(String text) {
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: ScalingUtils.getResponsiveDimension(1),
      ),
      child: Row(
        children: [
          Text(
            "• ",
            style: TextStyle(
              fontSize: ScalingUtils.getResponsiveFontSize(12.0),
              color: Colors.black87,
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(12.0),
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
