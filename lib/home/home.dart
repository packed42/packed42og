import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'quickermenu.dart';
import 'monthorders.dart';
import 'nutribar.dart';
import 'fading_messages.dart';
import '../Menu/menubook.dart';
import 'package:packed42/services/user_service.dart';
import 'package:logger/logger.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

final logger = Logger();

class Home extends StatefulWidget {
  final String realName;
  final String username;
  final Color backgroundColor;
  final void Function(int tabIndex) onNavigate;
  final List<MenuItem> items;
  final Future<void> Function(int index)? onItemAdded;

  const Home({
    super.key,
    required this.realName,
    required this.username,
    required this.backgroundColor,
    required this.onNavigate,
    required this.items,
    this.onItemAdded,
  });

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  List<String> _featuredImages = [];
  int _currentImageIndex = 0;
  Timer? _imageTimer;

  String _realName = '';
  bool _isLoading = true;
  String _timeBasedGreeting = 'Good Morning';
  late Timer _greetingTimer;

  // Remove all scaling-related variables and methods

  void _updateGreetingBasedOnTime() {
    final now = DateTime.now();
    final hour = now.hour;

    String newGreeting;

    if (hour >= 5 && hour < 12) {
      newGreeting = 'Good Morning';
    } else if (hour >= 12 && hour < 17) {
      newGreeting = 'Good Afternoon';
    } else if (hour >= 17 && hour < 21) {
      newGreeting = 'Good Evening';
    } else {
      newGreeting = 'Good Night';
    }

    if (newGreeting != _timeBasedGreeting) {
      setState(() {
        _timeBasedGreeting = newGreeting;
      });
    }
  }

  void _startImageCarousel() {
    _imageTimer?.cancel();
    _imageTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (_featuredImages.length > 1) {
        _nextImage();
      }
    });
  }

  void _nextImage() {
    if (_featuredImages.isNotEmpty) {
      setState(() {
        _currentImageIndex = (_currentImageIndex + 1) % _featuredImages.length;
      });
    }
  }

  void _previousImage() {
    if (_featuredImages.isNotEmpty) {
      setState(() {
        _currentImageIndex = (_currentImageIndex - 1) % _featuredImages.length;
        if (_currentImageIndex < 0) {
          _currentImageIndex = _featuredImages.length - 1;
        }
      });
    }
  }

  Future<void> _loadFeaturedImages() async {
    try {
      final querySnapshot = await FirebaseFirestore.instance
          .collection('home_images')
          .where('isActive', isEqualTo: true)
          .orderBy('order', descending: false)
          .get();

      // Create a temporary list
      final List<String> tempImages = [];

      for (final doc in querySnapshot.docs) {
        final data = doc.data();

        // Only use Base64 images stored in Firestore.
        // Firebase Storage URLs (imageUrl) are legacy and require App Check
        // enforcement to be registered — re-upload them via the admin panel.
        final imageBase64 = data['imageBase64'];
        if (imageBase64 != null &&
            imageBase64 is String &&
            (imageBase64).isNotEmpty) {
          tempImages.add(imageBase64);
        } else {
          final imageUrl = data['imageUrl'];
          if (imageUrl != null && imageUrl is String && (imageUrl).isNotEmpty) {
            logger.w(
              'Skipping Firebase Storage image (re-upload via admin panel): $imageUrl',
            );
          }
        }
      }

      setState(() {
        _featuredImages = tempImages;
        if (_featuredImages.isEmpty) {
          _featuredImages = ['assets/img/centre_meal_draft.png'];
        }
        _currentImageIndex = 0;
      });

      logger.i('Loaded ${_featuredImages.length} featured images');

      if (_featuredImages.isNotEmpty) {
        _startImageCarousel();
      }
    } catch (e) {
      logger.e('Error loading featured images: $e');
      setState(() {
        _featuredImages = ['assets/img/centre_meal_draft.png'];
        _currentImageIndex = 0;
      });
    }
  }

  Widget _buildCenterContent(BoxConstraints constraints) {
    final screenHeight = ScalingUtils.screenHeight;

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildFeaturedMealCard(constraints),
          SizedBox(
            height: screenHeight * ScalingUtils.scaledLargeSpacingFactor,
          ),
          _buildNavigationButtons(constraints),
        ],
      ),
    );
  }

  Future<void> _fetchUserName() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final userData = await UserService.getUserData(user.uid);
        final String realName = widget.realName.isNotEmpty
            ? widget.realName
            : userData?['realName'] ?? widget.username;
        await UserService.updateLastLogin(user.uid);
        setState(() {
          _realName = realName;
          _isLoading = false;
        });
      } catch (e) {
        logger.e('Error fetching user data: $e');
        setState(() {
          _realName = widget.realName.isNotEmpty
              ? widget.realName
              : widget.username;
          _isLoading = false;
        });
      }
    } else {
      setState(() {
        _realName = widget.realName.isNotEmpty
            ? widget.realName
            : widget.username;
        _isLoading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _fetchUserName();
    _updateGreetingBasedOnTime();
    _loadFeaturedImages();
    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      _updateGreetingBasedOnTime();
    });
  }

  @override
  void dispose() {
    _greetingTimer.cancel();
    _imageTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            // Reload images when user pulls down to refresh
            await _loadFeaturedImages();
          },
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Initialize scaling utils once per build
              ScalingUtils.initialize(context, constraints);

              return _buildMainContent(constraints);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMainContent(BoxConstraints constraints) {
    final screenWidth = ScalingUtils.screenWidth;
    final screenHeight = ScalingUtils.screenHeight;

    return Row(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              top: screenHeight * ScalingUtils.scaledTopPaddingFactor,
              left: screenWidth * ScalingUtils.scaledSidePaddingFactor,
              right: screenWidth * ScalingUtils.scaledRightPaddingFactor,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildGreetingSection(constraints),
                Spacer(),
                _buildCenterContent(constraints),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGreetingSection(BoxConstraints constraints) {
    final screenHeight = ScalingUtils.screenHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _isLoading
            ? _buildLoadingGreeting(constraints)
            : Text(
                '$_timeBasedGreeting, $_realName!',
                style: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(40.0),
                  fontWeight: FontWeight.w500,
                ),
              ),
        SizedBox(height: screenHeight * ScalingUtils.scaledSmallSpacingFactor),
        Row(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            Expanded(
              child: FadingMessages(
                messages: _getTimeBasedMessages(),
                textStyle: GoogleFonts.poppins(
                  fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                  color: const Color.fromARGB(255, 64, 63, 63),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  List<String> _getTimeBasedMessages() {
    final now = DateTime.now();
    final hour = now.hour;

    if (hour >= 5 && hour < 12) {
      return [
        'May your day be penuh dengan rezeki!',
        'Semoga hari kamu ceria dan penuh barakah.',
        'Have a wonderful morning!',
        'Start your day with positivity and energy!',
        'Assalamualaikum warahmatullahi wabarakatuh!',
        'Salam sejahtera! Enjoy your morning penuh kebaikan.',
        'Good morning! Time for a healthy breakfast',
        'Rise and shine! May your morning be productive',
      ];
    } else if (hour >= 12 && hour < 17) {
      return [
        'Hope you\'re having a great afternoon!',
        'Semoga petang kamu penuh keberkatan.',
        'Stay energized for the rest of the day!',
        'Perfect time for a lunch break!',
        'Afternoon blessings to you!',
        'Keep up the good work this afternoon!',
        'May your afternoon be productive and joyful',
        'Take a moment to relax and recharge',
      ];
    } else if (hour >= 17 && hour < 21) {
      return [
        'Hope you had a wonderful day!',
        'Semoga malam kamu tenang dan damai.',
        'Time to unwind and relax this evening',
        'Evening blessings and peace to you',
        'Reflect on the day\'s achievements',
        'Perfect time for dinner with loved ones',
        'May your evening be peaceful and relaxing',
        'Enjoy your evening moments',
      ];
    } else {
      return [
        'Wishing you a peaceful night\'s sleep',
        'Semoga tidur kamu nyenyak dan penuh mimpi indah.',
        'Rest well and recharge for tomorrow',
        'Sweet dreams and good night!',
        'May your night be calm and restful',
        'Time to power down and get some rest',
        'Sleep tight and wake up refreshed',
        'Good night! Allah protect you through the night',
      ];
    }
  }

  Widget _buildLoadingGreeting(BoxConstraints constraints) {
    final screenWidth = ScalingUtils.screenWidth;

    return SizedBox(
      height: screenWidth * 0.05, // 5% of screen width for height
      child: Text(
        'Loading...',
        style: GoogleFonts.poppins(
          fontSize: ScalingUtils.getResponsiveFontSize(
            28.0,
            minSize: 20.0,
            maxSize: 36.0,
          ),
          fontWeight: FontWeight.w500,
          color: Colors.grey[300],
        ),
      ),
    );
  }

  Widget _buildFeaturedMealCard(BoxConstraints constraints) {
    final screenWidth = ScalingUtils.screenWidth;
    final screenHeight = ScalingUtils.screenHeight;

    // Responsive image sizing with 1:1 aspect ratio
    final imageWidth = screenWidth * ScalingUtils.scaledImageWidthFactor;
    final imageHeight = imageWidth; // 1:1 aspect ratio

    // Ensure we always have at least one image
    final currentImage = _featuredImages.isNotEmpty
        ? _featuredImages[_currentImageIndex]
        : 'assets/img/centre_meal_draft.png';

    return Container(
      width: imageWidth,
      decoration: BoxDecoration(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: screenHeight * ScalingUtils.scaledExtraLargeSpacingFactor,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Image with swipe gesture detection
            GestureDetector(
              onHorizontalDragEnd: (details) {
                // Swipe right to go to previous image
                if (details.primaryVelocity! > 0) {
                  _previousImage();
                }
                // Swipe left to go to next image
                else if (details.primaryVelocity! < 0) {
                  _nextImage();
                }
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Responsive image container
                  Container(
                    width: imageWidth,
                    height: imageHeight,
                    decoration: BoxDecoration(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: _isBase64Image(currentImage)
                          ? _buildBase64Image(currentImage, constraints)
                          : currentImage.startsWith('http')
                          ? _buildFirebaseStorageImage(
                              currentImage,
                              constraints,
                            )
                          : Image.asset(
                              currentImage,
                              key: ValueKey<String>(currentImage),
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) {
                                logger.e('Error loading asset image: $error');
                                return _buildFallbackImage(constraints);
                              },
                            ),
                    ),
                  ),

                  // Swipe hint overlay (only show if multiple images)
                  if (_featuredImages.length > 1)
                    Positioned(
                      bottom:
                          imageHeight *
                          ScalingUtils.scaledSwipeHintPositionFactor,
                      child: Container(
                        padding: EdgeInsets.symmetric(
                          horizontal:
                              imageWidth *
                              ScalingUtils.scaledSwipeHintPaddingHorizontal,
                          vertical:
                              imageHeight *
                              ScalingUtils.scaledSwipeHintPaddingVertical,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.6),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Text(
                          'Swipe to navigate',
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontSize: ScalingUtils.getResponsiveFontSize(
                              14.0,
                              minSize: 10.0,
                              maxSize: 16.0,
                            ),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Image indicator dots - only show if multiple images
            if (_featuredImages.length > 1) ...[
              SizedBox(
                height: screenHeight * ScalingUtils.scaledLargeSpacingFactor,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_featuredImages.length, (index) {
                  return Container(
                    width: screenWidth * ScalingUtils.scaledDotSizeFactor,
                    height: screenWidth * ScalingUtils.scaledDotSizeFactor,
                    margin: EdgeInsets.symmetric(
                      horizontal:
                          screenWidth * ScalingUtils.scaledDotSpacingFactor,
                    ),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _currentImageIndex == index
                          ? Colors.black
                          : Colors.grey.withOpacity(0.5),
                    ),
                  );
                }),
              ),
            ],

            SizedBox(
              height: screenHeight * ScalingUtils.scaledLargeSpacingFactor,
            ),
            Text(
              "This month's special voted by you!",
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                fontWeight: FontWeight.w600,
                color: const Color.fromARGB(221, 45, 45, 45),
              ),
            ),
            SizedBox(
              height: screenHeight * ScalingUtils.scaledMediumSpacingFactor,
            ),
            Text(
              "10% Discount on Meal A",
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(18.0),
                fontWeight: FontWeight.w600,
                color: const Color.fromARGB(221, 60, 60, 60),
              ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isBase64Image(String imageData) {
    // Check if it's a Base64 string (long string that doesn't start with http or assets)
    return imageData.length > 100 &&
        !imageData.startsWith('http') &&
        !imageData.startsWith('assets/');
  }

  // Cache for downloaded Firebase Storage image bytes
  static final Map<String, Uint8List> _imageCache = {};

  // Downloads the image through Firebase Storage SDK (auto-attaches App Check token)
  Future<Uint8List?> _fetchFirebaseStorageImage(String url) async {
    if (_imageCache.containsKey(url)) return _imageCache[url];
    try {
      final ref = FirebaseStorage.instance.refFromURL(url);
      final bytes = await ref.getData(5 * 1024 * 1024); // max 5 MB
      if (bytes != null) _imageCache[url] = bytes;
      return bytes;
    } catch (e) {
      logger.e('Firebase Storage fetch error: $e');
      return null;
    }
  }

  Widget _buildFirebaseStorageImage(String url, BoxConstraints constraints) {
    final imageWidth =
        ScalingUtils.screenWidth * ScalingUtils.scaledImageWidthFactor;
    final imageHeight = imageWidth;
    return FutureBuilder<Uint8List?>(
      key: ValueKey<String>(url),
      future: _fetchFirebaseStorageImage(url),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            width: imageWidth,
            height: imageHeight,
            color: Colors.grey[200],
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasData && snapshot.data != null) {
          return Image.memory(
            snapshot.data!,
            fit: BoxFit.cover,
            width: imageWidth,
            height: imageHeight,
            errorBuilder: (context, error, stackTrace) {
              logger.e('Error rendering Firebase Storage image: $error');
              return _buildFallbackImage(constraints);
            },
          );
        }
        logger.e('Failed to load Firebase Storage image: $url');
        return _buildFallbackImage(constraints);
      },
    );
  }

  Widget _buildBase64Image(String base64Image, BoxConstraints constraints) {
    try {
      return Image.memory(
        base64Decode(base64Image),
        key: ValueKey<String>(base64Image),
        fit: BoxFit.cover,
        width: constraints.maxWidth * 0.9,
        height: constraints.maxWidth * 0.9,
        errorBuilder: (context, error, stackTrace) {
          logger.e('Error decoding Base64 image: $error');
          return _buildFallbackImage(constraints);
        },
      );
    } catch (e) {
      logger.e('Exception decoding Base64: $e');
      return _buildFallbackImage(constraints);
    }
  }

  Widget _buildFallbackImage(BoxConstraints constraints) {
    final screenWidth = ScalingUtils.screenWidth;
    final imageWidth = screenWidth * ScalingUtils.scaledImageWidthFactor;
    final imageHeight = imageWidth;

    return Container(
      width: imageWidth,
      height: imageHeight,
      decoration: BoxDecoration(
        color: Colors.grey[200],
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.photo,
            size: imageWidth * ScalingUtils.scaledIconSizeFactor,
            color: Colors.grey[400],
          ),
          SizedBox(height: imageHeight * ScalingUtils.scaledLargeSpacingFactor),
          Text(
            'Image not available',
            style: GoogleFonts.poppins(
              color: Colors.grey[500],
              fontSize: ScalingUtils.getResponsiveFontSize(
                16.0,
                minSize: 12.0,
                maxSize: 18.0,
              ),
            ),
          ),
          SizedBox(
            height: imageHeight * ScalingUtils.scaledMediumSpacingFactor,
          ),
          Text(
            'Recommended aspect ratio: 4:3',
            style: GoogleFonts.poppins(
              color: Colors.grey[400],
              fontSize: ScalingUtils.getResponsiveFontSize(
                12.0,
                minSize: 10.0,
                maxSize: 14.0,
              ),
            ),
          ),
          Text(
            'Width: ${imageWidth.toInt()}px, Height: ${imageHeight.toInt()}px',
            style: GoogleFonts.poppins(
              color: Colors.grey[400],
              fontSize: ScalingUtils.getResponsiveFontSize(
                10.0,
                minSize: 8.0,
                maxSize: 12.0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavigationButtons(BoxConstraints constraints) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Transform.translate(
          offset: Offset(
            -ScalingUtils.screenWidth * 0.02 * ScalingUtils.scalingFactor,
            0.2,
          ),
          child: InteractableBox(
            onItemAdded: widget.onItemAdded,
            onNavigate: widget.onNavigate,
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The nutribar will now handle its own scaling initialization
            InteractableBoxADi(onNavigate: widget.onNavigate),
            SizedBox(
              height:
                  ScalingUtils.screenHeight *
                  ScalingUtils.scaledLargeSpacingFactor,
            ),
            InteractableBoxAD(onNavigate: widget.onNavigate),
          ],
        ),
      ],
    );
  }
}
