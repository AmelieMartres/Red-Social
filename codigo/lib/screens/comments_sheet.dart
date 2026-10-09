import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'mingle_utils.dart';
import 'notification_service.dart';
import 'perfil_usuario_screen.dart';
import 'social_service.dart';

class CommentsSheet extends StatefulWidget {
  final String postId;
  final String postAutorId;

  const CommentsSheet({super.key, required this.postId, required this.postAutorId});

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final TextEditingController _commentController = TextEditingController();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream;

  String? _replyToId;
  String? _replyToAutorId;
  String? _replyToNombre;
  bool _enviando = false;

  CollectionReference<Map<String, dynamic>> get _comentariosRef => FirebaseFirestore.instance
      .collection('posts')
      .doc(widget.postId)
      .collection('comentarios');

  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _stream = _comentariosRef.orderBy('fecha', descending: false).snapshots();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _publicarComentario() async {
    final text = _commentController.text.trim();
    if (text.isEmpty || _miUid.isEmpty || _enviando) return;

    setState(() => _enviando = true);
    final respuestaA = _replyToId;
    final respuestaAutor = _replyToAutorId;

    try {
      await _comentariosRef.add({
        'autorId': _miUid,
        'texto': text,
        'fecha': FieldValue.serverTimestamp(),
        'likes': [],
        'parentId': respuestaA,
      });
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(widget.postId)
          .update({'comentariosCount': FieldValue.increment(1)});

      _commentController.clear();
      setState(() {
        _replyToId = null;
        _replyToAutorId = null;
        _replyToNombre = null;
      });

      final yo = await UserCache.obtener(_miUid);
      final resumen = text.length > 60 ? '${text.substring(0, 60)}...' : text;

      await NotificationService.enviarNotificacion(
        usuarioDestinoId: widget.postAutorId,
        titulo: 'Nuevo comentario 💬',
        mensaje: '@${yo.usuario} comentó: $resumen',
        tipo: 'comentario',
        referenciaId: widget.postId,
      );
      if (respuestaAutor != null && respuestaAutor != widget.postAutorId) {
        await NotificationService.enviarNotificacion(
          usuarioDestinoId: respuestaAutor,
          titulo: 'Te respondieron 💬',
          mensaje: '@${yo.usuario} respondió tu comentario: $resumen',
          tipo: 'comentario',
          referenciaId: widget.postId,
        );
      }
      await SocialService.notificarMenciones(
        texto: text,
        titulo: 'Te mencionaron 📣',
        mensaje: '@${yo.usuario} te mencionó en un comentario.',
        referenciaId: widget.postId,
      );
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo comentar: $e', error: true);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _toggleLikeComentario(String comentarioId, List<String> likes) async {
    if (_miUid.isEmpty) return;
    final docRef = _comentariosRef.doc(comentarioId);
    if (likes.contains(_miUid)) {
      await docRef.update({'likes': FieldValue.arrayRemove([_miUid])});
    } else {
      await docRef.update({'likes': FieldValue.arrayUnion([_miUid])});
    }
  }

  Future<void> _eliminarComentario(String comentarioId) async {
    try {
      await _comentariosRef.doc(comentarioId).delete();
      await FirebaseFirestore.instance
          .collection('posts')
          .doc(widget.postId)
          .update({'comentariosCount': FieldValue.increment(-1)});
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo borrar: $e', error: true);
    }
  }

  void _opcionesComentario(String comentarioId, bool esMio) {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (esMio || widget.postAutorId == _miUid)
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('Eliminar comentario'),
                onTap: () {
                  Navigator.pop(ctx);
                  _eliminarComentario(comentarioId);
                },
              ),
            if (!esMio)
              ListTile(
                leading: const Icon(Icons.flag_outlined, color: Colors.red),
                title: const Text('Reportar comentario'),
                onTap: () {
                  Navigator.pop(ctx);
                  SocialService.mostrarDialogoReporte(
                    context,
                    tipo: 'comentario',
                    objetivoId: '${widget.postId}/$comentarioId',
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  void _mostrarListaLikes(List<String> likesUids) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (context) {
        return SizedBox(
          height: MediaQuery.of(context).size.height * 0.5,
          child: Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.favorite, color: MingleColors.rosaNeon, size: 20),
                    SizedBox(width: 8),
                    Text('Les gustó este comentario',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  ],
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView.builder(
                    itemCount: likesUids.length,
                    itemBuilder: (context, index) {
                      return FutureBuilder<Usuario>(
                        future: UserCache.obtener(likesUids[index]),
                        builder: (context, snapshot) {
                          final u = snapshot.data;
                          return ListTile(
                            leading: MingleAvatar(foto: u?.foto ?? '', nombre: u?.nombre ?? 'U'),
                            title: Text(u?.nombre ?? 'Cargando...', style: const TextStyle(fontSize: 14)),
                            subtitle: u == null ? null : Text('@${u.usuario}'),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Ordena: comentario principal y debajo sus respuestas
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _ordenarEnHilos(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final principales = docs.where((d) => d.data()['parentId'] == null).toList();
    final ids = docs.map((d) => d.id).toSet();
    final resultado = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
    for (final p in principales) {
      resultado.add(p);
      resultado.addAll(docs.where((d) => d.data()['parentId'] == p.id));
    }
    // Respuestas cuyo comentario padre fue borrado
    resultado.addAll(docs.where((d) {
      final parent = d.data()['parentId'];
      return parent != null && !ids.contains(parent);
    }));
    return resultado;
  }

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: teclado),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
            const Text('Comentarios', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const Divider(),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(child: Text('Error: ${snapshot.error}'));
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = _ordenarEnHilos(snapshot.data!.docs);
                  if (docs.isEmpty) {
                    return Center(
                      child: Text('Sé el primero en comentar.', style: TextStyle(color: Colors.grey.shade500)),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: docs.length,
                    itemBuilder: (context, index) {
                      final doc = docs[index];
                      final data = doc.data();
                      final autorId = (data['autorId'] ?? '').toString();
                      final texto = (data['texto'] ?? '').toString();
                      final Timestamp? fecha = data['fecha'] as Timestamp?;
                      final likes = listaDeStrings(data['likes']);
                      final esRespuesta = data['parentId'] != null;
                      final esMio = autorId == _miUid;
                      final meGusta = likes.contains(_miUid);

                      return Padding(
                        padding: EdgeInsets.only(left: esRespuesta ? 36.0 : 0.0, bottom: 12.0),
                        child: FutureBuilder<Usuario>(
                          future: UserCache.obtener(autorId),
                          builder: (context, userSnap) {
                            final autor = userSnap.data;
                            final nombreAutor = autor?.nombre ?? 'Cargando...';

                            return GestureDetector(
                              onLongPress: () => _opcionesComentario(doc.id, esMio),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GestureDetector(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => PerfilUsuarioScreen(uidUsuario: autorId),
                                      ),
                                    ),
                                    child: MingleAvatar(
                                      foto: autor?.foto ?? '',
                                      nombre: nombreAutor,
                                      radius: esRespuesta ? 13 : 16,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                nombreAutor,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(formatearFecha(fecha),
                                                style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                                          ],
                                        ),
                                        const SizedBox(height: 2),
                                        textoConEtiquetas(texto, fontSize: 14),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            GestureDetector(
                                              onTap: () {
                                                setState(() {
                                                  // Las respuestas a respuestas cuelgan del mismo hilo
                                                  _replyToId = (data['parentId'] ?? doc.id).toString();
                                                  _replyToAutorId = autorId;
                                                  _replyToNombre = nombreAutor;
                                                });
                                                if (autor != null) {
                                                  _commentController.text = '@${autor.usuario} ';
                                                }
                                              },
                                              child: Text('Responder',
                                                  style: TextStyle(
                                                      color: Colors.grey.shade600,
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.w600)),
                                            ),
                                            const SizedBox(width: 16),
                                            if (likes.isNotEmpty)
                                              GestureDetector(
                                                onTap: () => _mostrarListaLikes(likes),
                                                child: Text(
                                                  '${likes.length} me gusta',
                                                  style: const TextStyle(
                                                      color: MingleColors.violeta,
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.bold),
                                                ),
                                              ),
                                            const Spacer(),
                                            GestureDetector(
                                              onTap: () => _opcionesComentario(doc.id, esMio),
                                              child: Icon(Icons.more_horiz, size: 18, color: Colors.grey.shade500),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      meGusta ? Icons.favorite : Icons.favorite_border,
                                      size: 18,
                                      color: meGusta ? MingleColors.rosaNeon : Colors.grey.shade500,
                                    ),
                                    onPressed: () => _toggleLikeComentario(doc.id, likes),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            if (_replyToNombre != null)
              Container(
                color: Colors.grey.shade100,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Respondiendo a $_replyToNombre',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: MingleColors.violeta, fontWeight: FontWeight.bold),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() {
                        _replyToId = null;
                        _replyToAutorId = null;
                        _replyToNombre = null;
                        _commentController.clear();
                      }),
                    ),
                  ],
                ),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentController,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: _replyToNombre != null ? 'Escribí una respuesta...' : 'Escribí un comentario...',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(24),
                            borderSide: BorderSide(color: Colors.grey.shade300),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: _enviando
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.send, color: MingleColors.violeta),
                      onPressed: _publicarComentario,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
