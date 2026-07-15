import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../scaling_utils.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'cart_models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:packed42/presentation/providers/refresh_service.dart';
import 'scheduled_picker.dart';

class Checkout extends StatefulWidget {
  final List<ScheduledDate>? scheduledDates;
  final String userId;
  final String username;
  final Color backgroundColor;
  final double totalPrice;

  const Checkout({
    super.key,
    this.scheduledDates,
    required this.userId,
    required this.username,
    required this.backgroundColor,
    required this.totalPrice,
  });

  @override
  State<Checkout> createState() => _CheckoutState();
}

class _CheckoutState extends State<Checkout> {
  /* ------- state ------- */
  bool _isProcessing = false;
  String _selectedPaymentMethod = 'cash';
  XFile? _qrProofImage;
  final ImagePicker _picker = ImagePicker();
  bool _isUploadingImage = false;
  bool _cashConfirmed = false;
  final _cashAmountController = TextEditingController();
  double? _cashAmount;
  double? _changeAmount;
  String? _specialInstructions;
  final _instructionsController = TextEditingController();

  // delivery – only used for **express** (non-scheduled) orders
  String _deliveryOption = 'delivery';
  final _addressController = TextEditingController();
  final _phoneController = TextEditingController();
  final double _deliveryFee = 2.00;

  // progress tracking
  bool _orderDetailsCompleted = false;
  bool _deliveryCompleted = false;
  bool _paymentCompleted = false;

  /* ------- cached values ------- */
  late final bool _isScheduled;
  late final int _totalSections;
  CartModel? _cart; // <- nullable, no late

  @override
  void initState() {
    super.initState();
    _isScheduled = widget.scheduledDates != null;
    _totalSections = _isScheduled ? 2 : 3;
    _cashAmountController.addListener(_calculateChange);
    _loadUserData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // initialise once and only once
    _cart ??= Provider.of<CartModel>(context, listen: false);
  }

  @override
  void dispose() {
    _cashAmountController.dispose();
    _instructionsController.dispose();
    _addressController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  /* ------- helpers ------- */
  double get _subTotal =>
      _isScheduled ? widget.totalPrice : (_cart?.totalPrice ?? 0);

  double get _totalWithFees => (_isScheduled || _deliveryOption == 'pickup')
      ? _subTotal
      : _subTotal + _deliveryFee;

  String get _orderId => const Uuid().v4();

  /* ------- business logic ------- */
  Future<void> _loadUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final snap = await FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .get();
    if (!snap.exists) return;
    final data = snap.data()!;
    _addressController.text = data['address'] ?? '';
    _phoneController.text = data['phone'] ?? '';
  }

  void _calculateChange() {
    final total = _totalWithFees;
    final txt = _cashAmountController.text;
    if (txt.isEmpty) {
      setState(() {
        _cashAmount = null;
        _changeAmount = null;
      });
      return;
    }
    try {
      final entered = double.parse(txt);
      setState(() {
        _cashAmount = entered;
        _changeAmount = entered > total ? entered - total : null;
      });
    } catch (_) {
      setState(() {
        _cashAmount = null;
        _changeAmount = null;
      });
    }
  }

  /* ------- validation ------- */
  bool get _paymentOk {
    switch (_selectedPaymentMethod) {
      case 'cash':
        return _cashConfirmed &&
            _cashAmount != null &&
            _changeAmount != null &&
            _cashAmount! >= _totalWithFees;
      case 'qr':
        return _qrProofImage != null;
      case 'card':
        return false; // not implemented
      default:
        return false;
    }
  }

  bool get _formOk =>
      (_isScheduled ||
          _deliveryOption == 'pickup' ||
          _addressController.text.trim().isNotEmpty) &&
      (_isScheduled || _phoneController.text.trim().isNotEmpty) &&
      (_isScheduled || (_cart?.items.isNotEmpty ?? false));

  bool get _allSectionsDone => _isScheduled
      ? _orderDetailsCompleted && _paymentCompleted
      : _orderDetailsCompleted && _deliveryCompleted && _paymentCompleted;

  /* ------- main build ------- */
  @override
  Widget build(BuildContext context) {
    ScalingUtils.initializeWithContext(context);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Checkout',
          style: GoogleFonts.inter(
            fontSize: ScalingUtils.getResponsiveFontSize(25),
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: ScalingUtils.getResponsiveDimension(20),
          ),
          child: Column(
            children: [
              _summaryCard(),
              SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
              _progressBar(),
              SizedBox(height: ScalingUtils.getResponsiveDimension(16)),
              Expanded(child: SingleChildScrollView(child: _contentColumn())),
              _bottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  /* ------- content widgets ------- */
  Widget _summaryCard() {
    final total = _totalWithFees;
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _tag(
                _isScheduled ? 'SCHEDULED' : 'EXPRESS',
                _isScheduled ? Colors.blue : Colors.orange,
              ),
              const Spacer(),
              Text(
                'BND ${total.toStringAsFixed(2)}',
                style: GoogleFonts.inter(
                  fontSize: ScalingUtils.getResponsiveFontSize(18),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(8)),
          _priceRow('Subtotal', _subTotal),
          if (!_isScheduled && _deliveryOption == 'delivery')
            _priceRow('Delivery Fee', _deliveryFee),
          const Divider(height: 16),
          _priceRow('Total', total, isTotal: true),
        ],
      ),
    );
  }

  Widget _tag(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: GoogleFonts.inter(
          fontSize: ScalingUtils.getResponsiveFontSize(10),
          fontWeight: FontWeight.w600,
          color: color.withOpacity(.8),
        ),
      ),
    );
  }

  Widget _priceRow(String label, double amount, {bool isTotal = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(12),
              color: Colors.grey[600],
              fontWeight: isTotal ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
          const Spacer(),
          Text(
            'BND ${amount.toStringAsFixed(2)}',
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(12),
              color: isTotal ? Colors.black87 : Colors.grey[600],
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _progressBar() {
    final completed = [
      _orderDetailsCompleted,
      if (!_isScheduled) _deliveryCompleted,
      _paymentCompleted,
    ].where((c) => c).length;
    return Column(
      children: [
        LinearProgressIndicator(
          value: completed / _totalSections,
          backgroundColor: Colors.grey[200],
          color: const Color(0xff406f9b),
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
        const SizedBox(height: 8),
        Text(
          'Step ${completed + 1} of $_totalSections',
          style: GoogleFonts.inter(
            fontSize: ScalingUtils.getResponsiveFontSize(12),
            color: Colors.grey[600],
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _contentColumn() {
    return Column(
      children: [
        _section(
          '1. Order Details',
          _orderDetailsCompleted,
          () => setState(() => _orderDetailsCompleted = true),
          _orderDetailsContent(),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
        if (!_isScheduled) ...[
          _section(
            '2. Delivery Information',
            _deliveryCompleted,
            () => setState(() => _deliveryCompleted = true),
            _deliveryContent(),
          ),
          SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
        ],
        _section(
          _isScheduled ? '2. Payment' : '3. Payment',
          _paymentCompleted,
          () => setState(() => _paymentCompleted = true),
          _paymentContent(),
        ),
        SizedBox(height: ScalingUtils.getResponsiveDimension(20)),
      ],
    );
  }

  Widget _section(
    String title,
    bool completed,
    VoidCallback onComplete,
    Widget content,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: completed ? const Color(0xfffafafa) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: completed ? const Color(0xffffffff) : Colors.grey[300]!,
          width: completed ? 2 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(16),
                    fontWeight: FontWeight.w600,
                    color: completed ? const Color(0xff2e7d32) : Colors.black87,
                  ),
                ),
              ),
              if (!completed)
                ElevatedButton(
                  onPressed: onComplete,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue[600],
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(
                      horizontal: ScalingUtils.getResponsiveDimension(16),
                      vertical: ScalingUtils.getResponsiveDimension(8),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: Text(
                    'Set',
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          if (completed) content,
        ],
      ),
    );
  }

  Widget _orderDetailsContent() {
    final cart = _cart;
    if (cart == null) return const SizedBox.shrink(); // safety
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Order Items (${cart.items.length})'),
        const SizedBox(height: 12),
        ...cart.items.map(_orderItemRow),
        const SizedBox(height: 16),
        _nutritionSummary(cart),
        if (_isScheduled && widget.scheduledDates!.isNotEmpty) ...[
          const SizedBox(height: 16),
          _sectionHeader('Scheduled Deliveries'),
          const SizedBox(height: 12),
          ...widget.scheduledDates!.map(_scheduleRow),
        ],
        const SizedBox(height: 16),
        _sectionHeader('Special Instructions'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _instructionsController,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'Any special requests or dietary requirements...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.all(16),
          ),
          onChanged: (v) => _specialInstructions = v,
        ),
      ],
    );
  }

  Widget _orderItemRow(CartItem it) {
    final total = (it.item.price * it.quantity).toStringAsFixed(2);
    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(8)),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(12)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Row(
        children: [
          Container(
            width: ScalingUtils.getResponsiveDimension(48),
            height: ScalingUtils.getResponsiveDimension(48),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(Icons.fastfood, color: Colors.grey[600], size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  it.item.title,
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'BND ${it.item.price.toStringAsFixed(2)} × ${it.quantity}',
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                    color: Colors.grey[600],
                  ),
                ),
                if (it.item.calories > 0)
                  Text(
                    '${it.item.calories * it.quantity} cal',
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(11),
                      color: Colors.grey[500],
                    ),
                  ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'BND $total',
                style: GoogleFonts.inter(
                  fontSize: ScalingUtils.getResponsiveFontSize(14),
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green[50],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Qty: ${it.quantity}',
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(10),
                    color: Colors.green[700],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _nutritionSummary(CartModel cart) {
    final p = cart.items.fold<double>(
      0,
      (t, i) => t + (i.item.protein * i.quantity),
    );
    final c = cart.items.fold<double>(
      0,
      (t, i) => t + (i.item.carbs * i.quantity),
    );
    final f = cart.items.fold<double>(
      0,
      (t, i) => t + (i.item.fats * i.quantity),
    );
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.grey[200]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader('Nutrition Summary'),
          const SizedBox(height: 12),
          Row(
            children: [
              _nutriBox(
                'Calories',
                '${cart.totalCalories}',
                'cal',
                Colors.orange,
              ),
              const SizedBox(width: 8),
              _nutriBox('Protein', p.toStringAsFixed(1), 'g', Colors.green),
              const SizedBox(width: 8),
              _nutriBox('Carbs', c.toStringAsFixed(1), 'g', Colors.blue),
              const SizedBox(width: 8),
              _nutriBox('Fats', f.toStringAsFixed(1), 'g', Colors.red),
            ],
          ),
        ],
      ),
    );
  }

  Widget _nutriBox(String lab, String val, String unit, Color color) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(8)),
        decoration: BoxDecoration(
          color: color.withOpacity(.1),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Column(
          children: [
            Text(
              val,
              style: GoogleFonts.inter(
                fontSize: ScalingUtils.getResponsiveFontSize(14),
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              unit,
              style: GoogleFonts.inter(
                fontSize: ScalingUtils.getResponsiveFontSize(10),
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              lab,
              style: GoogleFonts.inter(
                fontSize: ScalingUtils.getResponsiveFontSize(10),
                color: Colors.grey[600],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scheduleRow(ScheduledDate sd) {
    final day = DateFormat('d').format(sd.date);
    final mon = DateFormat('MMM').format(sd.date);
    final wk = DateFormat('EEEE').format(sd.date);
    return Container(
      margin: EdgeInsets.only(bottom: ScalingUtils.getResponsiveDimension(8)),
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(12)),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blue[100]!),
      ),
      child: Row(
        children: [
          Container(
            width: ScalingUtils.getResponsiveDimension(48),
            height: ScalingUtils.getResponsiveDimension(48),
            decoration: BoxDecoration(
              color: Colors.blue[50],
              borderRadius: BorderRadius.circular(6),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  day,
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w700,
                    color: Colors.blue[700],
                  ),
                ),
                Text(
                  mon,
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(10),
                    color: Colors.blue[700],
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  wk,
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(14),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(Icons.access_time, size: 12, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      _formatTimeOfDay(sd.time),
                      style: GoogleFonts.inter(
                        fontSize: ScalingUtils.getResponsiveFontSize(12),
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.restaurant, size: 12, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Text(
                      sd.mealType,
                      style: GoogleFonts.inter(
                        fontSize: ScalingUtils.getResponsiveFontSize(12),
                        color: Colors.grey[600],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Icon(Icons.location_on, size: 12, color: Colors.grey[600]),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        sd.location,
                        style: GoogleFonts.inter(
                          fontSize: ScalingUtils.getResponsiveFontSize(12),
                          color: Colors.grey[600],
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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

  Widget _deliveryContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Delivery Option'),
        const SizedBox(height: 12),
        _deliveryOptTile(
          'Delivery',
          'Get your order delivered',
          'BND ${_deliveryFee.toStringAsFixed(2)}',
          'delivery',
        ),
        const SizedBox(height: 8),
        _deliveryOptTile(
          'Pickup',
          'Pick up from our location',
          'Free',
          'pickup',
        ),
        const SizedBox(height: 16),
        if (_deliveryOption == 'delivery') _addressField(),
        _contactField(),
      ],
    );
  }

  Widget _deliveryOptTile(String title, String sub, String fee, String val) {
    final sel = _deliveryOption == val;
    return GestureDetector(
      onTap: () => setState(() => _deliveryOption = val),
      child: Container(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
        decoration: BoxDecoration(
          color: sel ? Colors.blue[50] : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: sel ? Colors.blue : Colors.grey[300]!),
        ),
        child: Row(
          children: [
            Icon(
              val == 'delivery' ? Icons.delivery_dining : Icons.store,
              color: sel ? Colors.blue : Colors.grey[600],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(14),
                      fontWeight: FontWeight.w600,
                      color: sel ? Colors.blue : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    sub,
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: sel ? Colors.blue : Colors.grey[200],
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                fee,
                style: GoogleFonts.inter(
                  fontSize: ScalingUtils.getResponsiveFontSize(12),
                  color: sel ? Colors.white : Colors.grey[700],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _addressField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Delivery Address'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _addressController,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: 'Enter your complete delivery address...',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
      ],
    );
  }

  Widget _contactField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Contact Information'),
        const SizedBox(height: 8),
        TextFormField(
          controller: _phoneController,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            hintText: 'Phone number for delivery updates',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            contentPadding: const EdgeInsets.all(16),
          ),
        ),
      ],
    );
  }

  Widget _paymentContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader('Select Payment Method'),
        const SizedBox(height: 12),
        _payTile(
          'Cash on Delivery',
          'Pay with cash when you receive',
          'cash',
          Icons.wallet,
          Colors.orange,
        ),
        const SizedBox(height: 8),
        _payTile(
          'QR Pay',
          'Scan and pay with your bank app',
          'qr',
          Icons.qr_code,
          Colors.blue,
        ),
        const SizedBox(height: 8),
        _payTile(
          'Credit/Debit Card',
          'Secure card payment (soon)',
          'card',
          Icons.credit_card,
          Colors.purple,
        ),
        const SizedBox(height: 16),
        if (_selectedPaymentMethod == 'cash') _cashDetails(),
        if (_selectedPaymentMethod == 'qr') _qrDetails(),
        if (_selectedPaymentMethod == 'card') _cardPlaceholder(),
      ],
    );
  }

  Widget _payTile(String title, String desc, String val, IconData ic, Color c) {
    final sel = _selectedPaymentMethod == val;
    return GestureDetector(
      onTap: () => setState(() {
        _selectedPaymentMethod = val;
        _cashConfirmed = false;
        _cashAmountController.clear();
      }),
      child: Container(
        padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
        decoration: BoxDecoration(
          color: sel ? c.withOpacity(.1) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: sel ? c : Colors.grey[300]!,
            width: sel ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: sel ? c : Colors.grey[200],
                shape: BoxShape.circle,
              ),
              child: Icon(
                ic,
                size: 20,
                color: sel ? Colors.white : Colors.grey[600],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(14),
                      fontWeight: FontWeight.w600,
                      color: sel ? c : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
            Radio<String>(
              value: val,
              groupValue: _selectedPaymentMethod,
              onChanged: (v) => setState(() {
                _selectedPaymentMethod = v!;
                _cashConfirmed = false;
                _cashAmountController.clear();
              }),
              activeColor: c,
            ),
          ],
        ),
      ),
    );
  }

  Widget _cashDetails() {
    final total = _totalWithFees;
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.orange[50],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Cash Payment Details',
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              fontWeight: FontWeight.w600,
              color: Colors.orange[800],
            ),
          ),
          const SizedBox(height: 12),
          _infoRow('Total Amount Due', 'BND ${total.toStringAsFixed(2)}'),
          const SizedBox(height: 8),
          TextFormField(
            controller: _cashAmountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount you will provide (BND)',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding: const EdgeInsets.all(16),
              prefixText: 'BND ',
            ),
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
            ),
          ),
          if (_cashAmount != null && _changeAmount != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 20, color: Colors.green),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Change Due: BND ${_changeAmount!.toStringAsFixed(2)}',
                          style: GoogleFonts.inter(
                            fontSize: ScalingUtils.getResponsiveFontSize(14),
                            fontWeight: FontWeight.w600,
                            color: Colors.green[700],
                          ),
                        ),
                        Text(
                          'Please prepare exact change if possible',
                          style: GoogleFonts.inter(
                            fontSize: ScalingUtils.getResponsiveFontSize(11),
                            color: Colors.green[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Checkbox(
                value: _cashConfirmed,
                onChanged: (v) => setState(() => _cashConfirmed = v ?? false),
                activeColor: Colors.orange,
              ),
              Expanded(
                child: Text(
                  'I confirm that I will pay with cash upon delivery',
                  style: GoogleFonts.inter(
                    fontSize: ScalingUtils.getResponsiveFontSize(12),
                    color: Colors.grey[700],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _qrDetails() {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.blue[50],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'QR Payment Instructions',
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              fontWeight: FontWeight.w600,
              color: Colors.blue[800],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(24)),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue[200]!),
            ),
            child: Column(
              children: [
                Container(
                  width: ScalingUtils.getResponsiveDimension(120),
                  height: ScalingUtils.getResponsiveDimension(120),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.qr_code_2, size: 40, color: Colors.grey[500]),
                      const SizedBox(height: 8),
                      Text(
                        'SCAN ME',
                        style: GoogleFonts.inter(
                          fontSize: ScalingUtils.getResponsiveFontSize(10),
                          color: Colors.grey[600],
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                _infoRow('Bank', 'BIBD'),
                _infoRow('Account Number', '00-1234567-8'),
                _infoRow('Account Name', 'Packed42 Food Services'),
                _infoRow(
                  'Reference',
                  'Order-${DateTime.now().millisecondsSinceEpoch}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _isUploadingImage ? null : _uploadQRProof,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue[700],
              foregroundColor: Colors.white,
              minimumSize: Size(
                double.infinity,
                ScalingUtils.getResponsiveDimension(48),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: _isUploadingImage
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.upload, size: 18),
                      const SizedBox(width: 8),
                      Text(
                        _qrProofImage != null
                            ? 'Proof Uploaded ✓'
                            : 'Upload Payment Proof',
                        style: GoogleFonts.inter(
                          fontSize: ScalingUtils.getResponsiveFontSize(14),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
          ),
          if (_qrProofImage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, size: 16, color: Colors.green),
                  const SizedBox(width: 8),
                  Text(
                    'Payment proof uploaded successfully',
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.green[700],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _cardPlaceholder() {
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.purple[50],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Card Payment',
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(14),
              fontWeight: FontWeight.w600,
              color: Colors.purple[800],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Secure card payment processing will be available soon.',
            style: GoogleFonts.inter(
              fontSize: ScalingUtils.getResponsiveFontSize(12),
              color: Colors.grey[600],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber[50],
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              children: [
                Icon(Icons.info, size: 16, color: Colors.amber[700]),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Please select Cash or QR payment for now',
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.amber[700],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar() {
    final total = _totalWithFees;
    final isOk = _formOk && _paymentOk && _allSectionsDone;
    return Container(
      padding: EdgeInsets.all(ScalingUtils.getResponsiveDimension(16)),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey[200]!)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Amount',
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(12),
                      color: Colors.grey[600],
                    ),
                  ),
                  Text(
                    'BND ${total.toStringAsFixed(2)}',
                    style: GoogleFonts.inter(
                      fontSize: ScalingUtils.getResponsiveFontSize(18),
                      fontWeight: FontWeight.w700,
                      color: Colors.black87,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              Expanded(
                child: ElevatedButton(
                  onPressed: _isProcessing || !isOk
                      ? null
                      : () => _processOrder(context, _cart!, total),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.black87,
                    foregroundColor: Colors.white,
                    minimumSize: Size(
                      double.infinity,
                      ScalingUtils.getResponsiveDimension(52),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: _isProcessing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(color: Colors.white),
                        )
                      : Text(
                          'Place Order',
                          style: GoogleFonts.inter(
                            fontSize: ScalingUtils.getResponsiveFontSize(16),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
              ),
            ],
          ),
          if (!isOk)
            Padding(
              padding: EdgeInsets.only(
                top: ScalingUtils.getResponsiveDimension(8),
              ),
              child: Text(
                _validationMessage(),
                style: GoogleFonts.inter(
                  fontSize: ScalingUtils.getResponsiveFontSize(11),
                  color: Colors.red[600],
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }

  /* ------- action / api ------- */
  Future<void> _uploadQRProof() async {
    try {
      final image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80,
      );
      if (image == null) return;
      setState(() => _isUploadingImage = true);
      final ref = FirebaseStorage.instance.ref(
        'payment_proofs/${widget.userId}_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await ref.putData(await image.readAsBytes());
      final url = await ref.getDownloadURL();
      setState(() => _qrProofImage = XFile(image.path, name: url));
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error uploading image: $e')));
    } finally {
      setState(() => _isUploadingImage = false);
    }
  }

  Future<void> _processOrder(
    BuildContext context,
    CartModel cart,
    double totalWithFees,
  ) async {
    setState(() => _isProcessing = true);
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception('User not authenticated');

      final now = DateTime.now();

      if (_isScheduled) {
        // Process scheduled orders - create individual orders for each scheduled date
        await _processScheduledOrders(cart, totalWithFees, now);
      } else {
        // Process quick order
        await _processQuickOrder(cart, totalWithFees, now);
      }

      if (!_isScheduled) cart.clearCart();

      await _showConfirmationDialog(_orderId);
      if (mounted) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        Provider.of<RefreshService>(context, listen: false).refresh();
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to place order: $e')));
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _processScheduledOrders(
    CartModel cart,
    double totalWithFees,
    DateTime now,
  ) async {
    final batch = FirebaseFirestore.instance.batch();

    for (final scheduledDate in widget.scheduledDates!) {
      final orderId = const Uuid().v4();
      final orderData = {
        'orderId': orderId,
        'userId': widget.userId,
        'username': widget.username,
        'items': cart.items.map(_cartItemToMap).toList(),
        'totalPrice':
            totalWithFees / widget.scheduledDates!.length, // Split total
        'subtotal': _subTotal / widget.scheduledDates!.length,
        'deliveryFee': 0,
        'deliveryOption': 'scheduled',
        'paymentMethod': _selectedPaymentMethod,
        'paymentStatus': _selectedPaymentMethod == 'qr' ? 'paid' : 'pending',
        'status': 'pending',
        'specialInstructions': _specialInstructions,
        'date': scheduledDate.date.toIso8601String(),
        'time': _formatTimeOfDay(scheduledDate.time),
        'location': scheduledDate.location,
        'mealType': scheduledDate.mealType,
        'notes': scheduledDate.notes,
        'isScheduled': true,
        'createdAt': now,
        'updatedAt': now,
      };

      // Add to main orders collection
      final mainOrderRef = FirebaseFirestore.instance
          .collection('orders')
          .doc(orderId);
      batch.set(mainOrderRef, orderData);

      // Add to user's orders collection
      final userOrderRef = FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .collection('orders')
          .doc(orderId);
      batch.set(userOrderRef, orderData);
    }

    await batch.commit();

    // Clean up any temporary scheduled orders for this user now that a real order exists.
    await _cleanupTempScheduledOrders();
  }

  Future<void> _processQuickOrder(
    CartModel cart,
    double totalWithFees,
    DateTime now,
  ) async {
    final orderData = {
      'orderId': _orderId,
      'userId': widget.userId,
      'username': widget.username,
      'items': cart.items.map(_cartItemToMap).toList(),
      'totalPrice': totalWithFees,
      'subtotal': _subTotal,
      'deliveryFee': _deliveryOption == 'delivery' ? _deliveryFee : 0,
      'deliveryOption': _deliveryOption,
      'address': _deliveryOption == 'delivery'
          ? _addressController.text.trim()
          : null,
      'phone': _phoneController.text.trim(),
      'paymentMethod': _selectedPaymentMethod,
      'paymentStatus': _selectedPaymentMethod == 'qr' ? 'paid' : 'pending',
      'status': 'pending',
      'specialInstructions': _specialInstructions,
      'date': now.toIso8601String(),
      'time': DateFormat('h:mm a').format(now),
      'location': _deliveryOption == 'pickup'
          ? 'Restaurant Pickup'
          : _addressController.text.trim(),
      'mealType': _getMealTypeFromTime(DateFormat('h:mm a').format(now)),
      'isScheduled': false,
      'createdAt': now,
      'updatedAt': now,
    };

    final batch = FirebaseFirestore.instance.batch();

    // Add to main orders collection
    final mainOrderRef = FirebaseFirestore.instance
        .collection('orders')
        .doc(_orderId);
    batch.set(mainOrderRef, orderData);

    // Add to user's orders collection
    final userOrderRef = FirebaseFirestore.instance
        .collection('users')
        .doc(widget.userId)
        .collection('orders')
        .doc(_orderId);
    batch.set(userOrderRef, orderData);

    await batch.commit();
  }

  Future<void> _cleanupTempScheduledOrders() async {
    try {
      final uid = widget.userId;

      // Root collection cleanup
      final rootTemp = await FirebaseFirestore.instance
          .collection('scheduledOrders')
          .where('userId', isEqualTo: uid)
          .where('status', isEqualTo: 'temporary')
          .get();

      final userTemp = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .collection('scheduledOrders')
          .where('status', isEqualTo: 'temporary')
          .get();

      final batch = FirebaseFirestore.instance.batch();
      for (final doc in rootTemp.docs) {
        batch.delete(doc.reference);
      }
      for (final doc in userTemp.docs) {
        batch.delete(doc.reference);
      }

      if (rootTemp.docs.isNotEmpty || userTemp.docs.isNotEmpty) {
        await batch.commit();
      }
    } catch (e) {
      debugPrint('Error cleaning temporary scheduled orders: $e');
    }
  }

  String _getMealTypeFromTime(String time) {
    try {
      final timeParts = time.split(' ');
      final hourMinute = timeParts[0].split(':');
      final hour = int.parse(hourMinute[0]);
      final isPM = timeParts.length > 1 && timeParts[1].toUpperCase() == 'PM';

      final actualHour = isPM && hour != 12 ? hour + 12 : hour;

      if (actualHour >= 6 && actualHour < 11) return 'Breakfast';
      if (actualHour >= 11 && actualHour < 17) return 'Lunch';
      return 'Dinner';
    } catch (e) {
      return 'Lunch';
    }
  }

  /* ------- pure ui helpers ------- */
  Widget _sectionHeader(String title) => Text(
    title,
    style: GoogleFonts.inter(
      fontSize: ScalingUtils.getResponsiveFontSize(16),
      fontWeight: FontWeight.w600,
      color: Colors.black87,
    ),
  );

  Widget _infoRow(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Text(
          '$label:',
          style: GoogleFonts.inter(
            fontSize: ScalingUtils.getResponsiveFontSize(12),
            fontWeight: FontWeight.w600,
            color: Colors.grey[700],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: GoogleFonts.inter(
            fontSize: ScalingUtils.getResponsiveFontSize(12),
            color: Colors.grey[700],
          ),
        ),
      ],
    ),
  );

  String _validationMessage() {
    if (!_isScheduled && (_cart?.items.isEmpty ?? true)) {
      return 'Your cart is empty';
    }

    if (!_allSectionsDone) return 'Please complete all sections above';
    if (!_isScheduled &&
        _deliveryOption == 'delivery' &&
        _addressController.text.isEmpty) {
      return 'Please enter your delivery address';
    }
    if (!_isScheduled && _phoneController.text.isEmpty) {
      return 'Please enter your phone number';
    }
    if (!_paymentOk) {
      switch (_selectedPaymentMethod) {
        case 'cash':
          return 'Please confirm cash payment and enter valid amount';
        case 'qr':
          return 'Please upload payment proof';
        default:
          return 'Card payment not available yet';
      }
    }
    return '';
  }

  Future<void> _showConfirmationDialog(String id) async {
    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.green[50],
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check, size: 30, color: Colors.green),
            ),
            const SizedBox(height: 16),
            Text(
              'Order Confirmed!',
              style: GoogleFonts.inter(
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _isScheduled
                  ? 'Your scheduled orders have been placed successfully'
                  : 'Your order has been placed successfully',
              style: GoogleFonts.inter(fontSize: 14, color: Colors.grey[600]),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Order ID: $id',
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: Colors.grey[700],
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _isScheduled
                  ? 'Your orders will be delivered as scheduled'
                  : 'Estimated delivery time: 30-45 minutes',
              style: GoogleFonts.inter(
                fontSize: 12,
                color: Colors.green[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Navigator.of(context).pop,
            child: Text(
              'Continue',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /* ------- data mappers ------- */
  Map<String, dynamic> _cartItemToMap(CartItem it) => {
    'title': it.item.title,
    'quantity': it.quantity,
    'price': it.item.price,
    'totalPrice': it.item.price * it.quantity,
    'calories': it.item.calories * it.quantity,
    'protein': it.item.protein * it.quantity,
    'carbs': it.item.carbs * it.quantity,
    'fats': it.item.fats * it.quantity,
  };

  String _formatTimeOfDay(TimeOfDay t) {
    final h = t.hourOfPeriod;
    final m = t.minute.toString().padLeft(2, '0');
    final p = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$h:$m $p';
  }
}
