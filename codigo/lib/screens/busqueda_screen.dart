import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'chat_screen.dart';
import 'feed.dart';
import 'mingle_utils.dart';
import 'perfil_usuario_screen.dart';

enum TipoBusqueda { personas, publicaciones, hashtags, grupos, ubicaciones }

enum FiltroContenido { todo, fotos, videos, encuestas, enlaces }

class BusquedaScreen extends StatefulWidget {
  const BusquedaScreen({super.key});

  @override
  State<BusquedaScreen> createState() => _BusquedaScreenState();
}

class _BusquedaScreenState extends State<BusquedaScreen> {
  final TextEditingController _controller = TextEditingController();
  String _q = '';
  TipoBusqueda _tipo = TipoBusqueda.personas;
  FiltroContenido _filtro = FiltroContenido.todo;
  bool _soloQueSigo = false;

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _miStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _usuariosStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _postsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _gruposStream;

  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    final db = FirebaseFirestore.instance;
    _miStream = db.collection('users').doc(_miUid).snapshots();
    _usuariosStream = db.collection('users').snapshots();
    _postsStream = db.collection('posts').orderBy('fecha', descending: true).limit(300).snapshots();
    _gruposStream = db.collection('chats').where('publico', isEqualTo: true).snapshots();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _hint {
    switch (_tipo) {
      case TipoBusqueda.personas:
        return 'Buscar por nombre o @usuario...';
      case TipoBusqueda.publicaciones:
        return 'Buscar en publicaciones...';
      case TipoBusqueda.hashtags:
        return 'Buscar #hashtag...';
      case TipoBusqueda.grupos:
        return 'Buscar grupos públicos...';
      case TipoBusqueda.ubicaciones:
        return 'Buscar ciudad o lugar...';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: _controller,
            onChanged: (val) => setState(() => _q = val.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: _hint,
              prefixIcon: const Icon(Icons.search, color: MingleColors.violeta),
              suffixIcon: _q.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _controller.clear();
                        setState(() => _q = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(25), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(25),
                borderSide: const BorderSide(color: MingleColors.rosaNeon, width: 2),
              ),
            ),
          ),
        ),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              _chipTipo(TipoBusqueda.personas, 'Personas', Icons.person_search),
              _chipTipo(TipoBusqueda.publicaciones, 'Publicaciones', Icons.article_outlined),
              _chipTipo(TipoBusqueda.hashtags, 'Hashtags', Icons.tag),
              _chipTipo(TipoBusqueda.grupos, 'Grupos', Icons.groups_outlined),
              _chipTipo(TipoBusqueda.ubicaciones, 'Lugares', Icons.location_on_outlined),
            ],
          ),
        ),
        _filtrosAvanzados(),
        Expanded(
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _miStream,
            builder: (context, miSnap) {
              final yo = Usuario.fromMap(_miUid, miSnap.data?.data());
              switch (_tipo) {
                case TipoBusqueda.personas:
                  return _resultadosPersonas(yo);
                case TipoBusqueda.grupos:
                  return _resultadosGrupos();
                case TipoBusqueda.publicaciones:
                case TipoBusqueda.hashtags:
                case TipoBusqueda.ubicaciones:
                  return _resultadosPosts(yo);
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _chipTipo(TipoBusqueda tipo, String texto, IconData icono) {
    final activo = _tipo == tipo;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ChoiceChip(
        avatar: Icon(icono, size: 18, color: activo ? Colors.white : MingleColors.violeta),
        label: Text(texto),
        selected: activo,
        selectedColor: MingleColors.violeta,
        labelStyle: TextStyle(color: activo ? Colors.white : Colors.black87),
        showCheckmark: false,
        onSelected: (_) => setState(() => _tipo = tipo),
      ),
    );
  }

  Widget _filtrosAvanzados() {
    if (_tipo == TipoBusqueda.personas) {
      return SwitchListTile(
        dense: true,
        title: const Text('Solo personas que sigo'),
        value: _soloQueSigo,
        activeColor: MingleColors.violeta,
        onChanged: (v) => setState(() => _soloQueSigo = v),
      );
    }
    if (_tipo == TipoBusqueda.grupos) return const SizedBox(height: 8);

    const nombres = {
      FiltroContenido.todo: 'Todo',
      FiltroContenido.fotos: 'Con fotos',
      FiltroContenido.videos: 'Videos',
      FiltroContenido.encuestas: 'Encuestas',
      FiltroContenido.enlaces: 'Enlaces',
    };
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        children: FiltroContenido.values
            .map((f) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: FilterChip(
                    label: Text(nombres[f]!, style: const TextStyle(fontSize: 12)),
                    selected: _filtro == f,
                    onSelected: (_) => setState(() => _filtro = f),
                  ),
                ))
            .toList(),
      ),
    );
  }

  // ===================== PERSONAS =====================
  Widget _resultadosPersonas(Usuario yo) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _usuariosStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final q = _q.replaceAll('@', '');
        final usuarios = snapshot.data!.docs
            .map((d) => Usuario.fromMap(d.id, d.data()))
            .where((u) {
              if (u.uid == _miUid) return false;
              if (yo.bloqueados.contains(u.uid) || u.meBloqueo(_miUid)) return false;
              if (_soloQueSigo && !yo.siguiendo.contains(u.uid)) return false;
              if (q.isEmpty) return true;
              return u.nombre.toLowerCase().contains(q) || u.usuario.toLowerCase().contains(q);
            })
            .toList();

        if (usuarios.isEmpty) return _vacio('No se encontraron personas.');

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          itemCount: usuarios.length,
          itemBuilder: (context, i) {
            final u = usuarios[i];
            final loSigo = yo.siguiendo.contains(u.uid);
            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              elevation: 0,
              color: Colors.white,
              child: ListTile(
                leading: MingleAvatar(foto: u.foto, nombre: u.nombre),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(u.nombre,
                          overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    if (u.esPrivado) const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: Icon(Icons.lock, size: 14, color: Colors.grey),
                    ),
                  ],
                ),
                subtitle: Text('@${u.usuario}${loSigo ? '  ·  Lo seguís' : ''}'),
                trailing: Icon(Icons.arrow_forward_ios, size: 16, color: Colors.grey.shade400),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => PerfilUsuarioScreen(uidUsuario: u.uid)),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===================== PUBLICACIONES / HASHTAGS / LUGARES =====================
  bool _pasaFiltro(Map<String, dynamic> d) {
    switch (_filtro) {
      case FiltroContenido.todo:
        return true;
      case FiltroContenido.fotos:
        return listaDeStrings(d['imagenes']).isNotEmpty;
      case FiltroContenido.videos:
        return (d['videoUrl'] ?? '').toString().isNotEmpty;
      case FiltroContenido.encuestas:
        return d['encuesta'] is Map;
      case FiltroContenido.enlaces:
        return (d['link'] ?? '').toString().isNotEmpty;
    }
  }

  Widget _resultadosPosts(Usuario yo) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _postsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final q = _q.replaceAll('#', '');
        final docs = snapshot.data!.docs.where((doc) {
          final d = doc.data();
          if ((d['compartidoDe'] ?? '').toString().isNotEmpty) return false;
          if (yo.bloqueados.contains(d['autorId'])) return false;
          if (!_pasaFiltro(d)) return false;

          switch (_tipo) {
            case TipoBusqueda.hashtags:
              final tags = listaDeStrings(d['hashtags']);
              if (q.isEmpty) return tags.isNotEmpty;
              return tags.any((t) => t.contains(q));
            case TipoBusqueda.ubicaciones:
              final lugar = (d['ubicacion'] ?? '').toString().toLowerCase();
              if (lugar.isEmpty) return false;
              return q.isEmpty || lugar.contains(q);
            default:
              if (q.isEmpty) return true;
              return (d['descripcion'] ?? '').toString().toLowerCase().contains(q);
          }
        }).toList();

        // Hashtags populares como sugerencia
        Widget? sugerencias;
        if (_tipo == TipoBusqueda.hashtags && q.isEmpty) {
          final conteo = <String, int>{};
          for (final doc in snapshot.data!.docs) {
            for (final t in listaDeStrings(doc.data()['hashtags'])) {
              conteo[t] = (conteo[t] ?? 0) + 1;
            }
          }
          final top = conteo.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
          if (top.isNotEmpty) {
            sugerencias = Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: top.take(12).map((e) {
                  return ActionChip(
                    label: Text('#${e.key} (${e.value})'),
                    onPressed: () {
                      _controller.text = '#${e.key}';
                      setState(() => _q = e.key);
                    },
                  );
                }).toList(),
              ),
            );
          }
        }

        if (docs.isEmpty && sugerencias == null) return _vacio('No se encontraron resultados.');

        return ListView(
          padding: const EdgeInsets.only(bottom: 90),
          children: [
            if (sugerencias != null) sugerencias,
            ...docs.map((doc) => _ResultadoPost(postId: doc.id, data: doc.data(), yo: yo)),
          ],
        );
      },
    );
  }

  // ===================== GRUPOS =====================
  Widget _resultadosGrupos() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _gruposStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final grupos = snapshot.data!.docs.where((doc) {
          final nombre = (doc.data()['nombreGrupo'] ?? '').toString().toLowerCase();
          return _q.isEmpty || nombre.contains(_q);
        }).toList();

        if (grupos.isEmpty) return _vacio('No hay grupos públicos con ese nombre.');

        return ListView.builder(
          padding: const EdgeInsets.only(bottom: 90),
          itemCount: grupos.length,
          itemBuilder: (context, i) {
            final doc = grupos[i];
            final d = doc.data();
            final miembros = listaDeStrings(d['usuarios']);
            final soyMiembro = miembros.contains(_miUid);
            final nombre = (d['nombreGrupo'] ?? 'Grupo').toString();

            return Card(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
              elevation: 0,
              color: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: ListTile(
                leading: const CircleAvatar(
                  backgroundColor: MingleColors.violeta,
                  child: Icon(Icons.groups, color: Colors.white),
                ),
                title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${miembros.length} miembros'),
                trailing: soyMiembro
                    ? const Text('Miembro', style: TextStyle(color: Colors.grey))
                    : ElevatedButton(
                        onPressed: () async {
                          try {
                            await doc.reference.update({
                              'usuarios': FieldValue.arrayUnion([_miUid]),
                            });
                            if (context.mounted) mostrarMensaje(context, 'Te uniste a $nombre');
                          } catch (e) {
                            if (context.mounted) mostrarMensaje(context, 'No se pudo unir: $e', error: true);
                          }
                        },
                        child: const Text('Unirme'),
                      ),
                onTap: soyMiembro
                    ? () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(chatId: doc.id, esGrupo: true, receptorNombre: nombre),
                          ),
                        )
                    : null,
              ),
            );
          },
        );
      },
    );
  }

  Widget _vacio(String texto) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Text(texto, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
        ),
      );
}

/// Fila compacta de una publicación en los resultados
class _ResultadoPost extends StatelessWidget {
  final String postId;
  final Map<String, dynamic> data;
  final Usuario yo;
  const _ResultadoPost({required this.postId, required this.data, required this.yo});

  @override
  Widget build(BuildContext context) {
    final autorId = (data['autorId'] ?? '').toString();
    final imgs = listaDeStrings(data['imagenes']);
    final descripcion = (data['descripcion'] ?? '').toString();
    final ubicacion = (data['ubicacion'] ?? '').toString();
    final encuesta = data['encuesta'] is Map ? (data['encuesta']['pregunta'] ?? '').toString() : '';
    final esVideo = (data['videoUrl'] ?? '').toString().isNotEmpty;

    return FutureBuilder<Usuario>(
      future: UserCache.obtener(autorId),
      builder: (context, snap) {
        final autor = snap.data;
        if (autor != null && !puedoVerAutor(autor, yo)) return const SizedBox.shrink();

        return Card(
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
          elevation: 0,
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ListTile(
            contentPadding: const EdgeInsets.all(10),
            leading: SizedBox(
              width: 56,
              height: 56,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: imgs.isNotEmpty
                    ? MingleImage(url: imgs.first)
                    : Container(
                        color: MingleColors.violeta.withAlpha(25),
                        child: Icon(
                          esVideo ? Icons.play_circle_outline : (encuesta.isNotEmpty ? Icons.poll_outlined : Icons.notes),
                          color: MingleColors.violeta,
                        ),
                      ),
              ),
            ),
            title: Text(
              descripcion.isNotEmpty ? descripcion : (encuesta.isNotEmpty ? encuesta : 'Publicación'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              [
                '@${autor?.usuario ?? '...'}',
                if (ubicacion.isNotEmpty) '📍 $ubicacion',
                formatearFecha(data['fecha'] as Timestamp?),
              ].join('  ·  '),
              style: const TextStyle(fontSize: 12),
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => PostDetalleScreen(postId: postId)),
            ),
          ),
        );
      },
    );
  }
}
