import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'media_service.dart';
import 'mingle_utils.dart';

/// Historias temporales: se borran solas de la vista a las 24 horas (campo expiraEn)
class CrearHistoriaScreen extends StatefulWidget {
  const CrearHistoriaScreen({super.key});

  @override
  State<CrearHistoriaScreen> createState() => _CrearHistoriaScreenState();
}

class _CrearHistoriaScreenState extends State<CrearHistoriaScreen> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _textoController = TextEditingController();
  Uint8List? _imagen;
  int _fondo = 0;
  bool _publicando = false;

  @override
  void dispose() {
    _textoController.dispose();
    super.dispose();
  }

  Future<void> _elegirImagen(ImageSource origen) async {
    try {
      final XFile? archivo = await _picker.pickImage(
        source: origen,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (archivo == null) return;
      final bytes = await archivo.readAsBytes();
      setState(() => _imagen = bytes);
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo abrir la imagen: $e', error: true);
    }
  }

  Future<void> _publicar() async {
    final user = FirebaseAuth.instance.currentUser;
    final texto = _textoController.text.trim();
    if (user == null) return;
    if (_imagen == null && texto.isEmpty) {
      mostrarMensaje(context, 'Elegí una foto o escribí un texto.', error: true);
      return;
    }

    setState(() => _publicando = true);
    try {
      String imagenUrl = '';
      if (_imagen != null) {
        imagenUrl = await MediaService.subirImagen(_imagen!, maxLado: 1080);
      }

      final yo = await UserCache.obtener(user.uid);
      final ahora = DateTime.now();

      await FirebaseFirestore.instance.collection('historias').add({
        'autorId': user.uid,
        'autorNombre': yo.nombre,
        'fotoUrl': yo.foto.startsWith('data:') ? '' : yo.foto,
        'imagenUrl': imagenUrl,
        'texto': texto,
        'colorFondo': _fondo,
        'vistas': [],
        'fecha': FieldValue.serverTimestamp(),
        'expiraEn': Timestamp.fromDate(ahora.add(const Duration(hours: 24))),
      });

      if (mounted) {
        Navigator.pop(context);
        mostrarMensaje(context, '¡Historia publicada! Dura 24 horas.');
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo publicar: $e', error: true);
    } finally {
      if (mounted) setState(() => _publicando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colores = fondosHistoria[_fondo];

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Nueva historia'),
        actions: [
          TextButton(
            onPressed: _publicando ? null : _publicar,
            child: _publicando
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Compartir',
                    style: TextStyle(color: MingleColors.rosaNeon, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: _imagen == null
                    ? LinearGradient(colors: colores, begin: Alignment.topLeft, end: Alignment.bottomRight)
                    : null,
                color: _imagen == null ? null : Colors.black,
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_imagen != null) Image.memory(_imagen!, fit: BoxFit.contain),
                  Align(
                    alignment: _imagen == null ? Alignment.center : Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: _imagen == null ? Colors.transparent : Colors.black45,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: TextField(
                          controller: _textoController,
                          maxLines: null,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: _imagen == null ? 26 : 18,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Escribí algo...',
                            hintStyle: TextStyle(color: Colors.white60),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_imagen != null)
                    Positioned(
                      top: 10,
                      right: 10,
                      child: IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: () => setState(() => _imagen = null),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_imagen == null)
            SizedBox(
              height: 50,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: fondosHistoria.length,
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => setState(() => _fondo = i),
                  child: Container(
                    width: 40,
                    margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: fondosHistoria[i]),
                      border: Border.all(color: Colors.white, width: _fondo == i ? 3 : 1),
                    ),
                  ),
                ),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _elegirImagen(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Galería'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _elegirImagen(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Cámara'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
