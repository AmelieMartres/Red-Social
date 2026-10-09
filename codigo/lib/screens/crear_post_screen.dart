import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crop_your_image/crop_your_image.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'media_service.dart';
import 'mingle_utils.dart';
import 'notification_service.dart';
import 'social_service.dart';

class CrearPostScreen extends StatefulWidget {
  const CrearPostScreen({super.key});

  @override
  State<CrearPostScreen> createState() => _CrearPostScreenState();
}

class _CrearPostScreenState extends State<CrearPostScreen> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _linkController = TextEditingController();
  final TextEditingController _ubicacionController = TextEditingController();
  final TextEditingController _preguntaController = TextEditingController();
  final List<TextEditingController> _opcionesControllers = [
    TextEditingController(),
    TextEditingController(),
  ];
  final ImagePicker _picker = ImagePicker();

  final List<Uint8List> _imagenesRecortadas = [];
  Uint8List? _videoBytes;
  String _videoNombre = '';

  bool _mostrarLink = false;
  bool _mostrarEncuesta = false;
  bool _mostrarUbicacion = false;
  bool _subiendo = false;
  String _estadoSubida = '';

  int get _maxImagenes => MediaService.cloudinaryConfigurado ? 10 : 4;

  @override
  void dispose() {
    _textController.dispose();
    _linkController.dispose();
    _ubicacionController.dispose();
    _preguntaController.dispose();
    for (final c in _opcionesControllers) {
      c.dispose();
    }
    super.dispose();
  }

  // ================= FOTOS =================
  Future<void> _seleccionarImagen() async {
    if (_imagenesRecortadas.length >= _maxImagenes) {
      mostrarMensaje(context, 'Máximo $_maxImagenes fotos por publicación.', error: true);
      return;
    }
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
      );
      if (pickedFile == null) return;
      final Uint8List originalBytes = await pickedFile.readAsBytes();
      if (!mounted) return;

      final Uint8List? fotoProcesada = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(builder: (context) => CropImageScreen(imageBytes: originalBytes)),
      );

      if (fotoProcesada != null) {
        setState(() {
          _imagenesRecortadas.add(fotoProcesada);
          _videoBytes = null; // o fotos o video
        });
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'Error al seleccionar imagen: $e', error: true);
    }
  }

  // ================= VIDEO =================
  Future<void> _seleccionarVideo() async {
    if (!MediaService.cloudinaryConfigurado) {
      mostrarMensaje(
        context,
        'Para subir videos tenés que configurar Cloudinary en media_service.dart (es gratis).',
        error: true,
      );
      return;
    }
    try {
      final XFile? video = await _picker.pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 60),
      );
      if (video == null) return;
      final bytes = await video.readAsBytes();
      if (bytes.lengthInBytes > 50 * 1024 * 1024) {
        if (mounted) mostrarMensaje(context, 'El video es muy pesado (máx. 50 MB).', error: true);
        return;
      }
      setState(() {
        _videoBytes = bytes;
        _videoNombre = video.name.isNotEmpty ? video.name : 'video.mp4';
        _imagenesRecortadas.clear();
      });
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'Error al seleccionar video: $e', error: true);
    }
  }

  // ================= PUBLICAR =================
  Future<void> _publicar() async {
    final user = FirebaseAuth.instance.currentUser;
    final texto = _textController.text.trim();
    final link = _mostrarLink ? _linkController.text.trim() : '';
    final ubicacion = _mostrarUbicacion ? _ubicacionController.text.trim() : '';

    if (user == null) {
      mostrarMensaje(context, 'Debés iniciar sesión para publicar.', error: true);
      return;
    }

    Map<String, dynamic>? encuesta;
    if (_mostrarEncuesta) {
      final pregunta = _preguntaController.text.trim();
      final opciones = _opcionesControllers.map((c) => c.text.trim()).where((t) => t.isNotEmpty).toList();
      if (pregunta.isEmpty || opciones.length < 2) {
        mostrarMensaje(context, 'La encuesta necesita una pregunta y al menos 2 opciones.', error: true);
        return;
      }
      encuesta = {'pregunta': pregunta, 'opciones': opciones, 'votos': {}};
    }

    if (texto.isEmpty && _imagenesRecortadas.isEmpty && _videoBytes == null && link.isEmpty && encuesta == null) {
      mostrarMensaje(context, 'Escribí algo o agregá fotos, video, enlace o encuesta.', error: true);
      return;
    }

    setState(() {
      _subiendo = true;
      _estadoSubida = 'Preparando...';
    });

    try {
      final List<String> imageUrls = [];
      for (int i = 0; i < _imagenesRecortadas.length; i++) {
        setState(() => _estadoSubida = 'Subiendo foto ${i + 1} de ${_imagenesRecortadas.length}...');
        imageUrls.add(await MediaService.subirImagen(_imagenesRecortadas[i]));
      }

      String videoUrl = '';
      if (_videoBytes != null) {
        setState(() => _estadoSubida = 'Subiendo video...');
        videoUrl = await MediaService.subirVideo(_videoBytes!, _videoNombre);
      }

      setState(() => _estadoSubida = 'Publicando...');
      final ref = await FirebaseFirestore.instance.collection('posts').add({
        'autorId': user.uid,
        'descripcion': texto,
        'imagenes': imageUrls,
        'videoUrl': videoUrl,
        'link': link,
        'ubicacion': ubicacion,
        'encuesta': encuesta,
        'hashtags': extraerHashtags(texto),
        'menciones': extraerMenciones(texto),
        'likes': [],
        'likesCount': 0,
        'comentariosCount': 0,
        'compartidosCount': 0,
        'fecha': FieldValue.serverTimestamp(),
      });

      // Avisos sin hacer esperar al usuario
      _notificarSeguidores(user.uid, ref.id);
      SocialService.notificarMenciones(
        texto: texto,
        titulo: 'Te mencionaron 📣',
        mensaje: 'Te mencionaron en una publicación.',
        referenciaId: ref.id,
      );

      if (mounted) {
        Navigator.pop(context);
        mostrarMensaje(context, '¡Publicación creada!');
      }
    } catch (e) {
      final detalle = e.toString();
      if (mounted) {
        mostrarMensaje(
          context,
          detalle.contains('exceeds the maximum') || detalle.contains('too large')
              ? 'Las fotos pesan demasiado. Probá con menos fotos o configurá Cloudinary.'
              : 'Error al publicar: $e',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _subiendo = false);
    }
  }

  Future<void> _notificarSeguidores(String uid, String postId) async {
    try {
      final yo = Usuario.fromMap(
        uid,
        (await FirebaseFirestore.instance.collection('users').doc(uid).get()).data(),
      );
      for (final seguidorId in yo.seguidores) {
        NotificationService.enviarNotificacion(
          usuarioDestinoId: seguidorId,
          titulo: 'Nueva publicación 📸',
          mensaje: '${yo.nombre} acaba de compartir una nueva publicación.',
          tipo: 'nuevo_post',
          referenciaId: postId,
        );
      }
    } catch (e) {
      debugPrint('Error al notificar seguidores: $e');
    }
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MingleColors.fondo,
      appBar: mingleAppBar(
        'Nueva publicación',
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12.0),
            child: TextButton(
              onPressed: _subiendo ? null : _publicar,
              style: TextButton.styleFrom(
                backgroundColor: Colors.white.withAlpha(51),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              child: _subiendo
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Text('Publicar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_subiendo)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    const LinearProgressIndicator(),
                    const SizedBox(height: 6),
                    Text(_estadoSubida, style: const TextStyle(color: MingleColors.violeta)),
                  ],
                ),
              ),
            _tarjeta(
              TextField(
                controller: _textController,
                maxLines: 5,
                minLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: '¿Qué estás pensando? Usá #hashtags y @menciones',
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 12),

            // ---------- Fotos ----------
            if (_imagenesRecortadas.isNotEmpty) ...[
              SizedBox(
                height: 120,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _imagenesRecortadas.length,
                  itemBuilder: (context, index) {
                    return Stack(
                      children: [
                        Container(
                          margin: const EdgeInsets.only(right: 10),
                          width: 120,
                          height: 120,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.memory(_imagenesRecortadas[index], fit: BoxFit.cover),
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 14,
                          child: GestureDetector(
                            onTap: () => setState(() => _imagenesRecortadas.removeAt(index)),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
                              child: const Icon(Icons.close, color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ---------- Video ----------
            if (_videoBytes != null) ...[
              _tarjeta(
                Row(
                  children: [
                    const Icon(Icons.videocam, color: MingleColors.violeta),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_videoNombre, overflow: TextOverflow.ellipsis)),
                    Text('${(_videoBytes!.lengthInBytes / (1024 * 1024)).toStringAsFixed(1)} MB'),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() => _videoBytes = null),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ---------- Enlace ----------
            if (_mostrarLink) ...[
              _tarjeta(
                TextField(
                  controller: _linkController,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    icon: Icon(Icons.link, color: MingleColors.violeta),
                    hintText: 'https://...',
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ---------- Ubicación ----------
            if (_mostrarUbicacion) ...[
              _tarjeta(
                TextField(
                  controller: _ubicacionController,
                  decoration: const InputDecoration(
                    icon: Icon(Icons.location_on_outlined, color: MingleColors.violeta),
                    hintText: '¿Dónde estás? Ej: Buenos Aires',
                    border: InputBorder.none,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ---------- Encuesta ----------
            if (_mostrarEncuesta) ...[
              _tarjeta(
                Column(
                  children: [
                    TextField(
                      controller: _preguntaController,
                      decoration: const InputDecoration(
                        icon: Icon(Icons.poll_outlined, color: MingleColors.violeta),
                        hintText: 'Pregunta de la encuesta',
                      ),
                    ),
                    ...List.generate(_opcionesControllers.length, (i) {
                      return Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _opcionesControllers[i],
                              decoration: InputDecoration(hintText: 'Opción ${i + 1}'),
                            ),
                          ),
                          if (_opcionesControllers.length > 2)
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: () => setState(() {
                                _opcionesControllers.removeAt(i).dispose();
                              }),
                            ),
                        ],
                      );
                    }),
                    if (_opcionesControllers.length < 4)
                      TextButton.icon(
                        onPressed: () => setState(() => _opcionesControllers.add(TextEditingController())),
                        icon: const Icon(Icons.add),
                        label: const Text('Agregar opción'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // ---------- Herramientas ----------
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _herramienta(Icons.add_photo_alternate_outlined, 'Fotos', false, _seleccionarImagen),
                _herramienta(Icons.videocam_outlined, 'Video', _videoBytes != null, _seleccionarVideo),
                _herramienta(Icons.link, 'Enlace', _mostrarLink, () => setState(() => _mostrarLink = !_mostrarLink)),
                _herramienta(Icons.poll_outlined, 'Encuesta', _mostrarEncuesta,
                    () => setState(() => _mostrarEncuesta = !_mostrarEncuesta)),
                _herramienta(Icons.location_on_outlined, 'Ubicación', _mostrarUbicacion,
                    () => setState(() => _mostrarUbicacion = !_mostrarUbicacion)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjeta(Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
      child: child,
    );
  }

  Widget _herramienta(IconData icono, String texto, bool activo, VoidCallback onTap) {
    return ActionChip(
      onPressed: _subiendo ? null : onTap,
      avatar: Icon(icono, color: activo ? Colors.white : MingleColors.violeta, size: 18),
      label: Text(texto, style: TextStyle(color: activo ? Colors.white : MingleColors.violeta)),
      backgroundColor: activo ? MingleColors.violeta : Colors.white,
      side: const BorderSide(color: MingleColors.violeta),
    );
  }
}

// =====================================================================
//  RECORTE DE IMAGEN (igual que tenías)
// =====================================================================
class CropImageScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final bool circular;

  const CropImageScreen({super.key, required this.imageBytes, this.circular = false});

  @override
  State<CropImageScreen> createState() => _CropImageScreenState();
}

class _CropImageScreenState extends State<CropImageScreen> {
  final _cropController = CropController();
  bool _recortando = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        title: const Text('Ajustar imagen', style: TextStyle(color: Colors.white, fontSize: 18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: _recortando
                ? const SizedBox(
                    width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.check, color: Colors.white, size: 28),
            onPressed: _recortando
                ? null
                : () {
                    setState(() => _recortando = true);
                    _cropController.crop();
                  },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Crop(
              image: widget.imageBytes,
              controller: _cropController,
              onCropped: (croppedData) {
                switch (croppedData) {
                  case CropSuccess(:final croppedImage):
                    Navigator.pop(context, croppedImage);
                  case CropFailure():
                    setState(() => _recortando = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Error al procesar la imagen')),
                    );
                }
              },
              aspectRatio: 1 / 1,
              withCircleUi: widget.circular,
              baseColor: Colors.black,
              maskColor: Colors.black.withOpacity(0.6),
              interactive: true,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            color: Colors.black,
            child: const Text(
              'Mové y pellizcá la imagen para encuadrarla',
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
