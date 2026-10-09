import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'chat_screen.dart';
import 'mingle_utils.dart';
import 'notification_service.dart';

class CrearGrupoScreen extends StatefulWidget {
  const CrearGrupoScreen({super.key});

  @override
  State<CrearGrupoScreen> createState() => _CrearGrupoScreenState();
}

class _CrearGrupoScreenState extends State<CrearGrupoScreen> {
  final TextEditingController _nombreController = TextEditingController();
  final Set<String> _seleccionados = {};
  bool _publico = false;
  bool _creando = false;
  late final Future<List<Usuario>> _contactosFuture;

  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _contactosFuture = _cargarContactos();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    super.dispose();
  }

  /// Personas que sigo + mis seguidores
  Future<List<Usuario>> _cargarContactos() async {
    final doc = await FirebaseFirestore.instance.collection('users').doc(_miUid).get();
    final yo = Usuario.fromMap(_miUid, doc.data());
    final uids = <String>{...yo.siguiendo, ...yo.seguidores}..removeAll(yo.bloqueados);
    final usuarios = await Future.wait(uids.map(UserCache.obtener));
    return usuarios.where((u) => u.existe).toList()..sort((a, b) => a.nombre.compareTo(b.nombre));
  }

  Future<void> _crear() async {
    final nombre = _nombreController.text.trim();
    if (nombre.isEmpty) {
      mostrarMensaje(context, 'Ponele un nombre al grupo.', error: true);
      return;
    }
    if (_seleccionados.isEmpty) {
      mostrarMensaje(context, 'Elegí al menos una persona.', error: true);
      return;
    }

    setState(() => _creando = true);
    try {
      final miembros = [_miUid, ..._seleccionados];
      final ref = await FirebaseFirestore.instance.collection('chats').add({
        'esGrupo': true,
        'nombreGrupo': nombre,
        'adminId': _miUid,
        'publico': _publico,
        'usuarios': miembros,
        'ultimoMensaje': 'Grupo creado',
        'ultimoTimestamp': FieldValue.serverTimestamp(),
        'noLeidos': {},
      });

      final yo = await UserCache.obtener(_miUid);
      for (final uid in _seleccionados) {
        NotificationService.enviarNotificacion(
          usuarioDestinoId: uid,
          titulo: 'Nuevo grupo 👥',
          mensaje: '${yo.nombre} te agregó al grupo "$nombre".',
          tipo: 'mensaje',
          referenciaId: ref.id,
        );
      }

      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => ChatScreen(chatId: ref.id, esGrupo: true, receptorNombre: nombre)),
      );
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo crear el grupo: $e', error: true);
    } finally {
      if (mounted) setState(() => _creando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: mingleAppBar(
        'Nuevo grupo',
        actions: [
          TextButton(
            onPressed: _creando ? null : _crear,
            child: _creando
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Crear', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _nombreController,
              decoration: InputDecoration(
                hintText: 'Nombre del grupo',
                prefixIcon: const Icon(Icons.groups_outlined),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
          ),
          SwitchListTile(
            value: _publico,
            onChanged: (v) => setState(() => _publico = v),
            title: const Text('Grupo público'),
            subtitle: const Text('Aparece en el buscador y cualquiera puede unirse.'),
            activeColor: MingleColors.violeta,
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Elegí participantes (${_seleccionados.length})',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: MingleColors.violeta)),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Usuario>>(
              future: _contactosFuture,
              builder: (context, snap) {
                if (!snap.hasData) return const Center(child: CircularProgressIndicator());
                final contactos = snap.data!;
                if (contactos.isEmpty) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(30),
                      child: Text(
                        'Todavía no seguís a nadie ni tenés seguidores.\nBuscá personas para armar un grupo.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  );
                }
                return ListView.builder(
                  itemCount: contactos.length,
                  itemBuilder: (context, i) {
                    final u = contactos[i];
                    final marcado = _seleccionados.contains(u.uid);
                    return CheckboxListTile(
                      value: marcado,
                      onChanged: (v) => setState(() {
                        v == true ? _seleccionados.add(u.uid) : _seleccionados.remove(u.uid);
                      }),
                      secondary: MingleAvatar(foto: u.foto, nombre: u.nombre),
                      title: Text(u.nombre),
                      subtitle: Text('@${u.usuario}'),
                      activeColor: MingleColors.violeta,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
