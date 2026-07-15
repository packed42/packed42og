// ignore_for_file: library_private_types_in_public_api

import 'package:flutter/material.dart';

void main() => runApp(const DraftApp());

class DraftApp extends StatelessWidget {
  const DraftApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: const WelcomePage(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  final TextEditingController _controller = TextEditingController();

  void _proceed() {
    final name = _controller.text.trim();
    if (name.isNotEmpty) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => DashboardPage(username: name)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 255, 255, 255),
      body: Stack(
        children: [
          // Main centered content
          Center(
            child: Padding(
              padding: const EdgeInsets.all(32.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Text(
                    'Welcome!',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _controller,
                    decoration: const InputDecoration(
                      labelText: 'Enter your name',
                      filled: true,
                      fillColor: Color.fromARGB(255, 240, 240, 240),
                      enabledBorder: OutlineInputBorder(
                        borderSide: BorderSide(color: Colors.black, width: 2.0),
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderSide: BorderSide(
                          color: Colors.orange,
                          width: 3.0,
                        ),
                        borderRadius: BorderRadius.all(Radius.circular(12)),
                      ),
                    ),
                  ),
                  Padding(padding: const EdgeInsets.only(top: 20)),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color.fromARGB(255, 255, 120, 52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: _proceed,
                    child: const Text(
                      'Continue',
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.white,
                        fontFamily: '',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // "Packed 42." at the bottom left
          const Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: EdgeInsets.only(bottom: 17),
              child: Text(
                'Packed 42.',
                style: TextStyle(
                  fontSize: 17,
                  color: Color.fromARGB(255, 255, 120, 52),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class DashboardPage extends StatefulWidget {
  final String username;
  const DashboardPage({super.key, required this.username});

  @override
  _DashboardPageState createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedIndex = 2;

  late List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      const Menu(),
      const Profile(),
      Home(username: widget.username),
      const Nutrition(),
      const Feedbacker(),
    ];
  }

  final List<IconData> _icons = [
    Icons.add_box,
    Icons.person,
    Icons.home,
    Icons.pie_chart,
    Icons.check,
  ];

  final List<String> _labels = [
    'Menu',
    'Profile',
    'Home',
    'Nutrition',
    'Feedback',
  ];

  void _onItemTapped(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  static const Duration animationDuration = Duration(milliseconds: 200);
  static const double collapsedWidth = 56;
  static const double expandedWidth = 120;
  static const double indicatorHeight = 48;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _selectedIndex, children: _pages),
      bottomNavigationBar: SafeArea(
        child: Container(
          margin: const EdgeInsets.all(15),
          height: indicatorHeight + 20,
          decoration: BoxDecoration(
            color: const Color.fromARGB(255, 255, 120, 52),
            borderRadius: BorderRadius.circular(30),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(_icons.length, (index) {
                final bool isSelected = index == _selectedIndex;

                return AnimatedContainer(
                  duration: animationDuration,
                  curve: Curves.easeInOut,
                  width: isSelected ? expandedWidth : collapsedWidth,
                  height: indicatorHeight,
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _onItemTapped(index),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _icons[index],
                          size: 28,
                          color: isSelected
                              ? const Color.fromARGB(255, 255, 154, 104)
                              : Colors.white70,
                        ),
                        AnimatedSize(
                          duration: animationDuration,
                          curve: Curves.easeInOut,
                          child: isSelected
                              ? Padding(
                                  padding: const EdgeInsets.only(left: 8.0),
                                  child: Text(
                                    _labels[index],
                                    style: const TextStyle(
                                      color: Color.fromARGB(255, 106, 93, 87),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}

class Home extends StatelessWidget {
  final String username;
  const Home({super.key, required this.username});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(top: 32.0, left: 30, right: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Good Morning, $username',
                style: const TextStyle(
                  fontSize: 35,
                  fontWeight: FontWeight.bold,
                ),
              ),
              // Add more widgets here as needed
            ],
          ),
        ),
      ),
    );
  }
}

class Menu extends StatelessWidget {
  const Menu({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Menu & Orders Page'));
  }
}

class Profile extends StatelessWidget {
  const Profile({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Profile Page'));
  }
}

class Nutrition extends StatelessWidget {
  const Nutrition({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Nutrition Page'));
  }
}

class Feedbacker extends StatelessWidget {
  const Feedbacker({super.key});
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Feedback Page'));
  }
}
