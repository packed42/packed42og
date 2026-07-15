import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:image/image.dart' as img;
import 'package:flutter/widgets.dart';
import 'package:packed42/core/logger.dart';

class ImageService {
  static Future<String?> imageToBase64(
    String imagePath, {
    int maxWidth = 800,
    int maxHeight = 800,
    int quality = 80,
  }) async {
    try {
      final File imageFile = File(imagePath);
      if (!imageFile.existsSync()) {
        appLogger.w('Image file does not exist: $imagePath');
        return null;
      }

      final Uint8List originalBytes = await imageFile.readAsBytes();
      if (originalBytes.isEmpty) {
        appLogger.w('Image file is empty');
        return null;
      }

      final originalImage = img.decodeImage(originalBytes);
      if (originalImage == null) {
        appLogger.w('Failed to decode image');
        return null;
      }

      int newWidth = originalImage.width;
      int newHeight = originalImage.height;

      if (originalImage.width > maxWidth || originalImage.height > maxHeight) {
        final ratio = originalImage.width / originalImage.height;
        if (ratio > 1) {
          newWidth = maxWidth;
          newHeight = (maxWidth / ratio).toInt();
        } else {
          newHeight = maxHeight;
          newWidth = (maxHeight * ratio).toInt();
        }
      }

      final resizedImage = img.copyResize(
        originalImage,
        width: newWidth,
        height: newHeight,
        interpolation: img.Interpolation.average,
      );

      final List<int> compressedBytes = img.encodeJpg(resizedImage, quality: quality);
      final base64String = 'data:image/jpeg;base64,${base64Encode(compressedBytes)}';

      final estimatedBinarySize = base64String.length * 0.75;
      if (estimatedBinarySize > 900000) {
        appLogger.w('Image too large, compressing further');
        return imageToBase64(
          imagePath,
          maxWidth: maxWidth ~/ 2,
          maxHeight: maxHeight ~/ 2,
          quality: quality ~/ 2,
        );
      }

      return base64String;
    } catch (e) {
      appLogger.e('Error converting image to Base64: $e');
      return null;
    }
  }

  static Image? base64ToImageWidget(String? base64String) {
    if (base64String == null || !base64String.startsWith('data:image')) {
      return null;
    }
    try {
      final base64Data = base64String.split(',').last;
      final Uint8List bytes = base64Decode(base64Data);
      return Image.memory(bytes, fit: BoxFit.cover);
    } catch (e) {
      appLogger.e('Error decoding Base64 image: $e');
      return null;
    }
  }

  static Uint8List? base64ToBytes(String? base64String) {
    if (base64String == null || !base64String.startsWith('data:image')) {
      return null;
    }
    try {
      final base64Data = base64String.split(',').last;
      return base64Decode(base64Data);
    } catch (e) {
      appLogger.e('Error decoding Base64 to bytes: $e');
      return null;
    }
  }

  static bool isBase64Image(String? imagePath) =>
      imagePath != null && imagePath.startsWith('data:image');

  static bool isUrl(String? imagePath) =>
      imagePath != null &&
      (imagePath.startsWith('http://') || imagePath.startsWith('https://'));

  static bool isLocalFile(String? imagePath) =>
      imagePath != null &&
      !isBase64Image(imagePath) &&
      !isUrl(imagePath) &&
      imagePath.contains('/');
}
