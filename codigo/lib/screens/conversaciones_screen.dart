import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'chat_screen.dart';
import 'crear_grupo_screen.dart';
import 'mingle_utils.dart';

/// Reemplaza también a chats_list_screen.dart (borralo).
class ConversacionesScreen extends StatefulWidget {
  final bool embebido;
  const ConversacionesScreen({super.key, this.embebido = false});

  @override
  State<ConversacionesScreen> createState() => _ConversacionesScreenState();
}

class _ConversacionesScreenState extends State<ConversacionesScreen> {
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _stream;
  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    // Sin orderBy: así no hace falta crear un índice compuesto en Firestore
    _stream = FirebaseFirestore.instance
        .collection('chats')
        .where('usuarios', arrayContains: _miUid)
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    final cuerpo = StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) return Center(child: Text('Error: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());

        final chats = snapshot.data!.docs.toList()
          ..sort((a, b) {
            final fa = (a.data()['ultimoTimestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
            final fb = (b.data()['ultimoTimestamp'] as Timestamp?)?.toDate() ?? DateTime.now();
            return fb.compareTo(fa);
          });

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Mensajes', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  ),
                  TextButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CrearGrupoScreen()),
                    ),
                    icon: const Icon(Icons.group_add_outlined),
                    label: const Text('Nuevo grupo'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: chats.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.chat_bubble_outline, size: 80, color: Colors.grey.shade400),
                          const SizedBox(height: 16),
                          const Text(
                            'No tenés conversaciones aún.\nEntrá al perfil de alguien y tocá "Mensaje".',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 15, color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 90),
                      itemCount: chats.length,
                      itemBuilder: (context, index) => _FilaChat(doc: chats[index], miUid: _miUid),
                    ),
            ),
          ],
        );
      },
    );

    if (widget.embebido) return cuerpo;
    return Scaffold(appBar: mingleAppBar('Mensajes directos'), body: cuerpo);
  }
}

class _FilaChat extends StatelessWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>> doc;
  final String miUid;
  const _FilaChat({required this.doc, required this.miUid});

  @override
  Widget build(BuildContext context) {
    final data = doc.data();
    final esGrupo = data['esGrupo'] == true;
    final usuarios = listaDeStrings(data['usuarios'] ?? data['participantes']);
    final ultimoMensaje = (data['ultimoMensaje'] ?? 'Iniciá una conversación').toString();
    final noLeidosMap = data['noLeidos'];
    final int noLeidos =
        (noLeidosMap is Map && noLeidosMap[miUid] is num) ? (noLeidosMap[miUid] as num).toInt() : 0;
    final hora = formatearFecha(data['ultimoTimestamp'] as Timestamp?);

    Widget fila({required Widget avatar, required String nombre, required VoidCallback onTap}) {
      return ListTile(
        leading: avatar,
        title: Text(nombre,
            style: TextStyle(fontWeight: noLeidos > 0 ? FontWeight.w900 : FontWeight.bold)),
        subtitle: Text(
          ultimoMensaje,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: noLeidos > 0 ? Colors.black87 : Colors.grey.shade600,
            fontWeight: noLeidos > 0 ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(hora, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
            if (noLeidos > 0)
              Container(
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: MingleColors.rosaNeon,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('$noLeidos', style: const TextStyle(color: Colors.white, fontSize: 11)),
              ),
          ],
        ),
        onTap: onTap,
      );
    }

    if (esGrupo) {
      final nombre = (data['nombreGrupo'] ?? 'Grupo').toString();
      return fila(
        avatar: const CircleAvatar(
          backgroundColor: MingleColors.violeta,
          child: Icon(Icons.groups, color: Colors.white),
        ),
        nombre: nombre,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChatScreen(chatId: doc.id, esGrupo: true, receptorNombre: nombre)),
        ),
      );
    }

    final otroUid = usuarios.firstWhere((id) => id != miUid, orElse: () => '');
    if (otroUid.isEmpty) return const SizedBox.shrink();

    return FutureBuilder<Usuario>(
      future: UserCache.obtener(otroUid),
      builder: (context, snap) {
        final otro = snap.data;
        final nombre = otro?.nombre ?? 'Cargando...';
        return fila(
          avatar: MingleAvatar(foto: otro?.foto ?? '', nombre: nombre),
          nombre: nombre,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(
                receptorUid: otroUid,
                receptorNombre: nombre,
                receptorFoto: otro?.foto,
              ),
            ),
          ),
        );
      },
    );
  }
}
