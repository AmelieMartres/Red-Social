import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'busqueda_screen.dart';
import 'conversaciones_screen.dart';
import 'crear_post_screen.dart';
import 'feed.dart';
import 'llamada_screen.dart';
import 'mingle_utils.dart';
import 'notificaciones_screen.dart';
import 'notification_service.dart';
import 'perfil_usuario_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  const MainNavigationScreen({super.key});

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> {
  int _currentIndex = 0;
  StreamSubscription? _llamadasSub;
  final Set<String> _llamadasMostradas = {};

  late final String _uid;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _notifStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _chatsStream;

  @override
  void initState() {
    super.initState();
    _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    _notifStream = FirebaseFirestore.instance
        .collection('users')
        .doc(_uid)
        .collection('notificaciones')
        .where('leido', isEqualTo: false)
        .snapshots();
    _chatsStream = FirebaseFirestore.instance
        .collection('chats')
        .where('usuarios', arrayContains: _uid)
        .snapshots();

    if (_uid.isNotEmpty) {
      NotificationService.iniciarParaUsuario(_uid);
      _escucharLlamadasEntrantes();
    }
  }

  @override
  void dispose() {
    _llamadasSub?.cancel();
    super.dispose();
  }

  // ================= LLAMADAS ENTRANTES =================
  void _escucharLlamadasEntrantes() {
    _llamadasSub = FirebaseFirestore.instance
        .collection('llamadas')
        .where('receptorId', isEqualTo: _uid)
        .where('estado', isEqualTo: 'llamando')
        .snapshots()
        .listen((snap) {
      for (final cambio in snap.docChanges) {
        if (cambio.type != DocumentChangeType.added) continue;
        final doc = cambio.doc;
        if (_llamadasMostradas.contains(doc.id)) continue;
        final data = doc.data();
        if (data == null) continue;

        // Ignoramos llamadas viejas que quedaron colgadas
        final Timestamp? fecha = data['fecha'] as Timestamp?;
        if (fecha != null && DateTime.now().difference(fecha.toDate()).inSeconds > 60) continue;

        _llamadasMostradas.add(doc.id);
        _mostrarLlamadaEntrante(doc.id, data);
      }
    }, onError: (e) => debugPrint('Error escuchando llamadas: $e'));
  }

  Future<void> _mostrarLlamadaEntrante(String llamadaId, Map<String, dynamic> data) async {
    if (!mounted) return;
    final String nombre = (data['llamadorNombre'] ?? 'Alguien').toString();
    final bool esVideo = data['tipo'] == 'video';
    final ref = FirebaseFirestore.instance.collection('llamadas').doc(llamadaId);
    bool dialogoCerrado = false;

    final aceptar = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: ref.snapshots(),
        builder: (ctx, snap) {
          final estado = snap.data?.data()?['estado'];
          if (snap.hasData && estado != 'llamando') {
            // El que llamaba cortó
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!dialogoCerrado) {
                dialogoCerrado = true;
                Navigator.of(ctx).pop(false);
              }
            });
          }
          return AlertDialog(
            title: Text(esVideo ? '📹 Videollamada entrante' : '📞 Llamada entrante'),
            content: Text('$nombre te está llamando...'),
            actions: [
              TextButton(
                onPressed: () {
                  if (dialogoCerrado) return;
                  dialogoCerrado = true;
                  Navigator.of(ctx).pop(false);
                },
                child: const Text('Rechazar', style: TextStyle(color: Colors.red)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                onPressed: () {
                  if (dialogoCerrado) return;
                  dialogoCerrado = true;
                  Navigator.of(ctx).pop(true);
                },
                child: const Text('Atender'),
              ),
            ],
          );
        },
      ),
    );

    if (!mounted) return;
    if (aceptar == true) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => LlamadaScreen(
            llamadaId: llamadaId,
            otroUid: (data['llamadorId'] ?? '').toString(),
            otroNombre: nombre,
            esVideo: esVideo,
            esLlamador: false,
          ),
        ),
      );
    } else {
      try {
        final actual = await ref.get();
        if (actual.data()?['estado'] == 'llamando') {
          await ref.update({'estado': 'rechazada'});
        }
      } catch (_) {}
    }
  }

  // ================= UI =================
  @override
  Widget build(BuildContext context) {
    if (_uid.isEmpty) {
      return const Scaffold(body: Center(child: Text('Iniciá sesión nuevamente.')));
    }

    return Scaffold(
      backgroundColor: MingleColors.fondo,
      floatingActionButton: _currentIndex == 0
          ? FloatingActionButton(
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const CrearPostScreen()));
              },
              backgroundColor: MingleColors.rosaNeon,
              child: const Icon(Icons.add, color: Colors.white, size: 28),
            )
          : null,
      appBar: AppBar(
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.all_inclusive, color: Colors.white, size: 24),
            SizedBox(width: 8),
            Text('Mingle',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 20)),
          ],
        ),
        centerTitle: true,
        automaticallyImplyLeading: false,
        actions: [
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _notifStream,
            builder: (context, snapshot) {
              final int sinLeer = snapshot.data?.docs.length ?? 0;
              return IconButton(
                icon: Badge(
                  isLabelVisible: sinLeer > 0,
                  label: Text(sinLeer > 99 ? '99+' : '$sinLeer'),
                  backgroundColor: Colors.redAccent,
                  child: const Icon(Icons.notifications_none_outlined, color: Colors.white),
                ),
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificacionesScreen()));
                },
              );
            },
          ),
          const SizedBox(width: 8),
        ],
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: MingleColors.gradiente)),
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          const FeedScreen(),
          const BusquedaScreen(),
          const ConversacionesScreen(embebido: true),
          PerfilUsuarioScreen(uidUsuario: _uid, embebido: true),
        ],
      ),
      bottomNavigationBar: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _chatsStream,
        builder: (context, snapshot) {
          int mensajesSinLeer = 0;
          for (final doc in snapshot.data?.docs ?? []) {
            final noLeidos = doc.data()['noLeidos'];
            if (noLeidos is Map && noLeidos[_uid] is num) {
              mensajesSinLeer += (noLeidos[_uid] as num).toInt();
            }
          }
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.only(topLeft: Radius.circular(30), topRight: Radius.circular(30)),
            ),
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: BottomNavigationBar(
                  currentIndex: _currentIndex,
                  onTap: (index) => setState(() => _currentIndex = index),
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  selectedItemColor: MingleColors.violeta,
                  unselectedItemColor: Colors.grey.shade400,
                  showUnselectedLabels: true,
                  type: BottomNavigationBarType.fixed,
                  items: [
                    BottomNavigationBarItem(
                      icon: _icono(0, Icons.home, Icons.home_outlined),
                      label: 'Inicio',
                    ),
                    BottomNavigationBarItem(
                      icon: _icono(1, Icons.search, Icons.search),
                      label: 'Buscar',
                    ),
                    BottomNavigationBarItem(
                      icon: Badge(
                        isLabelVisible: mensajesSinLeer > 0,
                        label: Text('$mensajesSinLeer'),
                        child: _icono(2, Icons.chat_bubble, Icons.chat_bubble_outline),
                      ),
                      label: 'Mensajes',
                    ),
                    BottomNavigationBarItem(
                      icon: _icono(3, Icons.person, Icons.person_outline),
                      label: 'Perfil',
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _icono(int indice, IconData activo, IconData inactivo) {
    if (_currentIndex != indice) return Icon(inactivo, size: 26);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: MingleColors.rosaNeon.withAlpha(51),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Icon(activo, color: MingleColors.rosaNeon, size: 24),
    );
  }
}
