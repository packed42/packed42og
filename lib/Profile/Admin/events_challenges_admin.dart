// events_challenges_admin.dart
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';

class EventsChallengesAdmin extends StatefulWidget {
  const EventsChallengesAdmin({super.key});

  @override
  State<EventsChallengesAdmin> createState() => _EventsChallengesAdminState();
}

class _EventsChallengesAdminState extends State<EventsChallengesAdmin> {
  int _selectedTab = 0;
  final List<String> _tabs = ['Events', 'Challenges'];
  final ImagePicker _imagePicker = ImagePicker();

  // Event category placeholders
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

  // 'all' | 'active' | 'expired'
  String _challengeFilter = 'all';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Manage Events & Challenges'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          // Tab Selection
          Container(
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
            ),
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(4),
            child: Row(
              children: [
                for (int i = 0; i < _tabs.length; i++)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _selectedTab = i),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: _selectedTab == i
                              ? Colors.blue
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          _tabs[i],
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: _selectedTab == i
                                ? Colors.white
                                : Colors.grey[600],
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Add New Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _selectedTab == 0
                        ? _showAddEditEventDialog(context)
                        : _showAddEditChallengeDialog(context),
                    icon: const Icon(Icons.add, size: 20),
                    label: Text(
                      'Add New ${_tabs[_selectedTab].substring(0, _tabs[_selectedTab].length - 1)}',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Content based on selected tab
          Expanded(
            child: _selectedTab == 0
                ? _buildEventsList()
                : _buildChallengesList(),
          ),
        ],
      ),
    );
  }

  Widget _buildEventsList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('events')
          .orderBy('date')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final events = snapshot.data!.docs;

        if (events.isEmpty) {
          return const Center(
            child: Text(
              'No events found',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: events.length,
          itemBuilder: (context, index) {
            final event = events[index];
            final data = event.data() as Map<String, dynamic>;

            return _buildEventCard(event.id, data);
          },
        );
      },
    );
  }

  Widget _buildChallengesList() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('challenges')
          .orderBy('endDate')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final allDocs = snapshot.data!.docs;
        final now = DateTime.now();

        final activeCount = allDocs.where((doc) {
          final d = doc.data() as Map<String, dynamic>;
          return !(d['endDate'] as Timestamp).toDate().isBefore(now);
        }).length;
        final expiredCount = allDocs.length - activeCount;

        final filtered = allDocs.where((doc) {
          final d = doc.data() as Map<String, dynamic>;
          final expired = (d['endDate'] as Timestamp).toDate().isBefore(now);
          if (_challengeFilter == 'active') return !expired;
          if (_challengeFilter == 'expired') return expired;
          return true;
        }).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Filter chips ──────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  _buildFilterChip('All', 'all', allDocs.length),
                  const SizedBox(width: 8),
                  _buildFilterChip('Active', 'active', activeCount),
                  const SizedBox(width: 8),
                  _buildFilterChip('Expired', 'expired', expiredCount),
                ],
              ),
            ),

            // ── List ──────────────────────────────────────────────
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.emoji_events_outlined,
                            size: 52,
                            color: Colors.grey[300],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _challengeFilter == 'all'
                                ? 'No challenges yet'
                                : 'No ${_challengeFilter} challenges',
                            style: TextStyle(
                              fontSize: 15,
                              color: Colors.grey[500],
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final doc = filtered[index];
                        final data = doc.data() as Map<String, dynamic>;
                        return _buildChallengeCard(doc.id, data);
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildFilterChip(String label, String value, int count) {
    final isSelected = _challengeFilter == value;
    return GestureDetector(
      onTap: () => setState(() => _challengeFilter = value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected ? Colors.blue : Colors.grey[100],
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? Colors.blue : Colors.grey[300]!,
          ),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: isSelected ? Colors.white : Colors.grey[600],
          ),
        ),
      ),
    );
  }

  Widget _buildEventCard(String id, Map<String, dynamic> data) {
    final date = (data['date'] as Timestamp).toDate();
    final isPast = date.isBefore(DateTime.now());
    final currentParticipants = data['participants'] ?? 0;
    final maxParticipants = data['maxParticipants'] ?? 1;
    final category = data['category'] ?? 'Other';
    final imageUrl = data['imageUrl'] ?? _getEventPlaceholder(category);
    final isLocalImage = imageUrl.startsWith('/');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image Header with Status Badges
          Stack(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(16),
                  topRight: Radius.circular(16),
                ),
                child: Container(
                  height: 160,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    image: DecorationImage(
                      image: isLocalImage
                          ? FileImage(File(imageUrl)) as ImageProvider
                          : NetworkImage(imageUrl),
                      fit: BoxFit.cover,
                    ),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black.withOpacity(0.6),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Status badges on image
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: _getCategoryColor(category),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        category.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    const Spacer(),
                    if (isPast)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.grey.withOpacity(0.8),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'PAST',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

          // Event Details
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title
                Text(
                  data['title'] ?? 'No Title',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Colors.black,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),

                // Description
                Text(
                  data['description'] ?? 'No description',
                  style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 16),

                // Details Row
                _buildEventDetailRow(
                  Icons.calendar_today,
                  DateFormat('EEE, MMM dd').format(date),
                ),
                _buildEventDetailRow(Icons.access_time, data['time'] ?? 'TBA'),
                _buildEventDetailRow(
                  Icons.location_on,
                  data['location'] ?? 'TBA',
                ),
                _buildEventDetailRow(Icons.person, data['organizer'] ?? 'TBA'),
                const SizedBox(height: 16),

                // Participants and Progress
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$currentParticipants/$maxParticipants participants',
                      style: TextStyle(fontSize: 14, color: Colors.grey[700]),
                    ),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(
                      value: currentParticipants / maxParticipants,
                      backgroundColor: Colors.grey[200],
                      color: currentParticipants >= maxParticipants
                          ? Colors.red
                          : Colors.green,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Admin Actions
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.edit, size: 18),
                        label: const Text('Edit'),
                        onPressed: () => _showAddEditEventDialog(
                          context,
                          id: id,
                          data: data,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        icon: const Icon(Icons.delete, size: 18),
                        label: const Text('Delete'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => _showDeleteDialog(
                          id,
                          true,
                          data['title'] ?? 'Untitled Event',
                        ),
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

  // ── Compact admin management tile for a challenge ──────────────
  Widget _buildChallengeCard(String id, Map<String, dynamic> data) {
    final endDate = (data['endDate'] as Timestamp).toDate();
    final isExpired = endDate.isBefore(DateTime.now());
    final daysLeft = endDate.difference(DateTime.now()).inDays;
    final color = _parseColor(data['color']) ?? Colors.blue;
    final iconData = _getIconData(data['icon'] ?? 'restaurant');
    final participants = data['participants'] ?? 0;
    final progress = (data['progress'] ?? 0.0).toDouble().clamp(0.0, 1.0);
    final reward = data['reward'] as String?;
    final tileColor = isExpired ? Colors.grey : color;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.hardEdge,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left colour indicator strip
            Container(width: 5, color: tileColor),

            // Main content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Title row ───────────────────────────────
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: tileColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(iconData, color: tileColor, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            data['title'] ?? 'No Title',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Status badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isExpired
                                ? Colors.grey.shade200
                                : daysLeft <= 3
                                ? Colors.orange.shade100
                                : Colors.green.shade100,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            isExpired ? 'EXPIRED' : '$daysLeft d left',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isExpired
                                  ? Colors.grey.shade600
                                  : daysLeft <= 3
                                  ? Colors.orange.shade800
                                  : Colors.green.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),

                    // ── Description ─────────────────────────────
                    if ((data['description'] as String?)?.isNotEmpty ==
                        true) ...[
                      const SizedBox(height: 4),
                      Text(
                        data['description'],
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    const SizedBox(height: 8),

                    // ── Stats row ────────────────────────────────
                    Row(
                      children: [
                        Icon(
                          Icons.people_outline,
                          size: 13,
                          color: Colors.grey[500],
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '$participants',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey[600],
                          ),
                        ),
                        if (reward != null && reward.isNotEmpty) ...[
                          const SizedBox(width: 10),
                          Icon(
                            Icons.emoji_events_outlined,
                            size: 13,
                            color: Colors.orange[400],
                          ),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              reward,
                              style: TextStyle(
                                fontSize: 11,
                                color: Colors.orange[600],
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ] else
                          const Spacer(),
                      ],
                    ),

                    // ── Progress bar ─────────────────────────────
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: progress,
                      backgroundColor: Colors.grey[200],
                      color: tileColor,
                      borderRadius: BorderRadius.circular(4),
                      minHeight: 4,
                    ),

                    // ── Action buttons ───────────────────────────
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text('Edit'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: Colors.blue[700],
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () => _showAddEditChallengeDialog(
                            context,
                            id: id,
                            data: data,
                          ),
                        ),
                        const SizedBox(width: 4),
                        TextButton.icon(
                          icon: const Icon(Icons.delete_outline, size: 15),
                          label: const Text('Delete'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            foregroundColor: Colors.red[600],
                            textStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () => _showDeleteDialog(
                            id,
                            false,
                            data['title'] ?? 'Untitled Challenge',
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
    );
  }

  Widget _buildEventDetailRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: Colors.grey[600]),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, color: Colors.grey[700]),
            ),
          ),
        ],
      ),
    );
  }

  // ===================== EVENT-SPECIFIC DIALOG =====================
  void _showAddEditEventDialog(
    BuildContext context, {
    String? id,
    Map<String, dynamic>? data,
  }) {
    final isEdit = id != null;

    // Controllers for event form fields
    final titleController = TextEditingController(text: data?['title'] ?? '');
    final descriptionController = TextEditingController(
      text: data?['description'] ?? '',
    );
    final locationController = TextEditingController(
      text: data?['location'] ?? '',
    );
    final timeController = TextEditingController(
      text: data?['time'] ?? '19:00',
    );
    final organizerController = TextEditingController(
      text: data?['organizer'] ?? '',
    );
    final maxParticipantsController = TextEditingController(
      text: data?['maxParticipants']?.toString() ?? '50',
    );
    final participantsController = TextEditingController(
      text: data?['participants']?.toString() ?? '0',
    );

    DateTime selectedDate = data?['date'] != null
        ? (data!['date'] as Timestamp).toDate()
        : DateTime.now().add(const Duration(days: 7));

    String selectedCategory = data?['category'] ?? 'Workshop';
    String? imageUrl = data?['imageUrl'];
    File? selectedImage;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text('${isEdit ? 'Edit' : 'Add New'} Event'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Image Upload Section
                  _buildImageUploadSection(
                    imageUrl: imageUrl,
                    selectedImage: selectedImage,
                    onImageSelected: (File? image) {
                      setState(() => selectedImage = image);
                    },
                  ),
                  const SizedBox(height: 16),

                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Event Title*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: descriptionController,
                    decoration: const InputDecoration(
                      labelText: 'Description*',
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Event Date*'),
                            const SizedBox(height: 4),
                            GestureDetector(
                              onTap: () async {
                                final date = await showDatePicker(
                                  context: context,
                                  initialDate: selectedDate,
                                  firstDate: DateTime.now(),
                                  lastDate: DateTime.now().add(
                                    const Duration(days: 365),
                                  ),
                                );
                                if (date != null) {
                                  setState(() => selectedDate = date);
                                }
                              },
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  border: Border.all(color: Colors.grey),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.calendar_today, size: 20),
                                    const SizedBox(width: 8),
                                    Text(
                                      DateFormat(
                                        'EEE, MMM dd, yyyy',
                                      ).format(selectedDate),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: timeController,
                    decoration: const InputDecoration(
                      labelText: 'Time (e.g., 19:00)*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: locationController,
                    decoration: const InputDecoration(
                      labelText: 'Location*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: organizerController,
                    decoration: const InputDecoration(
                      labelText: 'Organizer*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCategory,
                    items: <DropdownMenuItem<String>>[
                      DropdownMenuItem<String>(
                        value: 'Workshop',
                        child: Row(
                          children: [
                            Icon(
                              Icons.work,
                              color: _getCategoryColor('Workshop'),
                            ),
                            const SizedBox(width: 8),
                            const Text('Workshop'),
                          ],
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'Fitness',
                        child: Row(
                          children: [
                            Icon(
                              Icons.fitness_center,
                              color: _getCategoryColor('Fitness'),
                            ),
                            const SizedBox(width: 8),
                            const Text('Fitness'),
                          ],
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'Cooking',
                        child: Row(
                          children: [
                            Icon(
                              Icons.restaurant,
                              color: _getCategoryColor('Cooking'),
                            ),
                            const SizedBox(width: 8),
                            const Text('Cooking'),
                          ],
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'Wellness',
                        child: Row(
                          children: [
                            Icon(
                              Icons.self_improvement,
                              color: _getCategoryColor('Wellness'),
                            ),
                            const SizedBox(width: 8),
                            const Text('Wellness'),
                          ],
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'Social',
                        child: Row(
                          children: [
                            Icon(
                              Icons.people,
                              color: _getCategoryColor('Social'),
                            ),
                            const SizedBox(width: 8),
                            const Text('Social'),
                          ],
                        ),
                      ),
                      DropdownMenuItem<String>(
                        value: 'Educational',
                        child: Row(
                          children: [
                            Icon(
                              Icons.school,
                              color: _getCategoryColor('Educational'),
                            ),
                            const SizedBox(width: 8),
                            const Text('Educational'),
                          ],
                        ),
                      ),
                    ],
                    onChanged: (String? value) {
                      if (value != null) {
                        setState(() => selectedCategory = value);
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Category*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxParticipantsController,
                          decoration: const InputDecoration(
                            labelText: 'Max Participants*',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextField(
                          controller: participantsController,
                          decoration: const InputDecoration(
                            labelText: 'Current Participants',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '* Required fields',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  // Validate required fields
                  if (titleController.text.isEmpty ||
                      descriptionController.text.isEmpty ||
                      timeController.text.isEmpty ||
                      locationController.text.isEmpty ||
                      organizerController.text.isEmpty ||
                      maxParticipantsController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Please fill in all required fields'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  final maxParticipants = int.tryParse(
                    maxParticipantsController.text,
                  );
                  if (maxParticipants == null || maxParticipants <= 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Max participants must be a positive number',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  final participants =
                      int.tryParse(participantsController.text) ?? 0;
                  if (participants < 0 || participants > maxParticipants) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Participants must be between 0 and max participants',
                        ),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  await _saveEvent(
                    isEdit: isEdit,
                    id: id,
                    title: titleController.text,
                    description: descriptionController.text,
                    date: selectedDate,
                    time: timeController.text,
                    location: locationController.text,
                    organizer: organizerController.text,
                    category: selectedCategory,
                    maxParticipants: maxParticipants,
                    participants: participants,
                    selectedImage: selectedImage,
                    existingImageUrl: imageUrl,
                  );
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
                child: Text(
                  isEdit ? 'Update Event' : 'Create Event',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // ===================== CHALLENGE-SPECIFIC DIALOG =====================
  void _showAddEditChallengeDialog(
    BuildContext context, {
    String? id,
    Map<String, dynamic>? data,
  }) {
    final isEdit = id != null;

    final titleController = TextEditingController(text: data?['title'] ?? '');
    final descriptionController = TextEditingController(
      text: data?['description'] ?? '',
    );
    final rewardController = TextEditingController(text: data?['reward'] ?? '');
    final maxParticipantsController = TextEditingController(
      text: data?['maxParticipants']?.toString() ?? '100',
    );
    final participantsController = TextEditingController(
      text: data?['participants']?.toString() ?? '0',
    );
    final progressController = TextEditingController(
      text: (data?['progress'] ?? 0.0).toString(),
    );

    DateTime selectedEndDate = data?['endDate'] != null
        ? (data!['endDate'] as Timestamp).toDate()
        : DateTime.now().add(const Duration(days: 30));

    String selectedIcon = data?['icon'] ?? 'restaurant';
    Color selectedColor = _parseColor(data?['color']) ?? Colors.blue;
    String? imageUrl = data?['imageUrl'];
    File? selectedImage;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          return AlertDialog(
            title: Text('${isEdit ? 'Edit' : 'Add New'} Challenge'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildImageUploadSection(
                    imageUrl: imageUrl,
                    selectedImage: selectedImage,
                    onImageSelected: (File? image) {
                      setState(() => selectedImage = image);
                    },
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: titleController,
                    decoration: const InputDecoration(
                      labelText: 'Challenge Title*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: descriptionController,
                    decoration: const InputDecoration(
                      labelText: 'Description*',
                      border: OutlineInputBorder(),
                    ),
                    maxLines: 3,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: rewardController,
                    decoration: const InputDecoration(
                      labelText: 'Reward/Badge*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('End Date*'),
                      const SizedBox(height: 4),
                      GestureDetector(
                        onTap: () async {
                          final date = await showDatePicker(
                            context: context,
                            initialDate: selectedEndDate,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (date != null) {
                            setState(() => selectedEndDate = date);
                          }
                        },
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                DateFormat(
                                  'MMM dd, yyyy',
                                ).format(selectedEndDate),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedIcon,
                    items: const [
                      DropdownMenuItem(
                        value: 'restaurant',
                        child: Row(
                          children: [
                            Icon(Icons.restaurant, size: 20),
                            SizedBox(width: 8),
                            Text('Nutrition'),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'fitness_center',
                        child: Row(
                          children: [
                            Icon(Icons.fitness_center, size: 20),
                            SizedBox(width: 8),
                            Text('Fitness'),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'local_drink',
                        child: Row(
                          children: [
                            Icon(Icons.local_drink, size: 20),
                            SizedBox(width: 8),
                            Text('Hydration'),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'nightlight_round',
                        child: Row(
                          children: [
                            Icon(Icons.nightlight_round, size: 20),
                            SizedBox(width: 8),
                            Text('Sleep'),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'emoji_events',
                        child: Row(
                          children: [
                            Icon(Icons.emoji_events, size: 20),
                            SizedBox(width: 8),
                            Text('Achievement'),
                          ],
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'directions_run',
                        child: Row(
                          children: [
                            Icon(Icons.directions_run, size: 20),
                            SizedBox(width: 8),
                            Text('Activity'),
                          ],
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => selectedIcon = value);
                    },
                    decoration: const InputDecoration(
                      labelText: 'Challenge Type*',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Theme Color*'),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          _buildColorOption(
                            Colors.blue,
                            selectedColor,
                            () => setState(() => selectedColor = Colors.blue),
                          ),
                          _buildColorOption(
                            Colors.green,
                            selectedColor,
                            () => setState(() => selectedColor = Colors.green),
                          ),
                          _buildColorOption(
                            Colors.orange,
                            selectedColor,
                            () => setState(() => selectedColor = Colors.orange),
                          ),
                          _buildColorOption(
                            Colors.purple,
                            selectedColor,
                            () => setState(() => selectedColor = Colors.purple),
                          ),
                          _buildColorOption(
                            Colors.red,
                            selectedColor,
                            () => setState(() => selectedColor = Colors.red),
                          ),
                          _buildColorOption(
                            Colors.teal,
                            selectedColor,
                            () => setState(() => selectedColor = Colors.teal),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: maxParticipantsController,
                          decoration: const InputDecoration(
                            labelText: 'Max Participants*',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextField(
                          controller: participantsController,
                          decoration: const InputDecoration(
                            labelText: 'Current Participants',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: progressController,
                    decoration: const InputDecoration(
                      labelText: 'Progress (0.0 - 1.0)*',
                      border: OutlineInputBorder(),
                      helperText: 'Enter a value between 0.0 and 1.0',
                    ),
                    keyboardType: TextInputType.number,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '* Required fields',
                    style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  if (titleController.text.isEmpty ||
                      descriptionController.text.isEmpty ||
                      rewardController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Please fill in all required fields'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  final progress =
                      double.tryParse(progressController.text) ?? 0.0;
                  if (progress < 0.0 || progress > 1.0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Progress must be between 0.0 and 1.0'),
                        backgroundColor: Colors.red,
                      ),
                    );
                    return;
                  }

                  await _saveChallenge(
                    isEdit: isEdit,
                    id: id,
                    title: titleController.text,
                    description: descriptionController.text,
                    reward: rewardController.text,
                    endDate: selectedEndDate,
                    icon: selectedIcon,
                    color: selectedColor,
                    maxParticipants:
                        int.tryParse(maxParticipantsController.text) ?? 100,
                    participants:
                        int.tryParse(participantsController.text) ?? 0,
                    progress: progress,
                    selectedImage: selectedImage,
                    existingImageUrl: imageUrl,
                  );
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                child: Text(
                  isEdit ? 'Update Challenge' : 'Create Challenge',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildImageUploadSection({
    required String? imageUrl,
    required File? selectedImage,
    required Function(File?) onImageSelected,
  }) {
    final isLocalImage = imageUrl?.startsWith('/') ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Image',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),

        if (imageUrl != null && selectedImage == null)
          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              image: DecorationImage(
                image: isLocalImage
                    ? FileImage(File(imageUrl)) as ImageProvider
                    : NetworkImage(imageUrl),
                fit: BoxFit.cover,
              ),
            ),
          ),

        if (selectedImage != null)
          Container(
            height: 120,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              image: DecorationImage(
                image: FileImage(selectedImage),
                fit: BoxFit.cover,
              ),
            ),
          ),

        const SizedBox(height: 8),

        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_library),
                label: const Text('Gallery'),
                onPressed: () =>
                    _pickImage(ImageSource.gallery, onImageSelected),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.photo_camera),
                label: const Text('Camera'),
                onPressed: () =>
                    _pickImage(ImageSource.camera, onImageSelected),
              ),
            ),
          ],
        ),

        if (imageUrl != null || selectedImage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.delete, color: Colors.red),
              label: const Text(
                'Remove Image',
                style: TextStyle(color: Colors.red),
              ),
              onPressed: () => onImageSelected(null),
            ),
          ),
      ],
    );
  }

  Future<void> _pickImage(
    ImageSource source,
    Function(File?) onImageSelected,
  ) async {
    try {
      final XFile? pickedFile = await _imagePicker.pickImage(source: source);
      if (pickedFile != null) {
        onImageSelected(File(pickedFile.path));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  /// Uploads [image] to Firebase Storage under [folder]/{timestamp}.jpg
  /// and returns the public download URL, or null on failure.
  Future<String?> _uploadImageToStorage(File image, String folder) async {
    try {
      final fileName = '$folder/${DateTime.now().millisecondsSinceEpoch}.jpg';
      final ref = FirebaseStorage.instance.ref().child(fileName);
      final snapshot = await ref.putFile(image);
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Image upload failed: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
      return null;
    }
  }

  Widget _buildColorOption(
    Color color,
    Color selectedColor,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
          border: selectedColor.value == color.value
              ? Border.all(color: Colors.white, width: 3)
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveEvent({
    required bool isEdit,
    String? id,
    required String title,
    required String description,
    required DateTime date,
    required String time,
    required String location,
    required String organizer,
    required String category,
    required int maxParticipants,
    required int participants,
    File? selectedImage,
    String? existingImageUrl,
  }) async {
    try {
      String? imageUrl = existingImageUrl;

      // Upload image to Firebase Storage
      if (selectedImage != null) {
        final uploaded = await _uploadImageToStorage(
          selectedImage,
          'event_images',
        );
        if (uploaded != null) {
          imageUrl = uploaded;
        }
      }

      if (imageUrl == null && !isEdit) {
        imageUrl = _getEventPlaceholder(category);
      }

      final data = <String, dynamic>{
        'title': title,
        'description': description,
        'date': Timestamp.fromDate(date),
        'time': time,
        'location': location,
        'organizer': organizer,
        'category': category,
        'maxParticipants': maxParticipants,
        'participants': participants,
        'joinedUsers': [],
        'updatedAt': FieldValue.serverTimestamp(),
        'eventStatus': 'Active',
      };

      if (imageUrl != null) {
        data['imageUrl'] = imageUrl;
      }

      if (isEdit) {
        await FirebaseFirestore.instance
            .collection('events')
            .doc(id)
            .update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();
        data['createdBy'] = 'admin';
        await FirebaseFirestore.instance.collection('events').add(data);
      }

      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Event ${isEdit ? 'updated' : 'created'} successfully!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      print('Save event error: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: ${e.toString()}'),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Future<void> _saveChallenge({
    required bool isEdit,
    String? id,
    required String title,
    required String description,
    required String reward,
    required DateTime endDate,
    required String icon,
    required Color color,
    required int maxParticipants,
    required int participants,
    required double progress,
    File? selectedImage,
    String? existingImageUrl,
  }) async {
    try {
      String? imageUrl = existingImageUrl;

      // Upload image to Firebase Storage
      if (selectedImage != null) {
        final uploaded = await _uploadImageToStorage(
          selectedImage,
          'challenge_images',
        );
        if (uploaded != null) {
          imageUrl = uploaded;
        }
      }

      final data = <String, dynamic>{
        'title': title,
        'description': description,
        'reward': reward,
        'endDate': Timestamp.fromDate(endDate),
        'icon': icon,
        'color': _colorToString(color),
        'maxParticipants': maxParticipants,
        'participants': participants,
        'progress': progress,
        'joinedUsers': [],
        'updatedAt': FieldValue.serverTimestamp(),
        'challengeStatus': 'Active',
      };

      if (imageUrl != null) {
        data['imageUrl'] = imageUrl;
      }

      if (isEdit) {
        await FirebaseFirestore.instance
            .collection('challenges')
            .doc(id)
            .update(data);
      } else {
        data['createdAt'] = FieldValue.serverTimestamp();
        data['createdBy'] = 'admin';
        await FirebaseFirestore.instance.collection('challenges').add(data);
      }

      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Challenge ${isEdit ? 'updated' : 'created'} successfully!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  void _showDeleteDialog(String id, bool isEvent, String title) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm Delete'),
        content: Text('Are you sure you want to delete "$title"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await _deleteItem(id, isEvent);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteItem(String id, bool isEvent) async {
    try {
      final collection = isEvent ? 'events' : 'challenges';
      await FirebaseFirestore.instance.collection(collection).doc(id).delete();

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${isEvent ? 'Event' : 'Challenge'} deleted successfully!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  IconData _getIconData(String iconName) {
    switch (iconName) {
      case 'restaurant':
        return Icons.restaurant;
      case 'fitness_center':
        return Icons.fitness_center;
      case 'local_drink':
        return Icons.local_drink;
      case 'nightlight_round':
        return Icons.nightlight_round;
      case 'emoji_events':
        return Icons.emoji_events;
      case 'directions_run':
        return Icons.directions_run;
      case 'self_improvement':
        return Icons.self_improvement;
      case 'monitor_heart':
        return Icons.monitor_heart;
      default:
        return Icons.help;
    }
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
        return Colors.grey;
    }
  }

  Color? _parseColor(dynamic colorData) {
    if (colorData == null) return null;
    if (colorData is String) {
      try {
        return Color(int.parse(colorData.replaceFirst('#', '0xFF')));
      } catch (e) {
        return null;
      }
    }
    return null;
  }

  String _colorToString(Color color) {
    return '#${color.value.toRadixString(16).padLeft(8, '0')}';
  }

  String _getEventPlaceholder(String category) {
    return _eventPlaceholders[category] ?? _eventPlaceholders['Workshop']!;
  }
}
