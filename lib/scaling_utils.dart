import 'package:flutter/material.dart';

/// A comprehensive scaling utility class that provides responsive scaling
/// based on screen size and device pixel ratio for optimal UI across all devices.
class ScalingUtils {
  static late double _devicePixelRatio;
  static late Size _screenSize;
  static late String _screenSizeCategory;
  static late String _deviceDensityCategory;
  static late double _scalingFactor;
  static late double _fontScalingFactor;

  // Base layout factors
  static const double _baseGreetingFontSizeFactor = 0.06;
  static const double _baseMessageFontSizeFactor = 0.03;
  static const double _baseImageWidthFactor = 0.8;
  static const double _baseImageHeightFactor = 1.0;
  static const double _baseSmallSpacingFactor = 0.005;
  static const double _baseMediumSpacingFactor = 0.01;
  static const double _baseLargeSpacingFactor = 0.02;
  static const double _baseExtraLargeSpacingFactor = 0.03;
  static const double _baseTitleFontSizeFactor = 0.025;
  static const double _baseSubtitleFontSizeFactor = 0.025;
  static const double _baseSwipeHintFontSizeFactor = 0.03;
  static const double _baseDotSizeFactor = 0.02;
  static const double _baseDotSpacingFactor = 0.008;
  static const double _baseSidePaddingFactor = 0.08;
  static const double _baseRightPaddingFactor = 0.05;
  static const double _baseTopPaddingFactor = 0.01;
  static const double _baseIconSizeFactor = 0.15;
  static const double _baseFallbackTextSizeFactor = 0.035;
  static const double _baseFallbackSmallTextSizeFactor = 0.025;
  static const double _baseFallbackTinyTextSizeFactor = 0.02;
  static const double _baseSwipeHintPaddingHorizontal = 0.04;
  static const double _baseSwipeHintPaddingVertical = 0.015;
  static const double _baseSwipeHintPositionFactor = 0.03;

  // NEW: Button sizing factors
  static const double _baseButtonHeightFactor = 0.06;
  static const double _baseButtonWidthFactor = 0.4;
  static const double _baseCardPaddingFactor = 0.024;
  static const double _baseMealIconSizeFactor = 0.08;
  static const double _baseMealSummarySizeFactor = 0.13;

  // Base font sizes in logical pixels
  static const double _baseGreetingFontSize = 28.0;
  static const double _baseMessageFontSize = 14.0;
  static const double _baseTitleFontSize = 16.0;
  static const double _baseSubtitleFontSize = 16.0;
  static const double _baseSwipeHintFontSize = 14.0;
  static const double _baseFallbackFontSize = 16.0;
  static const double _baseFallbackSmallFontSize = 12.0;
  static const double _baseFallbackTinyFontSize = 10.0;

  /// Initialize the scaling utils with current device context
  /// This should be called once at the beginning of each screen build
  static void initialize(BuildContext context, BoxConstraints constraints) {
    final mediaQuery = MediaQuery.of(context);
    _screenSize = Size(constraints.maxWidth, constraints.maxHeight);
    _devicePixelRatio = mediaQuery.devicePixelRatio;

    _detectScreenSize();
    _detectDevicePixelRatio();
    _scalingFactor = _calculateScalingFactor();
    _fontScalingFactor = _calculateFontScalingFactor();

    _logDeviceInfo();
  }

  static void initializeWithContext(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    _screenSize = Size(mediaQuery.size.width, mediaQuery.size.height);
    _devicePixelRatio = mediaQuery.devicePixelRatio;

    _detectScreenSize();
    _detectDevicePixelRatio();
    _scalingFactor = _calculateScalingFactor();
    _fontScalingFactor = _calculateFontScalingFactor();

    _logDeviceInfo();
  }

  /// Detect screen size category
  static void _detectScreenSize() {
    if (_screenSize.width < 600) {
      _screenSizeCategory = 'Small (Phone)';
    } else if (_screenSize.width < 900) {
      _screenSizeCategory = 'Medium (Large Phone/Tablet)';
    } else {
      _screenSizeCategory = 'Large (Tablet/Desktop)';
    }
  }

  /// Detect device pixel ratio category
  static void _detectDevicePixelRatio() {
    if (_devicePixelRatio < 2.3) {
      _deviceDensityCategory = 'Low Density';
    } else if (_devicePixelRatio < 2.7) {
      _deviceDensityCategory = 'Medium Density';
    } else if (_devicePixelRatio < 3.5) {
      _deviceDensityCategory = 'High Density';
    } else {
      _deviceDensityCategory = 'Extra High Density';
    }
  }

  /// Calculate responsive scaling factor based on screen size and density
  static double _calculateScalingFactor() {
    double screenSizeFactor = 1.0;
    double densityFactor = 1.0;

    // Adjust based on screen size
    if (_screenSize.width < 390) {
      screenSizeFactor = 0.8;
    } else if (_screenSize.width < 440) {
      screenSizeFactor = 1.0;
    } else {
      screenSizeFactor = 1.15;
    }

    // Adjust based on pixel density
    if (_devicePixelRatio < 2.0) {
      densityFactor = 1.1;
    } else if (_devicePixelRatio < 2.7) {
      densityFactor = 1.0;
    } else if (_devicePixelRatio < 3.5) {
      densityFactor = 0.6;
    } else {
      densityFactor = 0.9;
    }

    return (screenSizeFactor * 0.7) + (densityFactor * 0.3);
  }

  /// Calculate font scaling factor with different rules for readability
  static double _calculateFontScalingFactor() {
    double screenSizeFontFactor = 1.0;
    double densityFontFactor = 1.0;

    // Font scaling based on screen size
    if (_screenSize.width < 390) {
      screenSizeFontFactor = 0.4;
    } else if (_screenSize.width < 400) {
      screenSizeFontFactor = 0.5;
    } else if (_screenSize.width < 420) {
      screenSizeFontFactor = 0.7;
    } else {
      screenSizeFontFactor = 1.2;
    }

    // Font scaling based on pixel density
    if (_devicePixelRatio < 1.5) {
      densityFontFactor = 1.2;
    } else if (_devicePixelRatio < 2.7) {
      densityFontFactor = 0.7;
    } else if (_devicePixelRatio < 3.5) {
      densityFontFactor = 0.4;
    } else {
      densityFontFactor = 0.5;
    }

    return (screenSizeFontFactor * 0.6) + (densityFontFactor * 0.4);
  }

  /// Log device information for debugging
  static void _logDeviceInfo() {
    print('📊 SCALING UTILS - DEVICE INFO:');
    print(
      '   - Screen Size: ${_screenSize.width.toStringAsFixed(1)} x ${_screenSize.height.toStringAsFixed(1)}',
    );
    print('   - Screen Category: $_screenSizeCategory');
    print('   - Device Pixel Ratio: ${_devicePixelRatio.toStringAsFixed(2)}');
    print('   - Density Category: $_deviceDensityCategory');
    print('   - Layout Scaling Factor: ${_scalingFactor.toStringAsFixed(2)}');
    print('   - Font Scaling Factor: ${_fontScalingFactor.toStringAsFixed(2)}');
  }

  // ========== LAYOUT SCALING GETTERS ==========

  /// Get scaled greeting font size factor
  static double get scaledGreetingFontSizeFactor =>
      _baseGreetingFontSizeFactor * _scalingFactor;

  /// Get scaled message font size factor
  static double get scaledMessageFontSizeFactor =>
      _baseMessageFontSizeFactor * _scalingFactor;

  /// Get scaled image width factor
  static double get scaledImageWidthFactor =>
      _baseImageWidthFactor * _scalingFactor;

  /// Get scaled image height factor
  static double get scaledImageHeightFactor =>
      _baseImageHeightFactor * _scalingFactor;

  /// Get scaled small spacing factor
  static double get scaledSmallSpacingFactor =>
      _baseSmallSpacingFactor * _scalingFactor;

  /// Get scaled medium spacing factor
  static double get scaledMediumSpacingFactor =>
      _baseMediumSpacingFactor * _scalingFactor;

  /// Get scaled large spacing factor
  static double get scaledLargeSpacingFactor =>
      _baseLargeSpacingFactor * _scalingFactor;

  /// Get scaled extra large spacing factor
  static double get scaledExtraLargeSpacingFactor =>
      _baseExtraLargeSpacingFactor * _scalingFactor;

  /// Get scaled title font size factor
  static double get scaledTitleFontSizeFactor =>
      _baseTitleFontSizeFactor * _scalingFactor;

  /// Get scaled subtitle font size factor
  static double get scaledSubtitleFontSizeFactor =>
      _baseSubtitleFontSizeFactor * _scalingFactor;

  /// Get scaled swipe hint font size factor
  static double get scaledSwipeHintFontSizeFactor =>
      _baseSwipeHintFontSizeFactor * _scalingFactor;

  /// Get scaled dot size factor
  static double get scaledDotSizeFactor => _baseDotSizeFactor * _scalingFactor;

  /// Get scaled dot spacing factor
  static double get scaledDotSpacingFactor =>
      _baseDotSpacingFactor * _scalingFactor;

  /// Get scaled side padding factor
  static double get scaledSidePaddingFactor =>
      _baseSidePaddingFactor * _scalingFactor;

  /// Get scaled right padding factor
  static double get scaledRightPaddingFactor =>
      _baseRightPaddingFactor * _scalingFactor;

  /// Get scaled top padding factor
  static double get scaledTopPaddingFactor =>
      _baseTopPaddingFactor * _scalingFactor;

  /// Get scaled icon size factor
  static double get scaledIconSizeFactor =>
      _baseIconSizeFactor * _scalingFactor;

  /// Get scaled fallback text size factor
  static double get scaledFallbackTextSizeFactor =>
      _baseFallbackTextSizeFactor * _scalingFactor;

  /// Get scaled fallback small text size factor
  static double get scaledFallbackSmallTextSizeFactor =>
      _baseFallbackSmallTextSizeFactor * _scalingFactor;

  /// Get scaled fallback tiny text size factor
  static double get scaledFallbackTinyTextSizeFactor =>
      _baseFallbackTinyTextSizeFactor * _scalingFactor;

  /// Get scaled swipe hint padding horizontal factor
  static double get scaledSwipeHintPaddingHorizontal =>
      _baseSwipeHintPaddingHorizontal * _scalingFactor;

  /// Get scaled swipe hint padding vertical factor
  static double get scaledSwipeHintPaddingVertical =>
      _baseSwipeHintPaddingVertical * _scalingFactor;

  /// Get scaled swipe hint position factor
  static double get scaledSwipeHintPositionFactor =>
      _baseSwipeHintPositionFactor * _scalingFactor;

  // NEW: Button and component sizing getters
  static double get scaledButtonHeightFactor =>
      _baseButtonHeightFactor * _scalingFactor;

  static double get scaledButtonWidthFactor =>
      _baseButtonWidthFactor * _scalingFactor;

  static double get scaledCardPaddingFactor =>
      _baseCardPaddingFactor * _scalingFactor;

  static double get scaledMealIconSizeFactor =>
      _baseMealIconSizeFactor * _scalingFactor;

  static double get scaledMealSummarySizeFactor =>
      _baseMealSummarySizeFactor * _scalingFactor;

  // ========== FONT SIZE GETTERS ==========

  /// Get scaled greeting font size
  static double get scaledGreetingFontSize =>
      _baseGreetingFontSize * _fontScalingFactor;

  /// Get scaled message font size
  static double get scaledMessageFontSize =>
      _baseMessageFontSize * _fontScalingFactor;

  /// Get scaled title font size
  static double get scaledTitleFontSize =>
      _baseTitleFontSize * _fontScalingFactor;

  /// Get scaled subtitle font size
  static double get scaledSubtitleFontSize =>
      _baseSubtitleFontSize * _fontScalingFactor;

  /// Get scaled swipe hint font size
  static double get scaledSwipeHintFontSize =>
      _baseSwipeHintFontSize * _fontScalingFactor;

  /// Get scaled fallback font size
  static double get scaledFallbackFontSize =>
      _baseFallbackFontSize * _fontScalingFactor;

  /// Get scaled fallback small font size
  static double get scaledFallbackSmallFontSize =>
      _baseFallbackSmallFontSize * _fontScalingFactor;

  /// Get scaled fallback tiny font size
  static double get scaledFallbackTinyFontSize =>
      _baseFallbackTinyFontSize * _fontScalingFactor;

  // ========== UTILITY METHODS ==========

  /// Get responsive font size with min and max bounds
  static double getResponsiveFontSize(
    double baseSize, {
    double minSize = 3.0,
    double maxSize = 32.0,
  }) {
    final scaledSize = baseSize * _fontScalingFactor;
    return scaledSize.clamp(minSize, maxSize);
  }

  /// Get responsive layout dimension
  static double getResponsiveDimension(double baseDimension) {
    return baseDimension * _scalingFactor;
  }

  /// Get screen width
  static double get screenWidth => _screenSize.width;

  /// Get screen height
  static double get screenHeight => _screenSize.height;

  /// Get device pixel ratio
  static double get devicePixelRatio => _devicePixelRatio;

  /// Get screen size category
  static String get screenSizeCategory => _screenSizeCategory;

  /// Get device density category
  static String get deviceDensityCategory => _deviceDensityCategory;

  /// Get current scaling factor
  static double get scalingFactor => _scalingFactor;

  /// Get current font scaling factor
  static double get fontScalingFactor => _fontScalingFactor;

  /// Get device information as a map for debugging or analytics
  static Map<String, dynamic> get deviceInfo {
    return {
      'screenWidth': _screenSize.width,
      'screenHeight': _screenSize.height,
      'screenSizeCategory': _screenSizeCategory,
      'devicePixelRatio': _devicePixelRatio,
      'densityCategory': _deviceDensityCategory,
      'scalingFactor': _scalingFactor,
      'fontScalingFactor': _fontScalingFactor,
    };
  }
}
