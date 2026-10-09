import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'chat_screen.dart';

class ChatsListScreen extends StatelessWidget {
  const ChatsListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final miUid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mensajes'),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<QuerySnapshot>(
        // Buscamos los chats donde el usuario actual participa
        stream: FirebaseFirestore.instance
            .collection('chats')
            .where('usuarios', arrayContains: miUid)
            .orderBy('ultimoTimestamp', descending: true)
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
            return const Center(
              child: Text(
                'No tienes mensajes aún.\nBusca un usuario para chatear.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey, fontSize: 16),
              ),
            );
          }

          final chats = snapshot.data!.docs;

          return ListView.builder(
            itemCount: chats.length,
            itemBuilder: (context, index) {
              final chatData = chats[index].data() as Map<String, dynamic>;
              final List usuarios = chatData['usuarios'] ?? [];
              
              // Encontrar el UID del OTRO usuario
              final otroUid = usuarios.firstWhere((uid) => uid != miUid, orElse: () => '');

              // Consultar los datos del otro usuario para mostrar su nombre y foto
              return FutureBuilder<DocumentSnapshot>(
                future: FirebaseFirestore.instance.collection('usuarios').doc(otroUid).get(),
                builder: (context, userSnapshot) {
                  if (!userSnapshot.hasData || !userSnapshot.data!.exists) {
                    return const SizedBox.shrink();
                  }

                  final userData = userSnapshot.data!.data() as Map<String, dynamic>;
                  final nombre = userData['nombre'] ?? userData['usuario'] ?? 'Usuario';
                  final foto = userData['fotoPerfil'];

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: Colors.purple.shade100,
                      backgroundImage: foto != null && foto.isNotEmpty ? NetworkImage(foto) : null,
                      child: foto == null || foto.isEmpty ? Text(nombre[0].toUpperCase()) : null,
                    ),
                    title: Text(nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text(
                      chatData['ultimoMensaje'] ?? 'Nuevo chat',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => ChatScreen(
                            receptorUid: otroUid,
                            receptorNombre: nombre,
                            receptorFoto: foto,
                          ),
                        ),
                      );
                    },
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