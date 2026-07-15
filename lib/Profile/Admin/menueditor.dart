// lib/menu_editor_screen.dart

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

class MenuEditorScreen extends StatefulWidget {
  final DocumentSnapshot? menuItem;

  const MenuEditorScreen({super.key, this.menuItem});

  @override
  State<MenuEditorScreen> createState() => _MenuEditorScreenState();
}

class _MenuEditorScreenState extends State<MenuEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _descriptionController;
  late TextEditingController _priceController;
  late TextEditingController _caloriesController;
  late TextEditingController _proteinController;
  late TextEditingController _carbsController;
  late TextEditingController _fatsController;

  File? _imageFile;
  String? _existingImageUrl;
  bool _isLoading = false;
  String _selectedCategory = 'Breakfast';

  final List<String> _categories = [
    'Breakfast',
    'Lunch',
    'Dinner',
    'Sides',
    'Beverages',
    'Desserts',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    final data = widget.menuItem?.data() as Map<String, dynamic>?;

    _titleController = TextEditingController(text: data?['title'] ?? '');
    _descriptionController = TextEditingController(
      text: data?['description'] ?? '',
    );
    _priceController = TextEditingController(
      text: (data?['price'] ?? '').toString(),
    );
    _caloriesController = TextEditingController(
      text: (data?['calories'] ?? '').toString(),
    );
    _proteinController = TextEditingController(
      text: (data?['protein'] ?? '').toString(),
    );
    _carbsController = TextEditingController(
      text: (data?['carbs'] ?? '').toString(),
    );
    _fatsController = TextEditingController(
      text: (data?['fats'] ?? '').toString(),
    );

    _existingImageUrl = data?['imageUrl'];
    _selectedCategory = data?['category'] ?? 'Breakfast';
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _priceController.dispose();
    _caloriesController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatsController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final pickedFile = await ImagePicker().pickImage(
      source: ImageSource.gallery,
    );
    if (pickedFile != null) {
      setState(() {
        _imageFile = File(pickedFile.path);
      });
    }
  }

  Future<String?> _uploadImage(File image) async {
    try {
      final fileName =
          'menu_images/${DateTime.now().millisecondsSinceEpoch}.png';
      final ref = FirebaseStorage.instance.ref().child(fileName);
      final uploadTask = ref.putFile(image);
      final snapshot = await uploadTask.whenComplete(() => {});
      return await snapshot.ref.getDownloadURL();
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Image upload failed: $e')));
      return null;
    }
  }

  Future<void> _saveMenuItem() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    String? imageUrl = _existingImageUrl;

    if (_imageFile != null) {
      imageUrl = await _uploadImage(_imageFile!);
      if (imageUrl == null) {
        setState(() => _isLoading = false);
        return;
      }
    }

    final data = {
      'title': _titleController.text,
      'description': _descriptionController.text,
      'price': double.tryParse(_priceController.text) ?? 0.0,
      'calories': _caloriesController.text.isNotEmpty
          ? int.tryParse(_caloriesController.text) ?? 0
          : 0,
      'protein': _proteinController.text.isNotEmpty
          ? double.tryParse(_proteinController.text) ?? 0.0
          : 0.0,
      'carbs': _carbsController.text.isNotEmpty
          ? double.tryParse(_carbsController.text) ?? 0.0
          : 0.0,
      'fats': _fatsController.text.isNotEmpty
          ? double.tryParse(_fatsController.text) ?? 0.0
          : 0.0,
      'category': _selectedCategory,
      'imageUrl': imageUrl,
      'isActive': true,
      'updatedAt': FieldValue.serverTimestamp(),
    };

    // Add createdAt only for new items
    if (widget.menuItem == null) {
      data['createdAt'] = FieldValue.serverTimestamp();
    }

    try {
      if (widget.menuItem == null) {
        await FirebaseFirestore.instance.collection('menu_items').add(data);
      } else {
        await widget.menuItem!.reference.update(data);
      }
      Navigator.pop(context);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to save: $e')));
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Widget _buildImagePicker() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        height: 150,
        decoration: BoxDecoration(
          color: Colors.grey[200],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey),
        ),
        child: _imageFile != null
            ? Image.file(_imageFile!, fit: BoxFit.cover)
            : (_existingImageUrl != null
                  ? Image.network(_existingImageUrl!, fit: BoxFit.cover)
                  : const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.camera_alt, size: 40),
                        Text('Tap to add image'),
                      ],
                    )),
      ),
    );
  }

  Widget _buildCategoryDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedCategory,
      decoration: const InputDecoration(
        labelText: 'Category',
        border: OutlineInputBorder(),
      ),
      items: _categories.map((category) {
        return DropdownMenuItem<String>(value: category, child: Text(category));
      }).toList(),
      onChanged: (value) => setState(() => _selectedCategory = value!),
    );
  }

  Widget _buildNutritionRow() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _caloriesController,
                decoration: const InputDecoration(labelText: 'Calories'),
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: _proteinController,
                decoration: const InputDecoration(labelText: 'Protein (g)'),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _carbsController,
                decoration: const InputDecoration(labelText: 'Carbs (g)'),
                keyboardType: TextInputType.number,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: _fatsController,
                decoration: const InputDecoration(labelText: 'Fats (g)'),
                keyboardType: TextInputType.number,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.menuItem == null ? 'Add Item' : 'Edit Item'),
        backgroundColor: Colors.deepPurple,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: ListView(
                  children: [
                    // Image
                    _buildImagePicker(),
                    const SizedBox(height: 20),

                    // Basic Info
                    TextFormField(
                      controller: _titleController,
                      decoration: const InputDecoration(
                        labelText: 'Title *',
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) => value!.isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 16),

                    _buildCategoryDropdown(),
                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _descriptionController,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        border: OutlineInputBorder(),
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 16),

                    // Price
                    TextFormField(
                      controller: _priceController,
                      decoration: const InputDecoration(
                        labelText: 'Price (BND) *',
                        border: OutlineInputBorder(),
                      ),
                      keyboardType: TextInputType.number,
                      validator: (value) {
                        if (value!.isEmpty) return 'Required';
                        if (double.tryParse(value) == null) {
                          return 'Invalid number';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 20),

                    // Nutrition
                    const Text(
                      'Nutrition (optional)',
                      style: TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 8),
                    _buildNutritionRow(),
                    const SizedBox(height: 30),

                    // Save Button
                    ElevatedButton(
                      onPressed: _saveMenuItem,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepPurple,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: Text(
                        widget.menuItem == null ? 'ADD ITEM' : 'UPDATE ITEM',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}
