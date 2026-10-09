import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class ProfileService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // Tu Cloud Name y Upload Preset de Cloudinary
  final String _cloudName = "TU_CLOUD_NAME_AQUI"; 
  final String _uploadPreset = "TU_UPLOAD_PRESET_AQUI"; 

  Future<String?> subirFotoPerfilBytes(Uint8List imageBytes, String fileName) async {
    try {
      String? uid = _auth.currentUser?.uid;
      if (uid == null) return null;

      final url = Uri.parse('https://api.cloudinary.com/v1_1/$_cloudName/image/upload');
      
      // Creamos la petición enviando los bytes directo desde memoria
      final request = http.MultipartRequest('POST', url)
        ..fields['upload_preset'] = _uploadPreset
        ..files.add(
          http.MultipartFile.fromBytes(
            'file',
            imageBytes,
            filename: fileName,
          ),
        );

      final response = await request.send();

      if (response.statusCode == 200) {
        final responseData = await response.stream.bytesToString();
        final jsonMap = jsonDecode(responseData);
        
        String downloadUrl = jsonMap['secure_url'];

        // Guardamos la URL en Firestore
        await _firestore.collection('users').doc(uid).set({
          'fotoUrl': downloadUrl,
        }, SetOptions(merge: true));

        return downloadUrl;
      } else {
        print("Error en Cloudinary: ${response.statusCode}");
        return null;
      }
    } catch (e) {
      print("Error al subir foto: $e");
      return null;
    }
  }
}