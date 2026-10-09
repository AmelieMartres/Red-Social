import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'lista_usuarios_screen.dart';
import 'llamada_screen.dart';
import 'media_service.dart';
import 'mingle_utils.dart';
import 'notification_service.dart';
import 'perfil_usuario_screen.dart';
import 'social_service.dart';

/// Chat individual: ChatScreen(receptorUid: ..., receptorNombre: ...)
/// Chat grupal:     ChatScreen(chatId: ..., esGrupo: true, receptorNombre: nombreDelGrupo)
class ChatScreen extends StatefulWidget {
  final String receptorUid;
  final String receptorNombre;
  final String? receptorFoto;
  final String? chatId;
  final bool esGrupo;

  const ChatScreen({
    super.key,
    this.receptorUid = '',
    this.receptorNombre = '',
    this.receptorFoto,
    this.chatId,
    this.esGrupo = false,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _mensajeController = TextEditingController();
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final ImagePicker _picker = ImagePicker();

  late final String _miUid;
  late final String _chatId;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _mensajesStream;
  final List<StreamSubscription> _subs = [];

  List<String> _miembros = [];
  String _nombreGrupo = '';
  bool _yoLoBloquee = false;
  bool _meBloqueo = false;
  bool _enviandoMedia = false;

  DocumentReference<Map<String, dynamic>> get _chatRef => _db.collection('chats').doc(_chatId);

  @override
  void initState() {
    super.initState();
    _miUid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _chatId = widget.chatId ?? _idIndividual();
    _nombreGrupo = widget.receptorNombre;
    if (!widget.esGrupo) _miembros = [_miUid, widget.receptorUid];

    _mensajesStream = _chatRef.collection('mensajes').orderBy('timestamp', descending: true).limit(200).snapshots();

    // Datos del chat: miembros y "no leídos"
    _subs.add(_chatRef.snapshots().listen((snap) {
      final data = snap.data();
      if (data == null) return;
      if (widget.esGrupo && mounted) {
        setState(() {
          _miembros = listaDeStrings(data['usuarios']);
          _nombreGrupo = (data['nombreGrupo'] ?? _nombreGrupo).toString();
        });
      }
      final noLeidos = data['noLeidos'];
      if (noLeidos is Map && noLeidos[_miUid] is num && (noLeidos[_miUid] as num) > 0) {
        _chatRef.update({'noLeidos.$_miUid': 0}).catchError((_) {});
      }
    }, onError: (_) {}));

    // Bloqueos (solo chats individuales)
    if (!widget.esGrupo && widget.receptorUid.isNotEmpty) {
      _subs.add(_db.collection('users').doc(_miUid).snapshots().listen((snap) {
        final yo = Usuario.fromMap(_miUid, snap.data());
        if (mounted) setState(() => _yoLoBloquee = yo.bloqueados.contains(widget.receptorUid));
      }));
      _subs.add(_db.collection('users').doc(widget.receptorUid).snapshots().listen((snap) {
        final otro = Usuario.fromMap(widget.receptorUid, snap.data());
        if (mounted) setState(() => _meBloqueo = otro.meBloqueo(_miUid));
      }));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _mensajeController.dispose();
    super.dispose();
  }

  String _idIndividual() {
    final mi = FirebaseAuth.instance.currentUser!.uid;
    return mi.compareTo(widget.receptorUid) > 0
        ? '${mi}_${widget.receptorUid}'
        : '${widget.receptorUid}_$mi';
  }

  bool get _bloqueado => _yoLoBloquee || _meBloqueo;

  // ======================= ENVIAR =======================
  Future<void> _enviar({String texto = '', String tipo = 'texto', String mediaUrl = ''}) async {
    if (_bloqueado) return;
    final otros = _miembros.where((u) => u != _miUid && u.isNotEmpty).toList();

    final resumen = switch (tipo) {
      'imagen' => '📷 Foto',
      'video' => '🎥 Video',
      _ => texto,
    };

    try {
      // 1. Primero el chat (las reglas de seguridad piden que exista con mis datos)
      final Map<String, dynamic> datosChat = {
        'ultimoMensaje': resumen,
        'ultimoTimestamp': FieldValue.serverTimestamp(),
        'noLeidos': {for (final o in otros) o: FieldValue.increment(1)},
      };
      if (!widget.esGrupo) {
        datosChat['usuarios'] = [_miUid, widget.receptorUid];
        datosChat['esGrupo'] = false;
      }
      await _chatRef.set(datosChat, SetOptions(merge: true));

      // 2. El mensaje
      await _chatRef.collection('mensajes').add({
        'remitenteId': _miUid,
        'receptorId': widget.esGrupo ? null : widget.receptorUid,
        'texto': texto,
        'tipo': tipo,
        'mediaUrl': mediaUrl,
        'timestamp': FieldValue.serverTimestamp(),
      });

      // 3. Avisos
      final yo = await UserCache.obtener(_miUid);
      for (final o in otros) {
        NotificationService.enviarNotificacion(
          usuarioDestinoId: o,
          titulo: widget.esGrupo ? '💬 $_nombreGrupo' : '💬 ${yo.nombre}',
          mensaje: widget.esGrupo ? '${yo.nombre}: $resumen' : resumen,
          tipo: 'mensaje',
          referenciaId: _chatId,
        );
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo enviar: $e', error: true);
    }
  }

  void _enviarTexto() {
    final texto = _mensajeController.text.trim();
    if (texto.isEmpty) return;
    _mensajeController.clear();
    _enviar(texto: texto);
  }

  Future<void> _adjuntar() async {
    final opcion = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: MingleColors.violeta),
              title: const Text('Foto de la galería'),
              onTap: () => Navigator.pop(ctx, 'galeria'),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: MingleColors.violeta),
              title: const Text('Sacar foto'),
              onTap: () => Navigator.pop(ctx, 'camara'),
            ),
            ListTile(
              leading: const Icon(Icons.videocam_outlined, color: MingleColors.violeta),
              title: const Text('Video'),
              onTap: () => Navigator.pop(ctx, 'video'),
            ),
          ],
        ),
      ),
    );
    if (opcion == null) return;

    try {
      if (opcion == 'video') {
        if (!MediaService.cloudinaryConfigurado) {
          if (mounted) {
            mostrarMensaje(context, 'Para mandar videos configurá Cloudinary en media_service.dart', error: true);
          }
          return;
        }
        final video = await _picker.pickVideo(source: ImageSource.gallery, maxDuration: const Duration(minutes: 2));
        if (video == null) return;
        setState(() => _enviandoMedia = true);
        final bytes = await video.readAsBytes();
        final url = await MediaService.subirVideo(bytes, video.name.isNotEmpty ? video.name : 'video.mp4');
        await _enviar(tipo: 'video', mediaUrl: url);
      } else {
        final foto = await _picker.pickImage(
          source: opcion == 'camara' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 90,
        );
        if (foto == null) return;
        setState(() => _enviandoMedia = true);
        final url = await MediaService.subirImagen(await foto.readAsBytes());
        await _enviar(tipo: 'imagen', mediaUrl: url);
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo enviar el archivo: $e', error: true);
    } finally {
      if (mounted) setState(() => _enviandoMedia = false);
    }
  }

  Future<void> _eliminarMensaje(String mensajeId) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar mensaje?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await _chatRef.collection('mensajes').doc(mensajeId).delete();
      } catch (e) {
        if (mounted) mostrarMensaje(context, 'No se pudo eliminar: $e', error: true);
      }
    }
  }

  void _llamar(bool esVideo) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LlamadaScreen(
          otroUid: widget.receptorUid,
          otroNombre: widget.receptorNombre,
          esVideo: esVideo,
          esLlamador: true,
        ),
      ),
    );
  }

  Future<void> _salirDelGrupo() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Salir del grupo?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Salir', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _chatRef.update({'usuarios': FieldValue.arrayRemove([_miUid])});
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'Error: $e', error: true);
    }
  }

  // ======================= UI =======================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F5FC),
      appBar: AppBar(
        backgroundColor: MingleColors.violeta,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: widget.esGrupo ? _tituloGrupo() : _tituloIndividual(),
        actions: widget.esGrupo
            ? [
                PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'miembros') {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => ListaUsuariosScreen(titulo: 'Miembros', uids: _miembros)),
                      );
                    }
                    if (v == 'reportar') {
                      SocialService.mostrarDialogoReporte(context, tipo: 'grupo', objetivoId: _chatId);
                    }
                    if (v == 'salir') _salirDelGrupo();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'miembros', child: Text('Ver miembros')),
                    PopupMenuItem(value: 'reportar', child: Text('Reportar grupo')),
                    PopupMenuItem(value: 'salir', child: Text('Salir del grupo', style: TextStyle(color: Colors.red))),
                  ],
                ),
              ]
            : [
                if (!_bloqueado) ...[
                  IconButton(icon: const Icon(Icons.call), tooltip: 'Llamada de voz', onPressed: () => _llamar(false)),
                  IconButton(icon: const Icon(Icons.videocam), tooltip: 'Videollamada', onPressed: () => _llamar(true)),
                ],
              ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _mensajesStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  // Si el chat todavía no existe, las reglas pueden negar la lectura: lo tratamos como vacío
                  return const Center(
                    child: Text('No hay mensajes aún. ¡Saludá! 👋', style: TextStyle(color: Colors.grey)),
                  );
                }
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                final mensajes = snapshot.data!.docs;
                if (mensajes.isEmpty) {
                  return const Center(
                    child: Text('No hay mensajes aún. ¡Saludá! 👋', style: TextStyle(color: Colors.grey)),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(12),
                  itemCount: mensajes.length,
                  itemBuilder: (context, index) {
                    final doc = mensajes[index];
                    return _burbuja(doc.id, doc.data());
                  },
                );
              },
            ),
          ),
          if (_enviandoMedia) const LinearProgressIndicator(),
          _bloqueado ? _avisoBloqueo() : _barraEntrada(),
        ],
      ),
    );
  }

  Widget _tituloIndividual() {
    return FutureBuilder<Usuario>(
      future: UserCache.obtener(widget.receptorUid),
      builder: (context, snap) {
        final nombre = snap.data?.nombre ?? widget.receptorNombre;
        final foto = snap.data?.foto ?? widget.receptorFoto ?? '';
        return InkWell(
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PerfilUsuarioScreen(uidUsuario: widget.receptorUid)),
          ),
          child: Row(
            children: [
              MingleAvatar(foto: foto, nombre: nombre, radius: 18),
              const SizedBox(width: 10),
              Flexible(
                child: Text(nombre,
                    overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _tituloGrupo() {
    return Row(
      children: [
        const CircleAvatar(
          radius: 18,
          backgroundColor: Colors.white24,
          child: Icon(Icons.groups, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_nombreGrupo,
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              Text('${_miembros.length} miembros', style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _burbuja(String id, Map<String, dynamic> data) {
    final esMio = data['remitenteId'] == _miUid;
    final tipo = (data['tipo'] ?? 'texto').toString();
    final texto = (data['texto'] ?? '').toString();
    final mediaUrl = (data['mediaUrl'] ?? '').toString();
    final remitente = (data['remitenteId'] ?? '').toString();
    final Timestamp? ts = data['timestamp'] as Timestamp?;
    final hora = ts == null
        ? ''
        : '${ts.toDate().hour.toString().padLeft(2, '0')}:${ts.toDate().minute.toString().padLeft(2, '0')}';

    Widget contenido;
    if (tipo == 'imagen' && mediaUrl.isNotEmpty) {
      contenido = GestureDetector(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => VisorImagenScreen(url: mediaUrl))),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: MingleImage(url: mediaUrl, width: 220, height: 220),
        ),
      );
    } else if (tipo == 'video' && mediaUrl.isNotEmpty) {
      contenido = SizedBox(
        width: 240,
        child: ClipRRect(borderRadius: BorderRadius.circular(12), child: VideoPlayerWidget(url: mediaUrl)),
      );
    } else if (tipo == 'llamada') {
      contenido = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.call, size: 16, color: esMio ? Colors.white : Colors.black54),
          const SizedBox(width: 6),
          Text(texto, style: TextStyle(color: esMio ? Colors.white : Colors.black87)),
        ],
      );
    } else {
      contenido = Text(texto, style: TextStyle(color: esMio ? Colors.white : Colors.black87, fontSize: 15));
    }

    return Align(
      alignment: esMio ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: esMio ? () => _eliminarMensaje(id) : null,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: tipo == 'texto' || tipo == 'llamada'
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 9)
              : const EdgeInsets.all(4),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
          decoration: BoxDecoration(
            color: esMio ? MingleColors.violeta : Colors.white,
            borderRadius: BorderRadius.circular(16).copyWith(
              bottomRight: esMio ? const Radius.circular(2) : const Radius.circular(16),
              bottomLeft: !esMio ? const Radius.circular(2) : const Radius.circular(16),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.esGrupo && !esMio)
                FutureBuilder<Usuario>(
                  future: UserCache.obtener(remitente),
                  builder: (_, s) => Padding(
                    padding: const EdgeInsets.only(bottom: 3, left: 4, right: 4),
                    child: Text(
                      s.data?.nombre ?? '...',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: MingleColors.rosaNeon),
                    ),
                  ),
                ),
              contenido,
              if (hora.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 4, left: 4),
                  child: Text(hora,
                      style: TextStyle(fontSize: 10, color: esMio ? Colors.white70 : Colors.grey.shade500)),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _avisoBloqueo() {
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        color: Colors.grey.shade200,
        child: Text(
          _yoLoBloquee
              ? 'Bloqueaste a este usuario. Desbloquealo desde su perfil para escribirle.'
              : 'No podés enviar mensajes a este usuario.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey.shade700),
        ),
      ),
    );
  }

  Widget _barraEntrada() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        color: Colors.white,
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.add_circle_outline, color: MingleColors.violeta),
              onPressed: _enviandoMedia ? null : _adjuntar,
            ),
            Expanded(
              child: TextField(
                controller: _mensajeController,
                minLines: 1,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                onSubmitted: (_) => _enviarTexto(),
                decoration: InputDecoration(
                  hintText: 'Escribí un mensaje...',
                  filled: true,
                  fillColor: Colors.grey.shade100,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: MingleColors.violeta,
              child: IconButton(
                icon: const Icon(Icons.send, color: Colors.white, size: 18),
                onPressed: _enviarTexto,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
