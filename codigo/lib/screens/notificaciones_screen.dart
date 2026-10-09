import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'chat_screen.dart';
import 'feed.dart';
import 'mingle_utils.dart';
import 'perfil_usuario_screen.dart';
import 'social_service.dart';

class NotificacionesScreen extends StatelessWidget {
  const NotificacionesScreen({super.key});

  static const Map<String, IconData> _iconos = {
    'like': Icons.favorite,
    'comentario': Icons.chat_bubble,
    'mencion': Icons.alternate_email,
    'seguidor': Icons.person_add,
    'solicitud': Icons.how_to_reg,
    'solicitud_aceptada': Icons.check_circle,
    'nuevo_post': Icons.photo,
    'compartido': Icons.repeat,
    'mensaje': Icons.mail,
    'llamada': Icons.call,
  };

  Future<void> _marcarTodasLeidas(String uid) async {
    final pendientes = await FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notificaciones')
        .where('leido', isEqualTo: false)
        .get();
    final batch = FirebaseFirestore.instance.batch();
    for (final d in pendientes.docs) {
      batch.update(d.reference, {'leido': true});
    }
    await batch.commit();
  }

  Future<void> _abrir(BuildContext context, Map<String, dynamic> data) async {
    final tipo = (data['tipo'] ?? '').toString();
    final referencia = (data['referenciaId'] ?? '').toString();
    final emisor = (data['emisorId'] ?? '').toString();

    if (['like', 'comentario', 'mencion', 'nuevo_post', 'compartido'].contains(tipo) && referencia.isNotEmpty) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => PostDetalleScreen(postId: referencia)));
      return;
    }

    if (tipo == 'mensaje' && referencia.isNotEmpty) {
      try {
        final chat = await FirebaseFirestore.instance.collection('chats').doc(referencia).get();
        final d = chat.data();
        if (!context.mounted || d == null) return;
        if (d['esGrupo'] == true) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(
                chatId: referencia,
                esGrupo: true,
                receptorNombre: (d['nombreGrupo'] ?? 'Grupo').toString(),
              ),
            ),
          );
        } else {
          final otro = await UserCache.obtener(emisor);
          if (!context.mounted) return;
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(receptorUid: emisor, receptorNombre: otro.nombre, receptorFoto: otro.foto),
            ),
          );
        }
      } catch (_) {}
      return;
    }

    if (emisor.isNotEmpty) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => PerfilUsuarioScreen(uidUsuario: emisor)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final userRef = FirebaseFirestore.instance.collection('users').doc(uid);

    return Scaffold(
      appBar: mingleAppBar(
        'Notificaciones',
        actions: [
          IconButton(
            tooltip: 'Marcar todas como leídas',
            icon: const Icon(Icons.done_all),
            onPressed: () => _marcarTodasLeidas(uid),
          ),
        ],
      ),
      body: uid.isEmpty
          ? const Center(child: Text('Iniciá sesión para ver notificaciones'))
          : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: userRef.snapshots(),
              builder: (context, miSnap) {
                final yo = Usuario.fromMap(uid, miSnap.data?.data());

                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: userRef.collection('notificaciones').orderBy('fecha', descending: true).limit(100).snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

                    final docs = snapshot.data!.docs;
                    if (docs.isEmpty) {
                      return const Center(
                        child: Text('No tenés notificaciones por el momento',
                            style: TextStyle(color: Colors.grey, fontSize: 16)),
                      );
                    }

                    return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (context, index) {
                        final doc = docs[index];
                        final data = doc.data();
                        final tipo = (data['tipo'] ?? '').toString();
                        final titulo = (data['titulo'] ?? 'Notificación').toString();
                        final mensaje = (data['mensaje'] ?? '').toString();
                        final leido = data['leido'] == true;
                        final emisor = (data['emisorId'] ?? '').toString();
                        final solicitudPendiente = tipo == 'solicitud' && yo.solicitudes.contains(emisor);

                        return Dismissible(
                          key: ValueKey(doc.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            color: Colors.redAccent,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 20),
                            child: const Icon(Icons.delete, color: Colors.white),
                          ),
                          onDismissed: (_) => doc.reference.delete(),
                          child: Card(
                            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            color: leido ? Colors.white : Colors.pink.shade50,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            child: Column(
                              children: [
                                ListTile(
                                  leading: FutureBuilder<Usuario>(
                                    future: UserCache.obtener(emisor),
                                    builder: (context, s) {
                                      return Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          MingleAvatar(foto: s.data?.foto ?? '', nombre: s.data?.nombre ?? '?'),
                                          Positioned(
                                            right: -4,
                                            bottom: -4,
                                            child: Container(
                                              padding: const EdgeInsets.all(3),
                                              decoration: const BoxDecoration(
                                                  color: MingleColors.rosaNeon, shape: BoxShape.circle),
                                              child: Icon(_iconos[tipo] ?? Icons.notifications,
                                                  size: 11, color: Colors.white),
                                            ),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                  title: Text(
                                    titulo,
                                    style: TextStyle(fontWeight: leido ? FontWeight.normal : FontWeight.bold),
                                  ),
                                  subtitle: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (mensaje.isNotEmpty) Text(mensaje),
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4.0),
                                        child: Text(
                                          formatearFecha(data['fecha'] as Timestamp?),
                                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: () {
                                    if (!leido) doc.reference.update({'leido': true});
                                    _abrir(context, data);
                                  },
                                ),
                                if (solicitudPendiente)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: MingleColors.violeta,
                                              foregroundColor: Colors.white,
                                            ),
                                            onPressed: () async {
                                              await SocialService.aceptarSolicitud(emisor);
                                              await doc.reference.update({'leido': true});
                                            },
                                            child: const Text('Aceptar'),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: OutlinedButton(
                                            onPressed: () async {
                                              await SocialService.rechazarSolicitud(emisor);
                                              await doc.reference.update({'leido': true});
                                            },
                                            child: const Text('Rechazar'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
    );
  }
}
