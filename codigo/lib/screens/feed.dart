import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import 'comments_sheet.dart';
import 'crear_historia_screen.dart';
import 'mingle_utils.dart';
import 'notification_service.dart';
import 'perfil_usuario_screen.dart';
import 'social_service.dart';
import 'story_view_screen.dart';

String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

// =====================================================================
//  FEED
// =====================================================================
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  bool _soloSiguiendo = false;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _miPerfilStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _postsStream;

  @override
  void initState() {
    super.initState();
    _miPerfilStream = FirebaseFirestore.instance.collection('users').doc(_miUid).snapshots();
    _postsStream = FirebaseFirestore.instance
        .collection('posts')
        .orderBy('fecha', descending: true)
        .limit(100)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _miPerfilStream,
      builder: (context, miSnap) {
        final yo = Usuario.fromMap(_miUid, miSnap.data?.data());

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _postsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Text('Error al cargar publicaciones: ${snapshot.error}'));
            }

            final todos = snapshot.data?.docs ?? [];
            final posts = todos.where((doc) {
              final autorId = (doc.data()['autorId'] ?? '').toString();
              if (yo.bloqueados.contains(autorId)) return false;
              if (_soloSiguiendo) return autorId == _miUid || yo.siguiendo.contains(autorId);
              return true;
            }).toList();

            return ListView(
              padding: const EdgeInsets.only(top: 8, bottom: 90),
              children: [
                StoriesBarWidget(yo: yo),
                const Divider(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('Para vos'),
                        selected: !_soloSiguiendo,
                        onSelected: (_) => setState(() => _soloSiguiendo = false),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Siguiendo'),
                        selected: _soloSiguiendo,
                        onSelected: (_) => setState(() => _soloSiguiendo = true),
                      ),
                    ],
                  ),
                ),
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (posts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(40.0),
                    child: Center(
                      child: Text(
                        _soloSiguiendo
                            ? 'Las personas que seguís todavía no publicaron nada.'
                            : 'Aún no hay publicaciones.\n¡Sé el primero en compartir algo!',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 16),
                      ),
                    ),
                  )
                else
                  ...posts.map((doc) => PostCard(
                        key: ValueKey(doc.id),
                        postId: doc.id,
                        postData: doc.data(),
                        yo: yo,
                      )),
              ],
            );
          },
        );
      },
    );
  }
}

/// ¿Puedo ver el contenido de este autor? (privacidad + bloqueos)
bool puedoVerAutor(Usuario autor, Usuario? yo) {
  final miUid = _miUid;
  if (autor.uid == miUid) return true;
  if (autor.meBloqueo(miUid)) return false;
  if (yo != null && yo.bloqueados.contains(autor.uid)) return false;
  if (!autor.esPrivado) return true;
  final loSigo = yo?.siguiendo.contains(autor.uid) ?? autor.seguidores.contains(miUid);
  return loSigo;
}

// =====================================================================
//  HISTORIAS
// =====================================================================
class StoriesBarWidget extends StatefulWidget {
  final Usuario yo;
  const StoriesBarWidget({super.key, required this.yo});

  @override
  State<StoriesBarWidget> createState() => _StoriesBarWidgetState();
}

class _StoriesBarWidgetState extends State<StoriesBarWidget> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream;

  @override
  void initState() {
    super.initState();
    _stream = FirebaseFirestore.instance
        .collection('historias')
        .where('expiraEn', isGreaterThan: Timestamp.now())
        .snapshots();
  }

  void _abrirCrear() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const CrearHistoriaScreen()));
  }

  void _abrirVisor(List<Map<String, dynamic>> historias, Usuario autor) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StoryViewScreen(historias: historias, autor: autor)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final yo = widget.yo;
    return SizedBox(
      height: 105,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          final ahora = DateTime.now();
          final Map<String, List<Map<String, dynamic>>> porAutor = {};
          for (final doc in snapshot.data?.docs ?? []) {
    final Map<String, dynamic> data = {...doc.data(), 'id': doc.id};
            final Timestamp? expira = data['expiraEn'] as Timestamp?;
            if (expira != null && expira.toDate().isBefore(ahora)) continue;
            final autorId = (data['autorId'] ?? '').toString();
            if (autorId.isEmpty || yo.bloqueados.contains(autorId)) continue;
            porAutor.putIfAbsent(autorId, () => []).add(data);
          }
          for (final lista in porAutor.values) {
            lista.sort((a, b) {
              final fa = (a['fecha'] as Timestamp?)?.toDate() ?? ahora;
              final fb = (b['fecha'] as Timestamp?)?.toDate() ?? ahora;
              return fa.compareTo(fb);
            });
          }
          final misHistorias = porAutor.remove(_miUid) ?? [];
          final autores = porAutor.keys.toList();

          return ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            itemCount: autores.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return _tuHistoria(yo, misHistorias);
              final autorId = autores[index - 1];
              final historias = porAutor[autorId]!;
              return FutureBuilder<Usuario>(
                future: UserCache.obtener(autorId),
                builder: (context, snap) {
                  final autor = snap.data;
                  if (autor == null || !puedoVerAutor(autor, yo)) return const SizedBox.shrink();
                  final sinVer = historias.any((h) => !listaDeStrings(h['vistas']).contains(_miUid));
                  return _circulo(
                    foto: autor.foto,
                    nombre: autor.nombre,
                    etiqueta: autor.usuario,
                    conAnillo: sinVer,
                    onTap: () => _abrirVisor(historias, autor),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _tuHistoria(Usuario yo, List<Map<String, dynamic>> misHistorias) {
    return Stack(
      children: [
        _circulo(
          foto: yo.foto,
          nombre: yo.nombre,
          etiqueta: 'Tu historia',
          conAnillo: misHistorias.isNotEmpty,
          onTap: () => misHistorias.isEmpty ? _abrirCrear() : _abrirVisor(misHistorias, yo),
        ),
        Positioned(
          bottom: 26,
          right: 6,
          child: GestureDetector(
            onTap: _abrirCrear,
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: MingleColors.violeta,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.add, color: Colors.white, size: 16),
            ),
          ),
        ),
      ],
    );
  }

  Widget _circulo({
    required String foto,
    required String nombre,
    required String etiqueta,
    required bool conAnillo,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6.0),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: conAnillo ? MingleColors.gradiente : null,
                color: conAnillo ? null : Colors.grey.shade300,
              ),
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: MingleAvatar(foto: foto, nombre: nombre, radius: 27),
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 68,
              child: Text(
                etiqueta,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
//  TARJETA DE PUBLICACIÓN
// =====================================================================
class PostCard extends StatefulWidget {
  final String postId;
  final Map<String, dynamic> postData;
  final Usuario? yo;

  const PostCard({super.key, required this.postId, required this.postData, this.yo});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  late Future<Usuario> _autorFuture;

  String get _autorId => (widget.postData['autorId'] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _autorFuture = UserCache.obtener(_autorId);
  }

  @override
  void didUpdateWidget(covariant PostCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((oldWidget.postData['autorId'] ?? '') != _autorId) {
      _autorFuture = UserCache.obtener(_autorId);
    }
  }

  Future<void> _toggleLike(List<String> likes) async {
    final uid = _miUid;
    if (uid.isEmpty) return;
    final postRef = FirebaseFirestore.instance.collection('posts').doc(widget.postId);

    try {
      if (likes.contains(uid)) {
        await postRef.update({
          'likes': FieldValue.arrayRemove([uid]),
          'likesCount': FieldValue.increment(-1),
        });
      } else {
        await postRef.update({
          'likes': FieldValue.arrayUnion([uid]),
          'likesCount': FieldValue.increment(1),
        });
        final yo = await UserCache.obtener(uid);
        await NotificationService.enviarNotificacion(
          usuarioDestinoId: _autorId,
          titulo: 'Nuevo me gusta ❤️',
          mensaje: '@${yo.usuario} le dio me gusta a tu publicación.',
          tipo: 'like',
          referenciaId: widget.postId,
        );
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo dar me gusta: $e', error: true);
    }
  }

  Future<void> _eliminar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar publicación?'),
        content: const Text('Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await FirebaseFirestore.instance.collection('posts').doc(widget.postId).delete();
      if (mounted) mostrarMensaje(context, 'Publicación eliminada');
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo eliminar: $e', error: true);
    }
  }

  void _compartir(Usuario autor) {
    final descripcion = (widget.postData['descripcion'] ?? '').toString();
    final link = (widget.postData['link'] ?? '').toString();

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            ListTile(
              leading: const Icon(Icons.repeat, color: MingleColors.violeta),
              title: const Text('Compartir en mi muro'),
              onTap: () {
                Navigator.pop(ctx);
                _repostear();
              },
            ),
            ListTile(
              leading: const Icon(Icons.share, color: MingleColors.violeta),
              title: const Text('Compartir fuera de Mingle'),
              onTap: () {
                Navigator.pop(ctx);
                final texto = StringBuffer('Mirá esta publicación de @${autor.usuario} en Mingle');
                if (descripcion.isNotEmpty) texto.write(':\n\n$descripcion');
                if (link.isNotEmpty) texto.write('\n$link');
                SharePlus.instance.share(ShareParams(text: texto.toString()));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _repostear() async {
    final uid = _miUid;
    final originalId = (widget.postData['compartidoDe'] ?? widget.postId).toString();
    try {
      final originalRef = FirebaseFirestore.instance.collection('posts').doc(originalId);
      final original = await originalRef.get();
      if (!original.exists) {
        if (mounted) mostrarMensaje(context, 'La publicación original ya no existe.', error: true);
        return;
      }
      await FirebaseFirestore.instance.collection('posts').add({
        'autorId': uid,
        'descripcion': '',
        'imagenes': [],
        'compartidoDe': originalId,
        'hashtags': [],
        'likes': [],
        'likesCount': 0,
        'comentariosCount': 0,
        'compartidosCount': 0,
        'fecha': FieldValue.serverTimestamp(),
      });
      await originalRef.update({'compartidosCount': FieldValue.increment(1)});

      final yo = await UserCache.obtener(uid);
      await NotificationService.enviarNotificacion(
        usuarioDestinoId: (original.data()?['autorId'] ?? '').toString(),
        titulo: 'Compartieron tu publicación 🔁',
        mensaje: '@${yo.usuario} compartió tu publicación.',
        tipo: 'compartido',
        referenciaId: originalId,
      );
      if (mounted) mostrarMensaje(context, '¡Compartido en tu muro!');
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo compartir: $e', error: true);
    }
  }

  void _abrirPerfil(String uid) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => PerfilUsuarioScreen(uidUsuario: uid)));
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.postData;
    final likes = listaDeStrings(data['likes']);
    final int comentariosCount = (data['comentariosCount'] as num?)?.toInt() ?? 0;
    final int compartidosCount = (data['compartidosCount'] as num?)?.toInt() ?? 0;
    final Timestamp? fecha = data['fecha'] as Timestamp?;
    final String ubicacion = (data['ubicacion'] ?? '').toString();
    final String? compartidoDe = data['compartidoDe']?.toString();
    final bool meGusta = likes.contains(_miUid);
    final bool esMio = _autorId == _miUid;

    return FutureBuilder<Usuario>(
      future: _autorFuture,
      builder: (context, autorSnap) {
        final autor = autorSnap.data;
        if (autor != null && !puedoVerAutor(autor, widget.yo)) return const SizedBox.shrink();

        return Card(
          margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 1,
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ---------- Encabezado ----------
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => _abrirPerfil(_autorId),
                      child: MingleAvatar(foto: autor?.foto ?? '', nombre: autor?.nombre ?? 'U', radius: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _abrirPerfil(_autorId),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(autor?.nombre ?? 'Cargando...',
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            Text(
                              [
                                formatearFecha(fecha),
                                if (ubicacion.isNotEmpty) '📍 $ubicacion',
                              ].join('  ·  '),
                              style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(Icons.more_vert, color: Colors.grey.shade600),
                      onSelected: (v) {
                        if (v == 'eliminar') _eliminar();
                        if (v == 'reportar') {
                          SocialService.mostrarDialogoReporte(context, tipo: 'post', objetivoId: widget.postId);
                        }
                      },
                      itemBuilder: (_) => [
                        if (esMio)
                          const PopupMenuItem(value: 'eliminar', child: Text('Eliminar publicación'))
                        else
                          const PopupMenuItem(
                            value: 'reportar',
                            child: Text('Reportar publicación', style: TextStyle(color: Colors.red)),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // ---------- Contenido ----------
                if (compartidoDe != null && compartidoDe.isNotEmpty) ...[
                  Row(
                    children: [
                      Icon(Icons.repeat, size: 16, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text('compartió una publicación',
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _PublicacionCompartida(postId: compartidoDe, yo: widget.yo),
                ] else
                  PostContenido(postId: widget.postId, data: data),

                const SizedBox(height: 4),
                const Divider(),

                // ---------- Acciones ----------
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _accion(
                      icono: meGusta ? Icons.favorite : Icons.favorite_border,
                      color: meGusta ? MingleColors.rosaNeon : Colors.grey.shade600,
                      texto: '${likes.length}',
                      onTap: () => _toggleLike(likes),
                    ),
                    _accion(
                      icono: Icons.chat_bubble_outline,
                      color: Colors.grey.shade600,
                      texto: '$comentariosCount',
                      onTap: () {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Colors.transparent,
                          builder: (_) => CommentsSheet(postId: widget.postId, postAutorId: _autorId),
                        );
                      },
                    ),
                    _accion(
                      icono: Icons.share_outlined,
                      color: Colors.grey.shade600,
                      texto: '$compartidosCount',
                      onTap: () => _compartir(autor ?? Usuario.vacio(_autorId)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _accion({
    required IconData icono,
    required Color color,
    required String texto,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Row(
          children: [
            Icon(icono, color: color),
            const SizedBox(width: 6),
            Text(texto, style: TextStyle(fontWeight: FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }
}

/// Muestra la publicación original dentro de un "repost"
class _PublicacionCompartida extends StatelessWidget {
  final String postId;
  final Usuario? yo;
  const _PublicacionCompartida({required this.postId, this.yo});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('posts').doc(postId).snapshots(),
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()));
        }
        final data = snap.data!.data();
        if (data == null) {
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Text('Esta publicación ya no está disponible.'),
          );
        }
        final autorId = (data['autorId'] ?? '').toString();
        return FutureBuilder<Usuario>(
          future: UserCache.obtener(autorId),
          builder: (context, autorSnap) {
            final autor = autorSnap.data;
            if (autor != null && !puedoVerAutor(autor, yo)) {
              return const Text('No tenés permiso para ver esta publicación.');
            }
            return Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => PerfilUsuarioScreen(uidUsuario: autorId)),
                    ),
                    child: Row(
                      children: [
                        MingleAvatar(foto: autor?.foto ?? '', nombre: autor?.nombre ?? 'U', radius: 14),
                        const SizedBox(width: 8),
                        Text(autor?.nombre ?? '...', style: const TextStyle(fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  PostContenido(postId: postId, data: data),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// =====================================================================
//  CONTENIDO DE UNA PUBLICACIÓN (texto, fotos, video, enlace, encuesta)
// =====================================================================
class PostContenido extends StatefulWidget {
  final String postId;
  final Map<String, dynamic> data;
  const PostContenido({super.key, required this.postId, required this.data});

  @override
  State<PostContenido> createState() => _PostContenidoState();
}

class _PostContenidoState extends State<PostContenido> {
  int _imagenActual = 0;

  Future<void> _votar(int opcion) async {
    try {
      await FirebaseFirestore.instance.collection('posts').doc(widget.postId).update({
        'encuesta.votos.$_miUid': opcion,
      });
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo votar: $e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final descripcion = (data['descripcion'] ?? '').toString();
    final imagenes = listaDeStrings(data['imagenes']);
    final imagenUnica = (data['imagenUrl'] ?? '').toString();
    if (imagenes.isEmpty && imagenUnica.isNotEmpty) imagenes.add(imagenUnica);
    final videoUrl = (data['videoUrl'] ?? '').toString();
    final link = (data['link'] ?? '').toString();
    final encuesta = data['encuesta'] is Map ? Map<String, dynamic>.from(data['encuesta']) : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (descripcion.isNotEmpty) ...[
          textoConEtiquetas(descripcion),
          const SizedBox(height: 10),
        ],
        if (imagenes.isNotEmpty) ...[
          AspectRatio(
            aspectRatio: 1,
            child: PageView.builder(
              itemCount: imagenes.length,
              onPageChanged: (i) => setState(() => _imagenActual = i),
              itemBuilder: (context, i) => GestureDetector(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => VisorImagenScreen(url: imagenes[i])),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: MingleImage(url: imagenes[i]),
                ),
              ),
            ),
          ),
          if (imagenes.length > 1) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                imagenes.length,
                (i) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _imagenActual == i ? MingleColors.violeta : Colors.grey.shade300,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
        if (videoUrl.isNotEmpty) ...[
          ClipRRect(borderRadius: BorderRadius.circular(12), child: VideoPlayerWidget(url: videoUrl)),
          const SizedBox(height: 8),
        ],
        if (link.isNotEmpty) ...[
          InkWell(
            onTap: () => abrirEnlace(context, link),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: MingleColors.violeta.withAlpha(20),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.link, color: MingleColors.violeta),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      link,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: MingleColors.violeta, decoration: TextDecoration.underline),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (encuesta != null) _encuesta(encuesta),
      ],
    );
  }

  Widget _encuesta(Map<String, dynamic> encuesta) {
    final pregunta = (encuesta['pregunta'] ?? '').toString();
    final opciones = listaDeStrings(encuesta['opciones']);
    final votos = encuesta['votos'] is Map ? Map<String, dynamic>.from(encuesta['votos']) : <String, dynamic>{};
    final miVoto = votos[_miUid] is num ? (votos[_miUid] as num).toInt() : null;
    final total = votos.length;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: MingleColors.violeta.withAlpha(80)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.poll_outlined, color: MingleColors.violeta),
              const SizedBox(width: 8),
              Expanded(child: Text(pregunta, style: const TextStyle(fontWeight: FontWeight.bold))),
            ],
          ),
          const SizedBox(height: 10),
          ...List.generate(opciones.length, (i) {
            final cantidad = votos.values.where((v) => v is num && v.toInt() == i).length;
            final porcentaje = total == 0 ? 0.0 : cantidad / total;
            if (miVoto == null) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(onPressed: () => _votar(i), child: Text(opciones[i])),
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: porcentaje,
                      minHeight: 36,
                      backgroundColor: Colors.grey.shade200,
                      color: miVoto == i ? MingleColors.rosaNeon.withAlpha(120) : MingleColors.violeta.withAlpha(60),
                    ),
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          if (miVoto == i) const Icon(Icons.check_circle, size: 16),
                          if (miVoto == i) const SizedBox(width: 6),
                          Expanded(child: Text(opciones[i])),
                          Text('${(porcentaje * 100).round()}%',
                              style: const TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          Text('$total ${total == 1 ? 'voto' : 'votos'}',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
        ],
      ),
    );
  }
}

// =====================================================================
//  DETALLE DE UNA PUBLICACIÓN (desde notificaciones, búsqueda o perfil)
// =====================================================================
class PostDetalleScreen extends StatelessWidget {
  final String postId;
  const PostDetalleScreen({super.key, required this.postId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: mingleAppBar('Publicación'),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('posts').doc(postId).snapshots(),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snap.data?.data();
          if (data == null) {
            return const Center(child: Text('Esta publicación fue eliminada.'));
          }
          return ListView(
            children: [PostCard(postId: postId, postData: data)],
          );
        },
      ),
    );
  }
}
