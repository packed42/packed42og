import 'dart:convert';
import 'dart:io';
import 'dart:typed_data'; // ADD THIS IMPORT
import 'package:image/image.dart' as img;
import 'package:flutter/widgets.dart';

class ImageService {
  // Convert image to Base64 with compression
  static Future<String?> imageToBase64(
    String imagePath, {
    int maxWidth = 800,
    int maxHeight = 800,
    int quality = 80,
  }) async {
    try {
      final File imageFile = File(imagePath);
      if (!imageFile.existsSync()) {
        print('❌ Image file does not exist: $imagePath');
        return null;
      }

      // Read original image
      final Uint8List originalBytes = await imageFile.readAsBytes();

      // Check if file is empty
      if (originalBytes.isEmpty) {
        print('❌ Image file is empty');
        return null;
      }

      // Decode and resize image
      final originalImage = img.decodeImage(originalBytes);
      if (originalImage == null) {
        print('❌ Failed to decode image');
        return null;
      }

      print(
        '📊 Original image size: ${originalImage.width}x${originalImage.height}',
      );

      // Calculate new dimensions while maintaining aspect ratio
      int newWidth = originalImage.width;
      int newHeight = originalImage.height;

      if (originalImage.width > maxWidth || originalImage.height > maxHeight) {
        final ratio = originalImage.width / originalImage.height;
        if (ratio > 1) {
          // Landscape
          newWidth = maxWidth;
          newHeight = (maxWidth / ratio).toInt();
        } else {
          // Portrait or square
          newHeight = maxHeight;
          newWidth = (maxHeight * ratio).toInt();
        }
      }

      print('📊 Resized to: ${newWidth}x$newHeight');

      // Resize image
      final resizedImage = img.copyResize(
        originalImage,
        width: newWidth,
        height: newHeight,
        interpolation: img.Interpolation.average,
      );

      // Encode to JPEG with quality setting
      final List<int> compressedBytes = img.encodeJpg(
        resizedImage,
        quality: quality,
      );

      // Convert to Base64
      final base64String =
          'data:image/jpeg;base64,${base64Encode(compressedBytes)}';

      // Check size (Firestore has 1MB document limit, Base64 is ~33% larger)
      final estimatedBinarySize = base64String.length * 0.75;
      print('📊 Base64 string length: ${base64String.length} chars');
      print('📊 Estimated binary size: ${estimatedBinarySize.toInt()} bytes');

      if (estimatedBinarySize > 900000) {
        // Keep under 900KB for safety
        print('⚠️ Image too large, compressing further');
        return await imageToBase64(
          imagePath,
          maxWidth: maxWidth ~/ 2,
          maxHeight: maxHeight ~/ 2,
          quality: quality ~/ 2,
        );
      }

      print('✅ Image converted to Base64 successfully');
      return base64String;
    } catch (e) {
      print('❌ Error converting image to Base64: $e');
      print('❌ Stack trace: ${e.toString()}');
      return null;
    }
  }

  // Decode Base64 to Image widget
  static Image? base64ToImageWidget(String? base64String) {
    if (base64String == null || !base64String.startsWith('data:image')) {
      return null;
    }

    try {
      // Remove data URL prefix
      final base64Data = base64String.split(',').last;
      final Uint8List bytes = base64Decode(base64Data);
      return Image.memory(bytes, fit: BoxFit.cover);
    } catch (e) {
      print('❌ Error decoding Base64 image: $e');
      return null;
    }
  }

  // Alternative: Convert Base64 to bytes only (without creating Image widget)
  static Uint8List? base64ToBytes(String? base64String) {
    if (base64String == null || !base64String.startsWith('data:image')) {
      return null;
    }

    try {
      final base64Data = base64String.split(',').last;
      return base64Decode(base64Data);
    } catch (e) {
      print('❌ Error decoding Base64 to bytes: $e');
      return null;
    }
  }

  // Check if a string is a Base64 image
  static bool isBase64Image(String? imagePath) {
    return imagePath != null && imagePath.startsWith('data:image');
  }

  // Check if a string is a URL
  static bool isUrl(String? imagePath) {
    return imagePath != null &&
        (imagePath.startsWith('http://') || imagePath.startsWith('https://'));
  }

  // Check if a string is a local file path
  static bool isLocalFile(String? imagePath) {
    return imagePath != null &&
        !isBase64Image(imagePath) &&
        !isUrl(imagePath) &&
        imagePath.contains('/');
  }
}
