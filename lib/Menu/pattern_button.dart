// pattern_button.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:packed42/Menu/cart_models.dart' as menuCart;
import 'menubook.dart';

class PatternButton extends StatefulWidget {
  final Function(PatternPreset?) onPresetSelected;
  final Function(DateTime, PatternPreset) onDateTapped;
  final bool isPatternMode;

  const PatternButton({
    super.key,
    required this.onPresetSelected,
    required this.onDateTapped,
    required this.isPatternMode,
  });

  @override
  State<PatternButton> createState() => _PatternButtonState();
}

class _PatternButtonState extends State<PatternButton> {
  List<PatternPreset> _presets = [];
  PatternPreset? _selectedPreset;

  @override
  void initState() {
    super.initState();
    _loadPresets();
  }

  /* ================================= Firestore ================================= */
  Future<void> _loadPresets() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;

    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('patternPresets')
        .get();

    final list = <PatternPreset>[];
    for (final doc in snap.docs) {
      list.add(PatternPreset.fromMap(doc.data()..['id'] = doc.id));
    }

    if (mounted) {
      setState(() => _presets = list);
      // Auto-select first preset if available
      if (list.isNotEmpty && _selectedPreset == null) {
        _selectedPreset = list.first;
        widget.onPresetSelected(_selectedPreset);
      }
    }
  }

  /* ================================= UI ================================= */
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Pattern Preset',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline, size: 20),
                onPressed: _showPresetDialog,
                tooltip: 'Create New Preset',
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Preset Selection
          if (_presets.isEmpty) _buildEmptyState() else _buildPresetSelector(),

          // Selected Preset Info
          if (_selectedPreset != null) _buildSelectedPresetInfo(),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.orange[200]!),
      ),
      child: Column(
        children: [
          Icon(Icons.schedule, size: 32, color: Colors.orange[600]),
          const SizedBox(height: 8),
          Text(
            'No Pattern Presets',
            style: GoogleFonts.poppins(
              fontWeight: FontWeight.w600,
              color: Colors.orange[800],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Create a preset to quickly schedule orders',
            style: GoogleFonts.poppins(fontSize: 12, color: Colors.orange[700]),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _showPresetDialog,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF7B39),
            ),
            child: Text(
              'Create First Preset',
              style: GoogleFonts.poppins(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPresetSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Dropdown
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey[300]!),
            borderRadius: BorderRadius.circular(8),
          ),
          child: DropdownButton<PatternPreset>(
            value: _selectedPreset,
            isExpanded: true,
            underline: const SizedBox(),
            items: _presets.map((preset) {
              return DropdownMenuItem<PatternPreset>(
                value: preset,
                child: Text(
                  preset.name,
                  style: GoogleFonts.poppins(fontSize: 14),
                ),
              );
            }).toList(),
            onChanged: (preset) {
              setState(() => _selectedPreset = preset);
              widget.onPresetSelected(preset);
            },
          ),
        ),

        const SizedBox(height: 8),

        // Quick Actions
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _selectedPreset != null
                    ? () => _showPresetDialog(existing: _selectedPreset)
                    : null,
                icon: const Icon(Icons.edit, size: 16),
                label: Text('Edit', style: GoogleFonts.poppins(fontSize: 12)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _showPresetDialog,
                icon: const Icon(Icons.add, size: 16),
                label: Text('New', style: GoogleFonts.poppins(fontSize: 12)),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSelectedPresetInfo() {
    final preset = _selectedPreset!;
    final cart = preset.cart;

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Basic Info
          Row(
            children: [
              Icon(Icons.access_time, size: 14, color: Colors.green[700]),
              const SizedBox(width: 6),
              Text(
                _formatTime(preset.time),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.green[700],
                ),
              ),
              const SizedBox(width: 12),
              Icon(Icons.restaurant, size: 14, color: Colors.green[700]),
              const SizedBox(width: 6),
              Text(
                preset.mealType,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: Colors.green[700],
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          // Location
          Row(
            children: [
              Icon(Icons.location_on, size: 14, color: Colors.green[700]),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  preset.location,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.green[700],
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Items Summary
          Text(
            '${cart.totalItems} items • BND ${cart.totalPrice.toStringAsFixed(2)}',
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.green[800],
            ),
          ),

          // Quick Items Preview
          if (cart.items.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: cart.items.take(3).map((item) {
                return Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.green[100],
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${item.item.title} (${item.quantity})',
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      color: Colors.green[800],
                    ),
                  ),
                );
              }).toList(),
            ),
            if (cart.items.length > 3)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '+ ${cart.items.length - 3} more items',
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    color: Colors.green[600],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  /* ================================= PRESET DIALOG ================================= */
  void _showPresetDialog({PatternPreset? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    TimeOfDay time = existing?.time ?? const TimeOfDay(hour: 12, minute: 0);
    String location = existing?.location ?? '';
    String mealType = existing?.mealType ?? '';
    final tempCart = _cloneCart(existing?.cart ?? menuCart.CartModel());

    await showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            isEdit ? 'Edit Preset' : 'Create Pattern Preset',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Preset Name',
                    hintText: 'e.g. Work Lunch',
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  title: const Text('Time'),
                  trailing: Text(_formatTime(time)),
                  onTap: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: time,
                    );
                    if (t != null) setDialogState(() => time = t);
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  initialValue: location,
                  onChanged: (v) => location = v,
                  decoration: const InputDecoration(
                    labelText: 'Delivery Location',
                    hintText: 'e.g. Office Desk',
                  ),
                  maxLines: 2,
                ),
                const SizedBox(height: 16),
                Text(
                  'Meal Type',
                  style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _mealTimes.keys.map((m) {
                    return ChoiceChip(
                      label: Text(m),
                      selected: mealType == m,
                      onSelected: (s) =>
                          setDialogState(() => mealType = s ? m : ''),
                      selectedColor: const Color(0xFFFF7B39),
                      labelStyle: GoogleFonts.poppins(
                        color: mealType == m ? Colors.white : Colors.black,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Items (${tempCart.totalItems})',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                    ElevatedButton(
                      onPressed: () async =>
                          _showItemEditorForPreset(tempCart, setDialogState),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFF7B39),
                      ),
                      child: Text(
                        'Edit Items',
                        style: GoogleFonts.poppins(color: Colors.white),
                      ),
                    ),
                  ],
                ),
                if (tempCart.items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'No items added yet',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        color: Colors.grey,
                      ),
                    ),
                  )
                else
                  Column(
                    children: tempCart.items.map((it) {
                      return ListTile(
                        dense: true,
                        leading: const Icon(
                          Icons.restaurant,
                          size: 16,
                          color: Colors.green,
                        ),
                        title: Text(
                          it.item.title,
                          style: GoogleFonts.poppins(fontSize: 14),
                        ),
                        subtitle: Text(
                          '${it.quantity}x • BND ${(it.quantity * it.item.price).toStringAsFixed(2)}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey[600],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
          ),
          actions: [
            if (isEdit)
              TextButton(
                onPressed: () async {
                  Navigator.of(context).pop();
                  await _deletePreset(existing.id);
                  if (_selectedPreset?.id == existing.id) {
                    setState(() => _selectedPreset = null);
                    widget.onPresetSelected(null);
                  }
                },
                child: Text(
                  'Delete',
                  style: GoogleFonts.poppins(color: Colors.red),
                ),
              ),
            TextButton(
              onPressed: Navigator.of(context).pop,
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed:
                  nameCtrl.text.trim().isEmpty ||
                      location.isEmpty ||
                      mealType.isEmpty ||
                      tempCart.items.isEmpty
                  ? null
                  : () async {
                      final preset = PatternPreset(
                        id: isEdit
                            ? existing.id
                            : DateTime.now().millisecondsSinceEpoch.toString(),
                        name: nameCtrl.text.trim(),
                        time: time,
                        location: location,
                        mealType: mealType,
                        cart: tempCart,
                      );
                      await _savePreset(preset);
                      if (!isEdit || _selectedPreset?.id == preset.id) {
                        setState(() => _selectedPreset = preset);
                        widget.onPresetSelected(preset);
                      }
                      Navigator.of(context).pop();
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFFF7B39),
              ),
              child: Text(
                isEdit ? 'Update Preset' : 'Create Preset',
                style: GoogleFonts.poppins(color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /* ================================= HELPERS ================================= */
  String _formatTime(TimeOfDay t) {
    final dt = DateTime.now().copyWith(hour: t.hour, minute: t.minute);
    return DateFormat.jm().format(dt);
  }

  menuCart.CartModel _cloneCart(menuCart.CartModel src) {
    final c = menuCart.CartModel();
    for (final it in src.items) {
      c.items.add(menuCart.CartItem(item: it.item, quantity: it.quantity));
    }
    return c;
  }

  final Map<String, Map<String, TimeOfDay>> _mealTimes = {
    'Breakfast': {
      'start': const TimeOfDay(hour: 6, minute: 0),
      'end': const TimeOfDay(hour: 10, minute: 59),
    },
    'Lunch': {
      'start': const TimeOfDay(hour: 11, minute: 0),
      'end': const TimeOfDay(hour: 16, minute: 59),
    },
    'Dinner': {
      'start': const TimeOfDay(hour: 17, minute: 0),
      'end': const TimeOfDay(hour: 22, minute: 0),
    },
  };

  /* ================================= FIREBASE OPERATIONS ================================= */
  Future<void> _savePreset(PatternPreset p) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('patternPresets')
        .doc(p.id)
        .set(p.toMap());
    await _loadPresets();
  }

  Future<void> _deletePreset(String id) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('patternPresets')
        .doc(id)
        .delete();
    await _loadPresets();
  }

  /* ================================= ITEM EDITOR ================================= */
  Future<void> _showItemEditorForPreset(
    menuCart.CartModel cart,
    StateSetter setDialogState,
  ) async {
    final items = await _loadMenuItems();

    // ignore: use_build_context_synchronously
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (context, setModalState) => Container(
          height: MediaQuery.of(context).size.height * .8,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: Colors.grey[300]!)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Edit Preset Items',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: Navigator.of(context).pop,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: DefaultTabController(
                  length: 2,
                  child: Column(
                    children: [
                      TabBar(
                        labelColor: const Color(0xFFFF7B39),
                        indicatorColor: const Color(0xFFFF7B39),
                        tabs: [
                          Tab(
                            child: Text(
                              'Current (${cart.totalItems})',
                              style: GoogleFonts.poppins(),
                            ),
                          ),
                          Tab(
                            child: Text(
                              'Add Items',
                              style: GoogleFonts.poppins(),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            ListView(
                              padding: const EdgeInsets.all(16),
                              children: cart.items.map((it) {
                                return ListTile(
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: Colors.grey[100],
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      it.item.icon,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  title: Text(it.item.title),
                                  subtitle: Text(
                                    'BND ${it.item.price.toStringAsFixed(2)} • ${it.item.calories} kcal',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.remove),
                                        onPressed: () => setModalState(() {
                                          if (it.quantity > 1) {
                                            cart.updateQuantity(
                                              it.item.title,
                                              it.quantity - 1,
                                            );
                                          } else {
                                            cart.removeItem(it.item.title);
                                          }
                                        }),
                                      ),
                                      Text(
                                        it.quantity.toString(),
                                        style: GoogleFonts.poppins(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.add),
                                        onPressed: () => setModalState(
                                          () => cart.updateQuantity(
                                            it.item.title,
                                            it.quantity + 1,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                            ListView(
                              padding: const EdgeInsets.all(16),
                              children: items.map((mi) {
                                final inCart = cart.items.any(
                                  (i) => i.item.title == mi.title,
                                );
                                return ListTile(
                                  leading: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: Colors.grey[100],
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      mi.icon,
                                      color: Colors.grey[600],
                                    ),
                                  ),
                                  title: Text(mi.title),
                                  subtitle: Text(
                                    'BND ${mi.price.toStringAsFixed(2)}',
                                  ),
                                  trailing: inCart
                                      ? IconButton(
                                          icon: const Icon(
                                            Icons.delete,
                                            color: Colors.red,
                                          ),
                                          onPressed: () => setModalState(
                                            () => cart.removeItem(mi.title),
                                          ),
                                        )
                                      : ElevatedButton(
                                          onPressed: () => setModalState(
                                            () => cart.addItem(mi),
                                          ),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: const Color(
                                              0xFFFF7B39,
                                            ),
                                          ),
                                          child: Text(
                                            'Add',
                                            style: GoogleFonts.poppins(
                                              color: Colors.white,
                                              fontSize: 12,
                                            ),
                                          ),
                                        ),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: Colors.grey[300]!)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Total Items: ${cart.totalItems}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          'BND ${cart.totalPrice.toStringAsFixed(2)}',
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFFFF7B39),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: Navigator.of(context).pop,
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: () {
                              setDialogState(() {});
                              Navigator.of(context).pop();
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFFF7B39),
                            ),
                            child: Text(
                              'Save',
                              style: GoogleFonts.poppins(color: Colors.white),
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
        ),
      ),
    );
  }

  Future<List<MenuItem>> _loadMenuItems() async {
    try {
      return await fetchMenuItems();
    } catch (_) {
      return createDefaultMenuItems();
    }
  }
}

// PatternPreset class (copied from original file for completeness)
class PatternPreset {
  final String id;
  final String name;
  final TimeOfDay time;
  final String location;
  final String mealType;
  final menuCart.CartModel cart;

  PatternPreset({
    required this.id,
    required this.name,
    required this.time,
    required this.location,
    required this.mealType,
    required this.cart,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'time': _formatTime(time),
      'location': location,
      'mealType': mealType,
      'items': cart.items
          .map(
            (e) => {
              'title': e.item.title,
              'quantity': e.quantity,
              'price': e.item.price,
              'category': e.item.category,
              'calories': e.item.calories,
            },
          )
          .toList(),
      'totalItems': cart.totalItems,
      'totalPrice': cart.totalPrice,
    };
  }

  factory PatternPreset.fromMap(Map<String, dynamic> data) {
    final cart = menuCart.CartModel();
    for (final it in List<Map>.from(data['items'] ?? [])) {
      final mi = MenuItem(
        title: it['title'],
        price: (it['price'] ?? 0).toDouble(),
        calories: (it['calories'] ?? 0).toDouble(),
        protein: 0,
        carbs: 0,
        fats: 0,
        category: it['category'] ?? 'Meals',
        icon: Icons.restaurant,
      );
      cart.items.add(
        menuCart.CartItem(item: mi, quantity: it['quantity'] ?? 1),
      );
    }
    final timeString = data['time'] as String;
    final dateTime = DateFormat.jm().parse(timeString);
    return PatternPreset(
      id: data['id'] ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: data['name'] ?? 'Unnamed Preset',
      time: TimeOfDay.fromDateTime(dateTime),
      location: data['location'] ?? '',
      mealType: data['mealType'] ?? 'Lunch',
      cart: cart,
    );
  }

  String _formatTime(TimeOfDay t) {
    final dt = DateTime.now().copyWith(hour: t.hour, minute: t.minute);
    return DateFormat.jm().format(dt);
  }
}
