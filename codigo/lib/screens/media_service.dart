import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

/// Reemplaza al viejo profile_service.dart.
///
/// - IMÁGENES: si configuraste Cloudinary se suben ahí. Si no, se comprimen
///   y se guardan como texto base64 dentro de Firestore (funciona igual).
/// - VIDEOS: necesitan Cloudinary sí o sí (Firestore no aguanta archivos grandes).
///
/// Cloudinary es gratis: cloudinary.com -> crear cuenta -> Settings -> Upload ->
/// "Add upload preset" -> Signing mode: UNSIGNED. Copiá el cloud name y el preset acá.
class MediaService {
  static const String cloudName = 'TU_CLOUD_NAME_AQUI';
  static const String uploadPreset = 'TU_UPLOAD_PRESET_AQUI';

  static bool get cloudinaryConfigurado =>
      !cloudName.startsWith('TU_') && !uploadPreset.startsWith('TU_');

  /// Achica la imagen, corrige la rotación de la cámara y la pasa a JPG
  static Uint8List comprimirImagen(Uint8List bytes, {int maxLado = 1080, int calidad = 75}) {
    try {
      final original = img.decodeImage(bytes);
      if (original == null) return bytes;
      img.Image imagen = img.bakeOrientation(original);
      if (imagen.width > maxLado || imagen.height > maxLado) {
        imagen = imagen.width >= imagen.height
            ? img.copyResize(imagen, width: maxLado)
            : img.copyResize(imagen, height: maxLado);
      }
      return Uint8List.fromList(img.encodeJpg(imagen, quality: calidad));
    } catch (e) {
      debugPrint('No se pudo comprimir la imagen: $e');
      return bytes;
    }
  }

  /// Devuelve una URL (Cloudinary) o un "data:image/jpeg;base64,..." listo para guardar
  static Future<String> subirImagen(Uint8List bytes, {int maxLado = 1080, int calidad = 75}) async {
    final comprimida = comprimirImagen(bytes, maxLado: maxLado, calidad: calidad);

    if (cloudinaryConfigurado) {
      final url = await _subirACloudinary(
        comprimida,
        'imagen_${DateTime.now().millisecondsSinceEpoch}.jpg',
        'image',
      );
      if (url != null) return url;
    }

    // Sin Cloudinary: base64 dentro de Firestore (máximo 1 MB por documento),
    // así que comprimimos bastante más.
    Uint8List finalBytes = comprimirImagen(bytes, maxLado: maxLado > 800 ? 800 : maxLado, calidad: 65);
    if (finalBytes.lengthInBytes > 180000) {
      finalBytes = comprimirImagen(bytes, maxLado: 600, calidad: 55);
    }
    return 'data:image/jpeg;base64,${base64Encode(finalBytes)}';
  }

  static Future<String> subirVideo(Uint8List bytes, String nombreArchivo) async {
    if (!cloudinaryConfigurado) {
      throw Exception('Para subir videos configurá Cloudinary en media_service.dart');
    }
    final url = await _subirACloudinary(bytes, nombreArchivo, 'video');
    if (url == null) throw Exception('No se pudo subir el video.');
    return url;
  }

  static Future<String?> _subirACloudinary(Uint8List bytes, String nombre, String tipo) async {
    try {
      final uri = Uri.parse('https://api.cloudinary.com/v1_1/$cloudName/$tipo/upload');
      final request = http.MultipartRequest('POST', uri)
        ..fields['upload_preset'] = uploadPreset
        ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: nombre));

      final response = await request.send();
      final body = await response.stream.bytesToString();

      if (response.statusCode == 200) {
        return jsonDecode(body)['secure_url'] as String?;
      }
      debugPrint('Error Cloudinary ${response.statusCode}: $body');
      return null;
    } catch (e) {
      debugPrint('Error subiendo a Cloudinary: $e');
      return null;
    }
  }
}
