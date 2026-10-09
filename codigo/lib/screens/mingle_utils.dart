import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

// =====================================================================
//  COLORES Y ESTILO
// =====================================================================
class MingleColors {
  static const Color rosaNeon = Color(0xFFFF409F);
  static const Color violeta = Color(0xFF7B2CBF);
  static const Color fondo = Color(0xFFF4F3F9);

  static const LinearGradient gradiente = LinearGradient(
    colors: [violeta, rosaNeon],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

/// Fondos para historias de solo texto
const List<List<Color>> fondosHistoria = [
  [Color(0xFF7B2CBF), Color(0xFFFF409F)],
  [Color(0xFF1D976C), Color(0xFF93F9B9)],
  [Color(0xFFFF512F), Color(0xFFF09819)],
  [Color(0xFF2193B0), Color(0xFF6DD5ED)],
  [Color(0xFF232526), Color(0xFF414345)],
];

AppBar mingleAppBar(
  String titulo, {
  List<Widget>? actions,
  bool mostrarAtras = true,
  Widget? tituloWidget,
}) {
  return AppBar(
    title: tituloWidget ??
        Text(titulo, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
    iconTheme: const IconThemeData(color: Colors.white),
    foregroundColor: Colors.white,
    automaticallyImplyLeading: mostrarAtras,
    actions: actions,
    flexibleSpace: Container(decoration: const BoxDecoration(gradient: MingleColors.gradiente)),
  );
}

void mostrarMensaje(BuildContext context, String texto, {bool error = false}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(texto),
      backgroundColor: error ? Colors.redAccent : null,
      behavior: SnackBarBehavior.floating,
    ),
  );
}

// =====================================================================
//  MODELO DE USUARIO (lee todos los nombres de campo viejos y nuevos)
// =====================================================================
List<String> listaDeStrings(dynamic valor) {
  if (valor is List) return valor.map((e) => e.toString()).toList();
  return <String>[];
}

class Usuario {
  final String uid;
  final String nombre;
  final String usuario;
  final String foto;
  final String biografia;
  final bool esPrivado;
  final List<String> seguidores;
  final List<String> siguiendo;
  final List<String> bloqueados;
  final List<String> solicitudes;
  final Map<String, String> links;
  final bool existe;

  const Usuario({
    required this.uid,
    required this.nombre,
    required this.usuario,
    required this.foto,
    required this.biografia,
    required this.esPrivado,
    required this.seguidores,
    required this.siguiendo,
    required this.bloqueados,
    required this.solicitudes,
    required this.links,
    required this.existe,
  });

  factory Usuario.vacio(String uid) => Usuario(
        uid: uid,
        nombre: 'Usuario Mingle',
        usuario: 'sin_usuario',
        foto: '',
        biografia: '',
        esPrivado: false,
        seguidores: const [],
        siguiendo: const [],
        bloqueados: const [],
        solicitudes: const [],
        links: const {},
        existe: false,
      );

  factory Usuario.fromMap(String uid, Map<String, dynamic>? d) {
    if (d == null) return Usuario.vacio(uid);
    String txt(dynamic v) => (v ?? '').toString().trim();

    final nombre = [d['nombreCompleto'], d['nombre'], d['usuario']]
        .map(txt)
        .firstWhere((s) => s.isNotEmpty, orElse: () => 'Usuario Mingle');

    final siguiendo = <String>{
      ...listaDeStrings(d['siguiendo']),
      ...listaDeStrings(d['seguidos']), // nombre viejo
    }.toList();

    final links = <String, String>{};
    for (final k in ['instagram', 'tiktok', 'pinterest', 'x', 'facebook', 'otros_links']) {
      if (txt(d[k]).isNotEmpty) links[k] = txt(d[k]);
    }

    return Usuario(
      uid: uid,
      nombre: nombre,
      usuario: txt(d['usuario']).isEmpty ? 'sin_usuario' : txt(d['usuario']),
      foto: txt(d['fotoUrl']).isNotEmpty ? txt(d['fotoUrl']) : txt(d['fotoPerfil']),
      biografia: txt(d['biografia']).isNotEmpty ? txt(d['biografia']) : txt(d['bio']),
      esPrivado: d['esPrivado'] == true,
      seguidores: listaDeStrings(d['seguidores']),
      siguiendo: siguiendo,
      bloqueados: listaDeStrings(d['bloqueados']),
      solicitudes: listaDeStrings(d['solicitudes']),
      links: links,
      existe: true,
    );
  }

  bool meBloqueo(String miUid) => bloqueados.contains(miUid);
}

/// Cache en memoria para no leer el mismo usuario 50 veces
class UserCache {
  static final Map<String, Future<Usuario>> _cache = {};

  static Future<Usuario> obtener(String uid) {
    if (uid.isEmpty) return Future.value(Usuario.vacio(''));
    return _cache.putIfAbsent(uid, () => _buscar(uid));
  }

  static Future<Usuario> _buscar(String uid) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      return Usuario.fromMap(uid, doc.data());
    } catch (_) {
      _cache.remove(uid);
      return Usuario.vacio(uid);
    }
  }

  static void invalidar(String uid) => _cache.remove(uid);
  static void limpiar() => _cache.clear();
}

// =====================================================================
//  IMÁGENES (soporta URLs normales y base64 "data:image/...")
// =====================================================================
final Map<String, Uint8List> _cacheBase64 = {};

Uint8List? _bytesDeDataUri(String url) {
  if (!url.startsWith('data:')) return null;
  return _cacheBase64.putIfAbsent(url, () {
    return base64Decode(url.substring(url.indexOf(',') + 1));
  });
}

ImageProvider? imagenProvider(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  try {
    final bytes = _bytesDeDataUri(url);
    if (bytes != null) return MemoryImage(bytes);
    return NetworkImage(url);
  } catch (_) {
    return null;
  }
}

class MingleImage extends StatelessWidget {
  final String url;
  final BoxFit fit;
  final double? width;
  final double? height;

  const MingleImage({super.key, required this.url, this.fit = BoxFit.cover, this.width, this.height});

  @override
  Widget build(BuildContext context) {
    final provider = imagenProvider(url);
    if (provider == null) {
      return Container(
        width: width,
        height: height,
        color: Colors.grey.shade200,
        child: const Icon(Icons.broken_image, color: Colors.grey),
      );
    }
    return Image(
      image: provider,
      fit: fit,
      width: width,
      height: height,
      gaplessPlayback: true,
      errorBuilder: (_, __, ___) => Container(
        width: width,
        height: height,
        color: Colors.grey.shade200,
        child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
      ),
    );
  }
}

String iniciales(String nombre) {
  final limpio = nombre.trim();
  if (limpio.isEmpty) return 'U';
  final partes = limpio.split(RegExp(r'\s+'));
  if (partes.length > 1 && partes[1].isNotEmpty) {
    return (partes[0][0] + partes[1][0]).toUpperCase();
  }
  return partes[0][0].toUpperCase();
}

class MingleAvatar extends StatelessWidget {
  final String foto;
  final String nombre;
  final double radius;

  const MingleAvatar({super.key, required this.foto, required this.nombre, this.radius = 20});

  @override
  Widget build(BuildContext context) {
    final provider = imagenProvider(foto);
    return CircleAvatar(
      radius: radius,
      backgroundColor: MingleColors.violeta,
      backgroundImage: provider,
      child: provider == null
          ? Text(
              iniciales(nombre),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: radius * 0.7),
            )
          : null,
    );
  }
}

/// Pantalla para ver una imagen en grande con zoom
class VisorImagenScreen extends StatelessWidget {
  final String url;
  const VisorImagenScreen({super.key, required this.url});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(
        child: InteractiveViewer(child: MingleImage(url: url, fit: BoxFit.contain)),
      ),
    );
  }
}

// =====================================================================
//  VIDEO
// =====================================================================
class VideoPlayerWidget extends StatefulWidget {
  final String url;
  const VideoPlayerWidget({super.key, required this.url});

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  late final VideoPlayerController _controller;
  bool _listo = false;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _inicializar();
  }

  Future<void> _inicializar() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(true);
      if (mounted) setState(() => _listo = true);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return Container(
        height: 200,
        color: Colors.black12,
        alignment: Alignment.center,
        child: const Text('No se pudo cargar el video'),
      );
    }
    if (!_listo) {
      return Container(
        height: 220,
        color: Colors.black,
        alignment: Alignment.center,
        child: const CircularProgressIndicator(color: Colors.white),
      );
    }
    return GestureDetector(
      onTap: () {
        setState(() {
          _controller.value.isPlaying ? _controller.pause() : _controller.play();
        });
      },
      child: AspectRatio(
        aspectRatio: _controller.value.aspectRatio,
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(_controller),
            if (!_controller.value.isPlaying)
              Container(
                decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                padding: const EdgeInsets.all(10),
                child: const Icon(Icons.play_arrow, color: Colors.white, size: 40),
              ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
//  TEXTO, FECHAS, ENLACES
// =====================================================================
String formatearFecha(Timestamp? timestamp) {
  if (timestamp == null) return 'Ahora';
  final fecha = timestamp.toDate();
  final diff = DateTime.now().difference(fecha);
  if (diff.inMinutes < 1) return 'Ahora';
  if (diff.inHours < 1) return 'Hace ${diff.inMinutes} m';
  if (diff.inDays < 1) return 'Hace ${diff.inHours} h';
  if (diff.inDays < 7) return 'Hace ${diff.inDays} d';
  return '${fecha.day}/${fecha.month}/${fecha.year}';
}

final RegExp _regexHashtag = RegExp(r'#([A-Za-z0-9_áéíóúÁÉÍÓÚñÑüÜ]+)');
final RegExp _regexMencion = RegExp(r'@([A-Za-z0-9_.]+)');
final RegExp _regexEtiquetas = RegExp(r'([#@][A-Za-z0-9_.áéíóúÁÉÍÓÚñÑüÜ]+)');

List<String> extraerHashtags(String texto) =>
    _regexHashtag.allMatches(texto).map((m) => m.group(1)!.toLowerCase()).toSet().toList();

List<String> extraerMenciones(String texto) =>
    _regexMencion.allMatches(texto).map((m) => m.group(1)!.toLowerCase()).toSet().toList();

/// Texto con #hashtags y @menciones resaltados
Widget textoConEtiquetas(String texto, {double fontSize = 15}) {
  final spans = <TextSpan>[];
  int inicio = 0;
  for (final m in _regexEtiquetas.allMatches(texto)) {
    if (m.start > inicio) spans.add(TextSpan(text: texto.substring(inicio, m.start)));
    spans.add(TextSpan(
      text: m.group(0),
      style: const TextStyle(color: MingleColors.violeta, fontWeight: FontWeight.w600),
    ));
    inicio = m.end;
  }
  if (inicio < texto.length) spans.add(TextSpan(text: texto.substring(inicio)));
  return RichText(
    text: TextSpan(style: TextStyle(fontSize: fontSize, color: Colors.black87), children: spans),
  );
}

Future<void> abrirEnlace(BuildContext context, String url) async {
  if (url.trim().isEmpty) return;
  String formateada = url.trim();
  if (!formateada.startsWith('http://') && !formateada.startsWith('https://')) {
    formateada = formateada.startsWith('@')
        ? 'https://instagram.com/${formateada.substring(1)}'
        : 'https://$formateada';
  }
  try {
    final ok = await launchUrl(Uri.parse(formateada), mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) mostrarMensaje(context, 'No se pudo abrir el enlace', error: true);
  } catch (_) {
    if (context.mounted) mostrarMensaje(context, 'No se pudo abrir el enlace', error: true);
  }
}
