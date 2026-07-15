// bookpage.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import '../menu/menubook.dart';

class MenuPage extends StatefulWidget {
  final List<MenuItem> items;
  final Future<void> Function()? onRefresh;

  const MenuPage({super.key, required this.items, this.onRefresh});

  @override
  State<MenuPage> createState() => _MenuPageState();
}

class _MenuPageState extends State<MenuPage> {
  final List<String> _categories = [
    'All',
    'Meals',
    'Sides',
    'Beverages',
    'Desserts',
  ];
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    // Debug: Check what items are received
    print('📋 MenuPage received ${widget.items.length} items');
    for (var item in widget.items) {
      print('   - ${item.title} (${item.category}) - Image: ${item.imageUrl}');
    }
  }

  List<MenuItem> get _filteredItems {
    if (_selectedCategory == 'All') {
      return widget.items;
    }
    return widget.items
        .where((item) => item.category == _selectedCategory)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        surfaceTintColor: const Color.fromARGB(0, 255, 255, 255),
        title: Text(
          'Menu Book',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(25.0),
            color: Colors.black,
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: Colors.black,
            size: ScalingUtils.getResponsiveDimension(24),
          ),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Category Filter Chips
            _buildCategoryFilter(),
            // Menu Items List - Vertical scrolling
            Expanded(
              child: widget.items.isEmpty
                  ? _buildEmptyState()
                  : _filteredItems.isEmpty
                  ? _buildNoItemsState()
                  : ListView.builder(
                      itemCount: _filteredItems.length,
                      itemBuilder: (context, index) {
                        final item = _filteredItems[index];
                        return _buildMenuItem(item, screenHeight);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryFilter() {
    return SizedBox(
      height: ScalingUtils.getResponsiveDimension(50),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _categories.length,
        itemBuilder: (context, index) {
          final category = _categories[index];
          final isSelected = _selectedCategory == category;
          return Container(
            margin: EdgeInsets.only(
              right: ScalingUtils.getResponsiveDimension(8),
              left: index == 0 ? ScalingUtils.getResponsiveDimension(20) : 0,
            ),
            child: ChoiceChip(
              label: Text(
                category,
                style: GoogleFonts.poppins(
                  color: isSelected ? Colors.white : Colors.black87,
                  fontWeight: FontWeight.w500,
                  fontSize: ScalingUtils.getResponsiveFontSize(17.0),
                ),
              ),
              selected: isSelected,
              onSelected: (selected) {
                setState(() {
                  _selectedCategory = category;
                });
              },
              backgroundColor: Colors.grey.shade100,
              selectedColor: const Color(0xFFFF7B39),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  ScalingUtils.getResponsiveDimension(20),
                ),
              ),
              side: BorderSide.none,
            ),
          );
        },
      ),
    );
  }

  Widget _buildMenuItem(MenuItem item, double screenHeight) {
    return Container(
      height: screenHeight * 0.68,
      margin: EdgeInsets.symmetric(
        horizontal: ScalingUtils.getResponsiveDimension(20),
        vertical: ScalingUtils.getResponsiveDimension(10),
      ),
      child: Card(
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(
            ScalingUtils.getResponsiveDimension(4),
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              ScalingUtils.getResponsiveDimension(4),
            ),
            color: Colors.white,
          ),
          child: Column(
            children: [
              // Image Section - 60% of card
              Expanded(
                flex: 6,
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(4),
                      topRight: Radius.circular(4),
                    ),
                    color: Colors.grey[100],
                  ),
                  child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                      ? ClipRRect(
                          borderRadius: const BorderRadius.only(
                            topLeft: Radius.circular(4),
                            topRight: Radius.circular(4),
                          ),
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
                                  color: const Color(0xFFFF7B39),
                                ),
                              );
                            },
                            errorBuilder: (context, error, stackTrace) {
                              print(
                                '❌ Error loading image for ${item.title}: $error',
                              );
                              return Container(
                                color: Colors.grey[100],
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      item.icon,
                                      color: Colors.grey[400],
                                      size: ScalingUtils.getResponsiveDimension(
                                        60,
                                      ),
                                    ),
                                    SizedBox(
                                      height:
                                          ScalingUtils.getResponsiveDimension(
                                            8,
                                          ),
                                    ),
                                    Text(
                                      'Image not available',
                                      style: GoogleFonts.poppins(
                                        color: Colors.grey[500],
                                        fontSize:
                                            ScalingUtils.getResponsiveFontSize(
                                              12.0,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        )
                      : Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(4),
                              topRight: Radius.circular(4),
                            ),
                            color: Colors.grey[100],
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                item.icon,
                                color: Colors.grey[400],
                                size: ScalingUtils.getResponsiveDimension(60),
                              ),
                              SizedBox(
                                height: ScalingUtils.getResponsiveDimension(8),
                              ),
                              Text(
                                'No image',
                                style: GoogleFonts.poppins(
                                  color: Colors.grey[500],
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    12.0,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
              // Content Section - 40% of card
              Expanded(
                flex: 4,
                child: Padding(
                  padding: EdgeInsets.all(
                    ScalingUtils.getResponsiveDimension(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Title and Category
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            style: GoogleFonts.poppins(
                              fontSize: ScalingUtils.getResponsiveFontSize(
                                35.0,
                              ),
                              fontWeight: FontWeight.w600,
                              color: Colors.black,
                              letterSpacing: 1.1,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(4),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: ScalingUtils.getResponsiveDimension(
                                12,
                              ),
                              vertical: ScalingUtils.getResponsiveDimension(4),
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF7B39).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(
                                ScalingUtils.getResponsiveDimension(8),
                              ),
                              border: Border.all(
                                color: const Color(0xFFFF7B39).withOpacity(0.3),
                              ),
                            ),
                            child: Text(
                              item.category,
                              style: GoogleFonts.poppins(
                                color: const Color(0xFFFF7B39),
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  16.0,
                                ),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      // Description (if available)
                      if (item.description != null &&
                          item.description!.isNotEmpty)
                        Text(
                          item.description!,
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(16.0),
                            color: Colors.grey[700],
                            fontStyle: FontStyle.italic,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      SizedBox(height: ScalingUtils.getResponsiveDimension(4)),
                      SizedBox(height: ScalingUtils.getResponsiveDimension(4)),
                      // Nutrition and Price Section
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Nutrition Info
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${item.calories} kcal',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    18.0,
                                  ),
                                  fontWeight: FontWeight.w500,
                                  color: Colors.grey[700],
                                ),
                              ),
                              Text(
                                'P: ${item.protein}g C: ${item.carbs}g F: ${item.fats}g',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    17.0,
                                  ),
                                  color: Colors.grey[600],
                                ),
                              ),
                            ],
                          ),
                          // Price
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: ScalingUtils.getResponsiveDimension(
                                12,
                              ),
                              vertical: ScalingUtils.getResponsiveDimension(8),
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(
                                ScalingUtils.getResponsiveDimension(12),
                              ),
                            ),
                            child: Text(
                              'BND ${item.price.toStringAsFixed(2)}',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  16.0,
                                ),
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFFF7B39),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.menu_book,
            size: ScalingUtils.getResponsiveDimension(80),
            color: Colors.grey[300],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
          Text(
            'No menu items available',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(18.0),
              fontWeight: FontWeight.w500,
              color: Colors.grey[600],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(10)),
          Text(
            'Items will appear here once they are added to the menu',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              color: Colors.grey[500],
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7B39),
              foregroundColor: Colors.white,
              padding: EdgeInsets.symmetric(
                horizontal: ScalingUtils.getResponsiveDimension(24),
                vertical: ScalingUtils.getResponsiveDimension(12),
              ),
            ),
            child: Text(
              'Go Back',
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w500,
                fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoItemsState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.filter_list_off,
            size: ScalingUtils.getResponsiveDimension(60),
            color: Colors.grey[400],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
          Text(
            'No items in this category',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(16.0),
              color: Colors.grey[600],
            ),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          Text(
            'Try selecting a different category',
            style: GoogleFonts.poppins(
              fontSize: ScalingUtils.getResponsiveFontSize(14.0),
              color: Colors.grey[500],
            ),
          ),
        ],
      ),
    );
  }
}
