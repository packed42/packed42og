import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'dart:io';
import '../scaling_utils.dart';

class EventsPage extends StatefulWidget {
  const EventsPage({super.key});

  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final Map<String, String> _eventPlaceholders = {
    'Workshop':
        'https://images.unsplash.com/photo-1542744173-8e7e53415bb0?w=800&q=80',
    'Fitness':
        'https://images.unsplash.com/photo-1534438327276-14e5300c3a48?w=800&q=80',
    'Cooking':
        'https://images.unsplash.com/photo-1556909114-f6e7ad7d3136?w=800&q=80',
    'Wellness':
        'https://images.unsplash.com/photo-1506126613408-eca07ce68773?w=800&q=80',
    'Social':
        'https://images.unsplash.com/photo-1511578314322-379afb476865?w=800&q=80',
    'Educational':
        'https://images.unsplash.com/photo-1503676260728-1c00da094a0b?w=800&q=80',
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ScalingUtils.initializeWithContext(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: Text(
          'Community Events',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: ScalingUtils.getResponsiveFontSize(18),
          ),
        ),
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
      body: StreamBuilder<QuerySnapshot>(
        stream: _firestore
            .collection('events')
            .where(
              'date',
              isGreaterThanOrEqualTo: Timestamp.fromDate(DateTime.now()),
            )
            .orderBy('date')
            .limit(20)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: ScalingUtils.getResponsiveDimension(64),
                    color: Colors.red,
                  ),
                  SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
                  Text(
                    'Error loading events',
                    style: GoogleFonts.poppins(
                      fontSize: ScalingUtils.getResponsiveFontSize(16),
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final events = snapshot.data!.docs;

          return SingleChildScrollView(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Text(
                  'Upcoming Events',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(24),
                    fontWeight: FontWeight.bold,
                    color: const Color.fromARGB(255, 255, 120, 52),
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
                Text(
                  'Join community events to learn, connect, and grow together',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    color: Colors.grey[600],
                  ),
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(24)),

                // Events List
                if (events.isEmpty)
                  Center(
                    child: Column(
                      children: [
                        SizedBox(
                          height: ScalingUtils.getResponsiveDimension(40),
                        ),
                        Icon(
                          Icons.event_busy,
                          size: ScalingUtils.getResponsiveDimension(64),
                          color: Colors.grey[400],
                        ),
                        SizedBox(
                          height: ScalingUtils.getResponsiveDimension(16),
                        ),
                        Text(
                          'No upcoming events',
                          style: GoogleFonts.poppins(
                            fontSize: ScalingUtils.getResponsiveFontSize(16),
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...events.map((doc) {
                    final event = doc.data() as Map<String, dynamic>;
                    return _buildEventCard(doc.id, event);
                  }),

                SizedBox(height: ScalingUtils.getResponsiveDimension(24)),

                // Create Event Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _showCreateEventForm(),
                    icon: Icon(
                      Icons.add,
                      color: Colors.white,
                      size: ScalingUtils.getResponsiveDimension(20),
                    ),
                    label: Text(
                      'Suggest an Event',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        fontSize: ScalingUtils.getResponsiveFontSize(14),
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color.fromARGB(255, 255, 120, 52),
                      padding: EdgeInsets.symmetric(
                        vertical: ScalingUtils.getResponsiveDimension(16),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(12),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildEventCard(String eventId, Map<String, dynamic> event) {
    final date = (event['date'] as Timestamp).toDate();
    final daysUntil = date.difference(DateTime.now()).inDays;
    final isSoon = daysUntil <= 3;
    final currentParticipants = event['participants'] ?? 0;
    final maxParticipants = event['maxParticipants'] ?? 1;
    final isFull = currentParticipants >= maxParticipants;
    final userId = _auth.currentUser?.uid;
    final joinedUsers = List<String>.from(event['joinedUsers'] ?? []);
    final hasJoined = userId != null && joinedUsers.contains(userId);
    final category = event['category'] ?? 'Workshop';
    final imageUrl = event['imageUrl'] ?? _getEventPlaceholder(category);
    final isLocalImage = imageUrl.startsWith('/');

    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(
          ScalingUtils.getResponsiveDimension(16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.grey.withOpacity(0.2),
            spreadRadius: 1,
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image Header with Padding
          Padding(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(5)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                ScalingUtils.getResponsiveDimension(14),
              ),
              child: Container(
                height: ScalingUtils.getResponsiveDimension(200),
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color.fromARGB(
                    255,
                    255,
                    255,
                    255,
                  ).withOpacity(0.8),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    ScalingUtils.getResponsiveDimension(12),
                  ),
                  child: isLocalImage
                      ? Image.file(
                          File(imageUrl),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: _getCategoryColor(
                                category,
                              ).withOpacity(0.2),
                              child: Center(
                                child: Icon(
                                  Icons.event,
                                  size: ScalingUtils.getResponsiveDimension(50),
                                  color: _getCategoryColor(category),
                                ),
                              ),
                            );
                          },
                        )
                      : Image.network(
                          imageUrl,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              color: _getCategoryColor(
                                category,
                              ).withOpacity(0.1),
                              child: Center(
                                child: CircularProgressIndicator(
                                  value:
                                      loadingProgress.expectedTotalBytes != null
                                      ? loadingProgress.cumulativeBytesLoaded /
                                            loadingProgress.expectedTotalBytes!
                                      : null,
                                ),
                              ),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) {
                            return Container(
                              color: _getCategoryColor(
                                category,
                              ).withOpacity(0.2),
                              child: Center(
                                child: Icon(
                                  Icons.event,
                                  size: ScalingUtils.getResponsiveDimension(50),
                                  color: _getCategoryColor(category),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ),
            ),
          ),

          // Event Details (BELOW the image)
          Padding(
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category and Status Badges
                Row(
                  children: [
                    Container(
                      padding: EdgeInsets.symmetric(
                        horizontal: ScalingUtils.getResponsiveDimension(12),
                        vertical: ScalingUtils.getResponsiveDimension(6),
                      ),
                      decoration: BoxDecoration(
                        color: _getCategoryColor(category),
                        borderRadius: BorderRadius.circular(
                          ScalingUtils.getResponsiveDimension(20),
                        ),
                      ),
                      child: Text(
                        category.toUpperCase(),
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(10),
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (isSoon)
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(12),
                          vertical: ScalingUtils.getResponsiveDimension(6),
                        ),
                        decoration: BoxDecoration(
                          color: Colors.orange.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(20),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.access_time_filled,
                              size: ScalingUtils.getResponsiveDimension(12),
                              color: Colors.white,
                            ),
                            SizedBox(
                              width: ScalingUtils.getResponsiveDimension(4),
                            ),
                            Text(
                              'SOON',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  10,
                                ),
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (hasJoined)
                      Container(
                        margin: EdgeInsets.only(
                          left: ScalingUtils.getResponsiveDimension(8),
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(12),
                          vertical: ScalingUtils.getResponsiveDimension(6),
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(20),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle,
                              size: ScalingUtils.getResponsiveDimension(12),
                              color: Colors.white,
                            ),
                            SizedBox(
                              width: ScalingUtils.getResponsiveDimension(4),
                            ),
                            Text(
                              'JOINED',
                              style: GoogleFonts.poppins(
                                fontSize: ScalingUtils.getResponsiveFontSize(
                                  10,
                                ),
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(12)),

                // Event Title
                Text(
                  event['title'] ?? 'Untitled Event',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(22),
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8)),

                // Event Description
                Text(
                  event['description'] ?? 'No description available',
                  style: GoogleFonts.poppins(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    color: Colors.grey[700],
                    fontWeight: FontWeight.w400,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(12)),

                // Event Details Row
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today,
                      size: ScalingUtils.getResponsiveDimension(16),
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(6)),
                    Text(
                      DateFormat('EEE, MMM dd').format(date),
                      style: GoogleFonts.poppins(
                        fontSize: ScalingUtils.getResponsiveFontSize(12),
                        color: Colors.grey[700],
                      ),
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(16)),
                    Icon(
                      Icons.access_time,
                      size: ScalingUtils.getResponsiveDimension(16),
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(6)),
                    Expanded(
                      child: Text(
                        event['time'] ?? 'TBA',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12),
                          color: Colors.grey[700],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8)),

                Row(
                  children: [
                    Icon(
                      Icons.location_on,
                      size: ScalingUtils.getResponsiveDimension(16),
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(6)),
                    Expanded(
                      child: Text(
                        event['location'] ?? 'TBA',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12),
                          color: Colors.grey[700],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(8)),

                Row(
                  children: [
                    Icon(
                      Icons.person,
                      size: ScalingUtils.getResponsiveDimension(16),
                      color: Colors.grey[600],
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(6)),
                    Expanded(
                      child: Text(
                        event['organizer'] ?? 'TBA',
                        style: GoogleFonts.poppins(
                          fontSize: ScalingUtils.getResponsiveFontSize(12),
                          color: Colors.grey[700],
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                SizedBox(height: ScalingUtils.getResponsiveDimension(16)),

                // Participants and Action Button
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.people,
                                size: ScalingUtils.getResponsiveDimension(14),
                                color: Colors.grey[600],
                              ),
                              SizedBox(
                                width: ScalingUtils.getResponsiveDimension(4),
                              ),
                              Text(
                                '$currentParticipants/$maxParticipants participants',
                                style: GoogleFonts.poppins(
                                  fontSize: ScalingUtils.getResponsiveFontSize(
                                    12,
                                  ),
                                  color: Colors.grey[700],
                                ),
                              ),
                            ],
                          ),
                          SizedBox(
                            height: ScalingUtils.getResponsiveDimension(6),
                          ),
                          LinearProgressIndicator(
                            value: currentParticipants / maxParticipants,
                            backgroundColor: Colors.grey[200],
                            color: isFull
                                ? Colors.red
                                : hasJoined
                                ? Colors.green
                                : const Color.fromARGB(255, 255, 120, 52),
                            borderRadius: BorderRadius.circular(
                              ScalingUtils.getResponsiveDimension(4),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: ScalingUtils.getResponsiveDimension(12)),
                    ElevatedButton(
                      onPressed: isFull && !hasJoined
                          ? null
                          : () {
                              if (hasJoined) {
                                _leaveEvent(eventId, event);
                              } else {
                                _joinEvent(eventId, event);
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: hasJoined
                            ? Colors.grey[400]
                            : isFull
                            ? Colors.grey[400]
                            : const Color.fromARGB(255, 255, 120, 52),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            ScalingUtils.getResponsiveDimension(12),
                          ),
                        ),
                        padding: EdgeInsets.symmetric(
                          horizontal: ScalingUtils.getResponsiveDimension(20),
                          vertical: ScalingUtils.getResponsiveDimension(12),
                        ),
                        elevation: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            hasJoined
                                ? Icons.check_circle
                                : isFull
                                ? Icons.block
                                : Icons.add,
                            size: ScalingUtils.getResponsiveDimension(16),
                          ),
                          SizedBox(
                            width: ScalingUtils.getResponsiveDimension(6),
                          ),
                          Text(
                            hasJoined ? 'Joined' : (isFull ? 'Full' : 'Join'),
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              fontSize: ScalingUtils.getResponsiveFontSize(14),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _getEventPlaceholder(String category) {
    return _eventPlaceholders[category] ?? _eventPlaceholders['Workshop']!;
  }

  Color _getCategoryColor(String category) {
    switch (category.toLowerCase()) {
      case 'workshop':
        return Colors.blue;
      case 'fitness':
        return Colors.green;
      case 'cooking':
        return Colors.orange;
      case 'wellness':
        return Colors.purple;
      case 'social':
        return Colors.pink;
      case 'educational':
        return Colors.teal;
      default:
        return const Color.fromARGB(255, 255, 120, 52);
    }
  }

  Future<void> _joinEvent(String eventId, Map<String, dynamic> event) async {
    final user = _auth.currentUser;
    if (user == null) {
      _showAuthRequiredDialog();
      return;
    }

    final currentParticipants = event['participants'] ?? 0;
    final maxParticipants = event['maxParticipants'] ?? 1;

    if (currentParticipants >= maxParticipants) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('This event is already full'),
            backgroundColor: Colors.red,
          ),
        );
      }
      return;
    }

    try {
      await _firestore.collection('events').doc(eventId).update({
        'participants': FieldValue.increment(1),
        'joinedUsers': FieldValue.arrayUnion([user.uid]),
      });

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('joinedEvents')
          .doc(eventId)
          .set({
            'eventId': eventId,
            'joinedAt': FieldValue.serverTimestamp(),
            'title': event['title'],
            'date': event['date'],
          });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Successfully joined "${event['title'] ?? 'the event'}"!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to join event: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _leaveEvent(String eventId, Map<String, dynamic> event) async {
    final user = _auth.currentUser;
    if (user == null) return;

    try {
      await _firestore.collection('events').doc(eventId).update({
        'participants': FieldValue.increment(-1),
        'joinedUsers': FieldValue.arrayRemove([user.uid]),
      });

      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection('joinedEvents')
          .doc(eventId)
          .delete();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Left "${event['title'] ?? 'the event'}"'),
            backgroundColor: Colors.blue,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to leave event: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  void _showCreateEventForm() {
    final formKey = GlobalKey<FormState>();
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    final dateController = TextEditingController();
    final timeController = TextEditingController();
    final locationController = TextEditingController();
    final organizerController = TextEditingController();
    String selectedCategory = 'Workshop';
    final maxParticipantsController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Suggest an Event',
          style: GoogleFonts.poppins(
            fontSize: ScalingUtils.getResponsiveFontSize(18),
            fontWeight: FontWeight.w600,
          ),
        ),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: titleController,
                  decoration: const InputDecoration(
                    labelText: 'Event Title',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a title';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    border: OutlineInputBorder(),
                  ),
                  maxLines: 3,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a description';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedCategory,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                    border: OutlineInputBorder(),
                  ),
                  items:
                      [
                            'Workshop',
                            'Fitness',
                            'Cooking',
                            'Wellness',
                            'Social',
                            'Educational',
                          ]
                          .map(
                            (category) => DropdownMenuItem(
                              value: category,
                              child: Text(category),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    selectedCategory = value!;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: dateController,
                  decoration: const InputDecoration(
                    labelText: 'Date',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.calendar_today),
                  ),
                  readOnly: true,
                  onTap: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().add(const Duration(days: 1)),
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (date != null) {
                      dateController.text = DateFormat(
                        'yyyy-MM-dd',
                      ).format(date);
                    }
                  },
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please select a date';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: timeController,
                  decoration: const InputDecoration(
                    labelText: 'Time (e.g., 19:00 or 7:00 PM)',
                    border: OutlineInputBorder(),
                    suffixIcon: Icon(Icons.access_time),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a time';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: locationController,
                  decoration: const InputDecoration(
                    labelText: 'Location',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter a location';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: organizerController,
                  decoration: const InputDecoration(
                    labelText: 'Organizer Name',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter organizer name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: maxParticipantsController,
                  decoration: const InputDecoration(
                    labelText: 'Maximum Participants',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Please enter maximum participants';
                    }
                    if (int.tryParse(value) == null || int.parse(value) <= 0) {
                      return 'Please enter a valid number';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: GoogleFonts.poppins(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState!.validate()) {
                try {
                  final eventData = {
                    'title': titleController.text,
                    'description': descriptionController.text,
                    'category': selectedCategory,
                    'date': Timestamp.fromDate(
                      DateFormat('yyyy-MM-dd').parse(dateController.text),
                    ),
                    'time': timeController.text,
                    'location': locationController.text,
                    'organizer': organizerController.text,
                    'maxParticipants': int.parse(
                      maxParticipantsController.text,
                    ),
                    'participants': 0,
                    'joinedUsers': [],
                    'createdBy': _auth.currentUser?.uid ?? 'anonymous',
                    'createdAt': FieldValue.serverTimestamp(),
                    'status': 'pending',
                    'eventStatus': 'Pending',
                  };

                  await _firestore
                      .collection('eventSuggestions')
                      .add(eventData);

                  if (mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Event suggestion submitted! We\'ll review it soon.',
                        ),
                        backgroundColor: Colors.green,
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Failed to submit: $e'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color.fromARGB(255, 255, 120, 52),
            ),
            child: Text(
              'Submit',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontSize: ScalingUtils.getResponsiveFontSize(14),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAuthRequiredDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          'Authentication Required',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        content: Text(
          'Please sign in to join events.',
          style: GoogleFonts.poppins(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: GoogleFonts.poppins()),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              // Navigate to login page if you have one
              // Navigator.pushNamed(context, '/login');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color.fromARGB(255, 255, 120, 52),
            ),
            child: Text(
              'Sign In',
              style: GoogleFonts.poppins(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}
