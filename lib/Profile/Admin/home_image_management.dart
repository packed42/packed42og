import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:io';
import 'dart:convert';

class HomeImageManagement extends StatefulWidget {
  const HomeImageManagement({super.key});

  @override
  State<HomeImageManagement> createState() => _HomeImageManagementState();
}

class _HomeImageManagementState extends State<HomeImageManagement> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final CollectionReference _homeImagesCollection = FirebaseFirestore.instance
      .collection('home_images');

  List<Map<String, dynamic>> _images = [];
  bool _isLoading = true;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _loadImages();
  }

  Future<void> _loadImages() async {
    try {
      final querySnapshot = await _homeImagesCollection
          .orderBy('order', descending: false)
          .get();

      setState(() {
        _images = querySnapshot.docs.map((doc) {
          final data = doc.data() as Map<String, dynamic>;
          return {
            'id': doc.id,
            'imageBase64': data['imageBase64'] ?? '',
            'title': data['title'] ?? 'Untitled',
            'description': data['description'] ?? '',
            'isActive': data['isActive'] ?? true,
            'order': data['order'] ?? 0,
          };
        }).toList();
        _isLoading = false;
      });
    } catch (e) {
      print('Error loading images: $e');
      setState(() {
        _isLoading = false;
      });
      _showError('Failed to load images: $e');
    }
  }

  Future<void> _addImage() async {
    final ImagePicker picker = ImagePicker();
    final XFile? image = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 800,
      maxHeight: 800,
    );

    if (image == null) return;

    setState(() {
      _isUploading = true;
    });

    try {
      print('Processing image...');

      final File imageFile = File(image.path);

      if (!await imageFile.exists()) {
        throw Exception('Image file does not exist');
      }

      final fileSize = await imageFile.length();
      const maxSize = 1 * 1024 * 1024;

      if (fileSize > maxSize) {
        _showError(
          'Image is too large (${(fileSize / 1024 / 1024).toStringAsFixed(2)}MB). Please choose an image under 1MB.',
        );
        setState(() {
          _isUploading = false;
        });
        return;
      }

      final List<int> imageBytes = await imageFile.readAsBytes();
      final String base64Image = base64Encode(imageBytes);

      print('Image encoded to Base64 (${base64Image.length} characters)');

      final newImageRef = await _homeImagesCollection.add({
        'imageBase64': base64Image,
        'title': 'Featured Meal ${_images.length + 1}',
        'description': 'Special meal for home page',
        'isActive': true,
        'order': _images.length,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'fileSize': fileSize,
        'mimeType': 'image/jpeg',
      });

      print('Firestore document created: ${newImageRef.id}');

      await _loadImages();

      _showSuccess('Image uploaded successfully!');
    } catch (e) {
      print('Error processing image: $e');
      print('Error details: ${e.toString()}');

      String errorMessage = 'Failed to process image';
      if (e.toString().contains('size')) {
        errorMessage =
            'Image file is too large. Please choose a smaller image.';
      }

      _showError('$errorMessage: ${e.toString()}');
    } finally {
      setState(() {
        _isUploading = false;
      });
    }
  }

  Future<void> _updateImageStatus(String id, bool isActive) async {
    try {
      await _homeImagesCollection.doc(id).update({
        'isActive': isActive,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await _loadImages();
      _showSuccess('Image ${isActive ? 'activated' : 'deactivated'}');
    } catch (e) {
      print('Error updating image: $e');
      _showError('Failed to update image status');
    }
  }

  Future<void> _deleteImage(String id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Image'),
        content: const Text('Are you sure you want to delete this image?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _homeImagesCollection.doc(id).delete();

        await _loadImages();
        _showSuccess('Image deleted successfully');
      } catch (e) {
        print('Error deleting image: $e');
        _showError('Failed to delete image');
      }
    }
  }

  Future<void> _reorderImage(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }

    final List<Map<String, dynamic>> updatedImages = List.from(_images);
    final Map<String, dynamic> movedImage = updatedImages.removeAt(oldIndex);
    updatedImages.insert(newIndex, movedImage);

    final batch = _firestore.batch();

    for (int i = 0; i < updatedImages.length; i++) {
      batch.update(_homeImagesCollection.doc(updatedImages[i]['id']), {
        'order': i,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    try {
      await batch.commit();
      await _loadImages();
      _showSuccess('Image order updated');
    } catch (e) {
      print('Error reordering images: $e');
      _showError('Failed to reorder images');
    }
  }

  Future<void> _editImageDetails(Map<String, dynamic> image) async {
    final titleController = TextEditingController(text: image['title']);
    final descriptionController = TextEditingController(
      text: image['description'],
    );

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Image Details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              try {
                await _homeImagesCollection.doc(image['id']).update({
                  'title': titleController.text,
                  'description': descriptionController.text,
                  'updatedAt': FieldValue.serverTimestamp(),
                });
                await _loadImages();
                _showSuccess('Image details updated');
                Navigator.of(context).pop();
              } catch (e) {
                _showError('Failed to update details');
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Widget _buildImageWidget(String base64Image) {
    if (base64Image.isEmpty) {
      return Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(Icons.broken_image, color: Colors.grey[400]),
      );
    }

    try {
      return Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
          image: DecorationImage(
            image: MemoryImage(base64Decode(base64Image)),
            fit: BoxFit.cover,
          ),
        ),
      );
    } catch (e) {
      print('Error decoding Base64 image: $e');
      return Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(Icons.error, color: Colors.red[400]),
      );
    }
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 24,
            fontWeight: FontWeight.w600,
            color: const Color.fromARGB(255, 115, 183, 255),
          ),
        ),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey[600]),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Home Image Management',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color.fromARGB(255, 115, 183, 255),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadImages,
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Card(
                  margin: const EdgeInsets.all(16),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildStatItem(
                          'Total Images',
                          _images.length.toString(),
                        ),
                        _buildStatItem(
                          'Active Images',
                          _images
                              .where((img) => img['isActive'] == true)
                              .length
                              .toString(),
                        ),
                      ],
                    ),
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0),
                  child: Card(
                    color: Colors.blue[50],
                    child: Padding(
                      padding: const EdgeInsets.all(12.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Instructions:',
                            style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600,
                              color: Colors.blue[700],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            '• Click + button to upload image\n• Toggle switch to activate/deactivate\n• Drag to reorder images\n• Active images appear on home page',
                            style: GoogleFonts.poppins(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                if (_images.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Card(
                      color: Colors.orange[50],
                      child: Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Row(
                          children: [
                            Icon(
                              Icons.info,
                              color: Colors.orange[700],
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Found ${_images.length} images in Firestore. Make sure images have valid data and isActive: true',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: Colors.orange[700],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                Expanded(
                  child: _images.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.photo_library,
                                size: 64,
                                color: Colors.grey[400],
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No images uploaded yet',
                                style: GoogleFonts.poppins(
                                  color: Colors.grey[600],
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Click the + button to add your first image',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  color: Colors.grey[500],
                                ),
                              ),
                            ],
                          ),
                        )
                      : ReorderableListView.builder(
                          itemCount: _images.length,
                          onReorder: _reorderImage,
                          itemBuilder: (context, index) {
                            final image = _images[index];
                            return Card(
                              key: Key(image['id']),
                              margin: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: ListTile(
                                leading: _buildImageWidget(
                                  image['imageBase64'] ?? '',
                                ),
                                title: Text(
                                  image['title'] ?? 'Untitled',
                                  style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      image['description'] ?? 'No description',
                                      style: GoogleFonts.poppins(fontSize: 12),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Order: ${image['order']} • ${image['isActive'] ? 'Active' : 'Inactive'}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 10,
                                        color: Colors.grey[600],
                                      ),
                                    ),
                                  ],
                                ),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        Icons.edit,
                                        color: Colors.blue,
                                      ),
                                      onPressed: () => _editImageDetails(image),
                                    ),
                                    Switch(
                                      value: image['isActive'] ?? false,
                                      onChanged: (value) => _updateImageStatus(
                                        image['id'],
                                        value,
                                      ),
                                      activeThumbColor: Colors.green,
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        Icons.delete,
                                        color: Colors.red,
                                      ),
                                      onPressed: () =>
                                          _deleteImage(image['id']),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isUploading ? null : _addImage,
        backgroundColor: const Color.fromARGB(255, 115, 183, 255),
        tooltip: 'Add Image',
        child: _isUploading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.add_photo_alternate, color: Colors.white),
      ),
    );
  }
}
