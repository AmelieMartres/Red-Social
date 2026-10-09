import 'package:flutter/material.dart';

import 'mingle_utils.dart';
import 'perfil_usuario_screen.dart';

class ListaUsuariosScreen extends StatelessWidget {
  final String titulo;
  final List<String> uids;

  const ListaUsuariosScreen({super.key, required this.titulo, required this.uids});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: mingleAppBar(titulo),
      body: uids.isEmpty
          ? Center(
              child: Text('No hay usuarios para mostrar.',
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
            )
          // Antes usaba whereIn (máximo 30). Ahora carga uno por uno con caché, sin límite.
          : FutureBuilder<List<Usuario>>(
              future: Future.wait(uids.map(UserCache.obtener)),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error al cargar la lista: ${snapshot.error}'));
                }
                final usuarios = (snapshot.data ?? []).where((u) => u.existe).toList();
                if (usuarios.isEmpty) {
                  return const Center(child: Text('No se encontraron usuarios.'));
                }

                return ListView.builder(
                  itemCount: usuarios.length,
                  itemBuilder: (context, index) {
                    final u = usuarios[index];
                    return Card(
                      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      elevation: 0,
                      color: Colors.white,
                      child: ListTile(
                        leading: MingleAvatar(foto: u.foto, nombre: u.nombre),
                        title: Text(u.nombre, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('@${u.usuario}'),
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
            ),
    );
  }
}
