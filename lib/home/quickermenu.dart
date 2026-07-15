import 'package:flutter/material.dart';

import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import '../menu/menubook.dart';
import 'menuparents.dart';

class InteractableBox extends StatefulWidget {
  final List<MenuItem> items;
  final Future<void> Function(int index)? onItemAdded;
  final void Function(int tabIndex)? onNavigate;

  const InteractableBox({
    super.key,
    this.items = const [],
    this.onItemAdded,
    this.onNavigate,
  });

  @override
  _InteractableBoxState createState() => _InteractableBoxState();
}

class _InteractableBoxState extends State<InteractableBox> {
  // Add safe dimension variables
  double _boxWidth = 0.0;
  double _boxHeight = 0.0;

  @override
  void initState() {
    super.initState();
    // Initialize with default values
    _boxWidth = 200.0;
    _boxHeight = 150.0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Update with actual dimensions when context is available.
    // No setState needed: didChangeDependencies already triggers a rebuild.
    _boxWidth = MediaQuery.of(context).size.width * 0.45;
    _boxHeight = MediaQuery.of(context).size.height * 0.25;
  }

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: _boxWidth,
          height: _boxHeight,
          child: _buildPanel(
            title: "The Menu",
            subtext: "Browse our delicious offerings",
            icon: Icons.restaurant_menu,
            color: Colors.white,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const MenuParentPage()),
              );
            },
            boxWidth: _boxWidth,
            boxHeight: _boxHeight,
          ),
        ),
      ],
    );
  }

  Widget _buildPanel({
    required String title,
    required String subtext,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    required double boxWidth,
    required double boxHeight,
  }) {
    // Calculate responsive sizes based on box dimensions
    final iconSize = boxHeight * 0.2;
    final padding = boxWidth * 0.04;
    final bookmarkSize = boxHeight * 0.15;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.grey.withOpacity(0.1),
                  spreadRadius: 1,
                  blurRadius: 5,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                splashColor: Colors.orange.shade300.withOpacity(0.3),
                onTap: onTap,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color.fromARGB(255, 233, 96, 17),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: EdgeInsets.all(padding),
                  alignment: Alignment.topLeft,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, size: iconSize, color: color),
                      SizedBox(height: boxHeight * 0.03),
                      Text(
                        title,
                        style: GoogleFonts.poppins(
                          color: color,
                          fontWeight: FontWeight.bold,
                          fontSize: ScalingUtils.getResponsiveFontSize(28.0),
                        ),
                      ),
                      SizedBox(height: boxHeight * 0.02),
                      Text(
                        subtext,
                        style: GoogleFonts.poppins(
                          color: color.withOpacity(0.8),
                          fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: -bookmarkSize * 0.15,
            right: boxWidth * 0.05,
            child: Container(
              padding: EdgeInsets.all(bookmarkSize * 0),
              decoration: const BoxDecoration(
                color: Color.fromARGB(0, 255, 179, 0),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.bookmark,
                size: bookmarkSize,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
