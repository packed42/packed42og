// menu_parent.dart
import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import 'bookpage.dart';
import '../menu/menubook.dart';
import '../scaling_utils.dart';

class MenuParentPage extends StatefulWidget {
  const MenuParentPage({super.key});

  @override
  State<MenuParentPage> createState() => _MenuParentPageState();
}

class _MenuParentPageState extends State<MenuParentPage> {
  late Future<List<MenuItem>> _menuItemsFuture;
  // ignore: unused_field
  List<MenuItem> _menuItems = [];

  @override
  void initState() {
    super.initState();
    _menuItemsFuture = _loadMenuItems();
  }

  Future<List<MenuItem>> _loadMenuItems() async {
    try {
      final items = await fetchMenuItems();
      setState(() {
        _menuItems = items;
      });
      return items;
    } catch (e) {
      print('Error in parent: $e');
      return [];
    }
  }

  Future<void> _refreshMenuItems() async {
    setState(() {
      _menuItemsFuture = _loadMenuItems();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<MenuItem>>(
      future: _menuItemsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _buildLoadingState();
        }

        if (snapshot.hasError) {
          return _buildErrorState(snapshot.error.toString());
        }

        final items = snapshot.data ?? [];
        print('🎯 Parent passing ${items.length} items to MenuPage');

        return MenuPage(items: items, onRefresh: _refreshMenuItems);
      },
    );
  }

  Widget _buildLoadingState() {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(
          'Menu Book',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            fontSize: ScalingUtils.getResponsiveFontSize(12.0),
          ),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFFFF7B39)),
            ),
            SizedBox(height: 20),
            Text(
              'Loading menu items...',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(
          'Menu Book',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 24),
        ),
        centerTitle: true,
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 80, color: Colors.grey[300]),
            const SizedBox(height: 20),
            Text(
              'Failed to load menu',
              style: GoogleFonts.poppins(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: Colors.grey[600],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                'Error: $error',
                style: GoogleFonts.poppins(
                  fontSize: 14,
                  color: Colors.grey[500],
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: _refreshMenuItems,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF7B39),
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
