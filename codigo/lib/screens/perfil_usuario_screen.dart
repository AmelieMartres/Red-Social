import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'ajustes_privacidad_screen.dart';
import 'chat_screen.dart';
import 'editar_perfil.dart';
import 'feed.dart';
import 'lista_usuarios_screen.dart';
import 'mingle_utils.dart';
import 'social_service.dart';

/// Sirve para MI perfil (pestaña Perfil, embebido: true) y para el de otros.
class PerfilUsuarioScreen extends StatefulWidget {
  final String uidUsuario;
  final bool embebido;

  const PerfilUsuarioScreen({super.key, required this.uidUsuario, this.embebido = false});

  @override
  State<PerfilUsuarioScreen> createState() => _PerfilUsuarioScreenState();
}

class _PerfilUsuarioScreenState extends State<PerfilUsuarioScreen> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _perfilStream;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _miStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _postsStream;
  bool _procesando = false;

  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';
  bool get _esMiPerfil => _miUid == widget.uidUsuario;

  @override
  void initState() {
    super.initState();
    final users = FirebaseFirestore.instance.collection('users');
    _perfilStream = users.doc(widget.uidUsuario).snapshots();
    _miStream = users.doc(_miUid).snapshots();
    // Sin orderBy para no necesitar índice compuesto: ordenamos en el teléfono
    _postsStream = FirebaseFirestore.instance
        .collection('posts')
        .where('autorId', isEqualTo: widget.uidUsuario)
        .snapshots();
  }

  Future<void> _accion(Future<void> Function() tarea) async {
    if (_procesando) return;
    setState(() => _procesando = true);
    try {
      await tarea();
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo completar la acción: $e', error: true);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<bool> _confirmar(String titulo, String texto, String boton) async {
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(titulo),
            content: Text(texto),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(boton, style: const TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _toggleBloqueo(bool bloqueado) async {
    final ok = await _confirmar(
      bloqueado ? '¿Desbloquear usuario?' : '¿Bloquear usuario?',
      bloqueado
          ? 'Volverá a poder ver tu perfil y escribirte.'
          : 'No podrá ver tus publicaciones ni enviarte mensajes, y dejarán de seguirse.',
      bloqueado ? 'Desbloquear' : 'Bloquear',
    );
    if (!ok) return;
    await _accion(() => bloqueado
        ? SocialService.desbloquear(widget.uidUsuario)
        : SocialService.bloquear(widget.uidUsuario));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _perfilStream,
      builder: (context, perfilSnap) {
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _miStream,
          builder: (context, miSnap) {
            if (!perfilSnap.hasData || !miSnap.hasData) {
              return _envolver(null, const Center(child: CircularProgressIndicator()));
            }
            if (!perfilSnap.data!.exists) {
              return _envolver(
                null,
                Center(
                  child: Text(_esMiPerfil
                      ? 'Estamos preparando tu perfil...'
                      : 'El usuario no existe o fue eliminado.'),
                ),
              );
            }

            final perfil = Usuario.fromMap(widget.uidUsuario, perfilSnap.data!.data());
            final yo = Usuario.fromMap(_miUid, miSnap.data!.data());

            final yoLoBloquee = yo.bloqueados.contains(perfil.uid);
            final meBloqueo = perfil.meBloqueo(_miUid);

            if (!_esMiPerfil && (yoLoBloquee || meBloqueo)) {
              return _envolver(perfil, _vistaBloqueado(yoLoBloquee));
            }

            final loSigo = yo.siguiendo.contains(perfil.uid);
            final solicitado = perfil.solicitudes.contains(_miUid);
            final puedeVer = _esMiPerfil || !perfil.esPrivado || loSigo;

            return _envolver(
              perfil,
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 90),
                child: Column(
                  children: [
                    _cabecera(perfil, yo, loSigo, solicitado),
                    if (!puedeVer) _vistaPrivada() else _grillaPosts(),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// En la pestaña Perfil no lleva AppBar propia
  Widget _envolver(Usuario? perfil, Widget cuerpo) {
    if (widget.embebido) return cuerpo;
    return Scaffold(
      appBar: mingleAppBar(
        perfil == null ? 'Perfil' : '@${perfil.usuario}',
        actions: [
          if (perfil != null && !_esMiPerfil)
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _miStream,
              builder: (context, snap) {
                final yo = Usuario.fromMap(_miUid, snap.data?.data());
                final bloqueado = yo.bloqueados.contains(perfil.uid);
                return PopupMenuButton<String>(
                  onSelected: (v) {
                    if (v == 'bloquear') _toggleBloqueo(bloqueado);
                    if (v == 'reportar') {
                      SocialService.mostrarDialogoReporte(context, tipo: 'usuario', objetivoId: perfil.uid);
                    }
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'bloquear',
                      child: Text(bloqueado ? 'Desbloquear usuario' : 'Bloquear usuario'),
                    ),
                    const PopupMenuItem(
                      value: 'reportar',
                      child: Text('Reportar usuario', style: TextStyle(color: Colors.red)),
                    ),
                  ],
                );
              },
            ),
        ],
      ),
      body: cuerpo,
    );
  }

  Widget _vistaBloqueado(bool yoLoBloquee) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.block, size: 60, color: Colors.red),
            const SizedBox(height: 12),
            Text(
              yoLoBloquee ? 'Bloqueaste a este usuario.' : 'Este perfil no está disponible.',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            if (yoLoBloquee) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _procesando ? null : () => _toggleBloqueo(true),
                child: const Text('Desbloquear'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _vistaPrivada() {
    return Padding(
      padding: const EdgeInsets.all(40.0),
      child: Column(
        children: [
          const Icon(Icons.lock_outline, size: 50, color: Colors.grey),
          const SizedBox(height: 12),
          const Text('Esta cuenta es privada', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 6),
          Text(
            'Enviá una solicitud para ver sus fotos y publicaciones.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _cabecera(Usuario perfil, Usuario yo, bool loSigo, bool solicitado) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: MingleColors.gradiente,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                child: MingleAvatar(foto: perfil.foto, nombre: perfil.nombre, radius: 38),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            perfil.nombre,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
                          ),
                        ),
                        if (perfil.esPrivado) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.lock, color: Colors.white70, size: 16),
                        ],
                      ],
                    ),
                    Text('@${perfil.usuario}', style: const TextStyle(color: Colors.white70, fontSize: 14)),
                  ],
                ),
              ),
            ],
          ),
          if (perfil.biografia.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(perfil.biografia, style: const TextStyle(color: Colors.white, fontSize: 14)),
          ],
          if (perfil.links.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: perfil.links.entries.map((e) {
                const iconos = {
                  'instagram': Icons.camera_alt_outlined,
                  'tiktok': Icons.music_note_outlined,
                  'pinterest': Icons.push_pin_outlined,
                  'x': Icons.alternate_email,
                  'facebook': Icons.facebook_outlined,
                  'otros_links': Icons.link,
                };
                return InkWell(
                  onTap: () => abrirEnlace(context, e.value),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(51),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(iconos[e.key] ?? Icons.link, color: Colors.white, size: 18),
                  ),
                );
              }).toList(),
            ),
          ],
          const SizedBox(height: 18),

          // Métricas
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _postsStream,
            builder: (context, snap) {
              final cantidadPosts = snap.data?.docs.length ?? 0;
              final puedeVerListas = _esMiPerfil || !perfil.esPrivado || loSigo;
              return Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _metrica('$cantidadPosts', 'Posts', null),
                  Container(width: 1, height: 24, color: Colors.white30),
                  _metrica(
                    '${perfil.seguidores.length}',
                    'Seguidores',
                    puedeVerListas
                        ? () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ListaUsuariosScreen(titulo: 'Seguidores', uids: perfil.seguidores),
                              ),
                            )
                        : null,
                  ),
                  Container(width: 1, height: 24, color: Colors.white30),
                  _metrica(
                    '${perfil.siguiendo.length}',
                    'Siguiendo',
                    puedeVerListas
                        ? () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ListaUsuariosScreen(titulo: 'Siguiendo', uids: perfil.siguiendo),
                              ),
                            )
                        : null,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 18),

          // Botones
          if (_esMiPerfil)
            Row(
              children: [
                Expanded(
                  child: _botonBlanco(
                    texto: 'Editar perfil',
                    icono: Icons.edit,
                    onTap: () {
                      // ✅ ANTES usaba pushNamed('/editar_perfil') y esa ruta no existía
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => EditarPerfilScreen(uidUsuario: _miUid)),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _botonBlanco(
                    texto: 'Privacidad',
                    icono: Icons.shield_outlined,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const AjustesPrivacidadScreen()),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    onPressed: _procesando
                        ? null
                        : () async {
                            if (loSigo) {
                              final ok = await _confirmar(
                                '¿Dejar de seguir?',
                                'Vas a dejar de ver sus publicaciones en "Siguiendo".',
                                'Dejar de seguir',
                              );
                              if (ok) await _accion(() => SocialService.dejarDeSeguir(perfil.uid));
                            } else if (solicitado) {
                              await _accion(() => SocialService.cancelarSolicitud(perfil.uid));
                            } else {
                              await _accion(() async {
                                final r = await SocialService.seguir(perfil.uid);
                                if (r == 'solicitado' && mounted) {
                                  mostrarMensaje(context, 'Solicitud enviada');
                                }
                              });
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: loSigo || solicitado ? Colors.white.withAlpha(60) : Colors.white,
                      foregroundColor: loSigo || solicitado ? Colors.white : MingleColors.violeta,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: Text(
                      loSigo
                          ? 'Siguiendo'
                          : solicitado
                              ? 'Solicitado'
                              : (perfil.siguiendo.contains(_miUid) ? 'Seguir también' : 'Seguir'),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _botonBlanco(
                    texto: 'Mensaje',
                    icono: Icons.chat_bubble_outline,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatScreen(
                          receptorUid: perfil.uid,
                          receptorNombre: perfil.nombre,
                          receptorFoto: perfil.foto,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _botonBlanco({required String texto, required IconData icono, required VoidCallback onTap}) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icono, size: 16),
      label: Text(texto),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: Colors.white70),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _metrica(String valor, String titulo, VoidCallback? onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          children: [
            Text(valor, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            Text(titulo, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _grillaPosts() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _postsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: Text('No se pudieron cargar las publicaciones.\n${snapshot.error}',
                textAlign: TextAlign.center, style: const TextStyle(color: Colors.red, fontSize: 12)),
          );
        }
        if (!snapshot.hasData) {
          return const Padding(padding: EdgeInsets.all(30), child: CircularProgressIndicator());
        }

        final posts = snapshot.data!.docs.toList()
          ..sort((a, b) {
            final fa = (a.data()['fecha'] as Timestamp?)?.toDate() ?? DateTime.now();
            final fb = (b.data()['fecha'] as Timestamp?)?.toDate() ?? DateTime.now();
            return fb.compareTo(fa);
          });

        if (posts.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Text('Aún no hay publicaciones compartidas.', style: TextStyle(color: Colors.grey)),
          );
        }

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: posts.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: 3,
            mainAxisSpacing: 3,
          ),
          itemBuilder: (context, index) {
            final data = posts[index].data();
            final imgs = listaDeStrings(data['imagenes']);
            final imgUnica = (data['imagenUrl'] ?? '').toString();
            final thumb = imgs.isNotEmpty ? imgs.first : imgUnica;
            final esVideo = (data['videoUrl'] ?? '').toString().isNotEmpty;
            final esEncuesta = data['encuesta'] is Map;
            final esRepost = (data['compartidoDe'] ?? '').toString().isNotEmpty;
            final texto = (data['descripcion'] ?? '').toString();

            Widget contenido;
            if (thumb.isNotEmpty) {
              contenido = MingleImage(url: thumb);
            } else {
              IconData icono = Icons.text_snippet_outlined;
              if (esVideo) icono = Icons.play_circle_outline;
              if (esEncuesta) icono = Icons.poll_outlined;
              if (esRepost) icono = Icons.repeat;
              contenido = Container(
                color: MingleColors.violeta.withAlpha(25),
                padding: const EdgeInsets.all(6),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icono, color: MingleColors.violeta),
                    if (texto.isNotEmpty)
                      Text(texto,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 11)),
                  ],
                ),
              );
            }

            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => PostDetalleScreen(postId: posts[index].id)),
              ),
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: contenido),
            );
          },
        );
      },
    );
  }
}
