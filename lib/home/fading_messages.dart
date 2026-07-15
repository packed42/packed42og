// fading_messages.dart
import 'dart:async';
import 'package:flutter/material.dart';

// Import the scaling utility

class FadingMessages extends StatefulWidget {
  final List<String> messages;
  final TextStyle? textStyle;
  final Duration duration;
  final double maxWidth; // Add maxWidth for wrapping constraint

  const FadingMessages({
    super.key,
    required this.messages,
    this.textStyle,
    this.duration = const Duration(seconds: 4),
    this.maxWidth = 200, // default max width
  });

  @override
  State<FadingMessages> createState() => _FadingMessagesState();
}

class _FadingMessagesState extends State<FadingMessages>
    with SingleTickerProviderStateMixin {
  late int _currentIndex;
  late Timer _timer;
  late AnimationController _controller;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _currentIndex = 0;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = Tween(begin: 0.0, end: 1.0).animate(_controller);

    _controller.forward();

    _timer = Timer.periodic(widget.duration, (timer) {
      _controller.reverse().then((_) {
        if (!mounted) return;
        setState(() {
          _currentIndex = (_currentIndex + 1) % widget.messages.length;
        });
        _controller.forward();
      });
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: Text(
          widget.messages[_currentIndex],
          style: widget.textStyle ?? DefaultTextStyle.of(context).style,
          softWrap: true,
        ),
      ),
    );
  }
}
