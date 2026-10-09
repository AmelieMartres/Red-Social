import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'lista_usuarios_screen.dart';
import 'mingle_utils.dart';
import 'social_service.dart';

class StoryViewScreen extends StatefulWidget {
  /// Historias de UNA persona, ordenadas de la más vieja a la más nueva.
  /// Cada mapa debe incluir 'id' (el id del documento).
  final List<Map<String, dynamic>> historias;
  final Usuario autor;

  const StoryViewScreen({super.key, required this.historias, required this.autor});

  @override
  State<StoryViewScreen> createState() => _StoryViewScreenState();
}

class _StoryViewScreenState extends State<StoryViewScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  int _indice = 0;
  bool _cerrando = false;

  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';
  bool get _esMia => widget.autor.uid == _miUid;
  Map<String, dynamic> get _actual => widget.historias[_indice];

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this, duration: const Duration(seconds: 6))
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _siguiente();
      });
    _marcarVista();
    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _mostrar(int i) {
    setState(() => _indice = i);
    _marcarVista();
    _anim
      ..reset()
      ..forward();
  }

  void _siguiente() {
    if (_indice < widget.historias.length - 1) {
      _mostrar(_indice + 1);
    } else {
      _cerrar();
    }
  }

  void _anterior() {
    if (_indice > 0) {
      _mostrar(_indice - 1);
    } else {
      _anim
        ..reset()
        ..forward();
    }
  }

  void _cerrar() {
    if (_cerrando) return;
    _cerrando = true;
    _anim.stop();
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _marcarVista() async {
    if (_esMia || _miUid.isEmpty) return;
    final id = _actual['id']?.toString();
    if (id == null) return;
    if (listaDeStrings(_actual['vistas']).contains(_miUid)) return;
    try {
      await FirebaseFirestore.instance.collection('historias').doc(id).update({
        'vistas': FieldValue.arrayUnion([_miUid]),
      });
    } catch (_) {}
  }

  Future<void> _eliminar() async {
    _anim.stop();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Eliminar esta historia?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (ok == true) {
      try {
        await FirebaseFirestore.instance.collection('historias').doc(_actual['id'].toString()).delete();
      } catch (_) {}
      _cerrar();
    } else {
      _anim.forward();
    }
  }

  Future<void> _verVistas() async {
    _anim.stop();
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ListaUsuariosScreen(titulo: 'Vistas', uids: listaDeStrings(_actual['vistas'])),
      ),
    );
    if (mounted && !_cerrando) _anim.forward();
  }

  @override
  Widget build(BuildContext context) {
    final String imagenUrl = (_actual['imagenUrl'] ?? '').toString();
    final String texto = (_actual['texto'] ?? '').toString();
    final int fondo = (_actual['colorFondo'] as num?)?.toInt() ?? 0;
    final colores = fondosHistoria[fondo.clamp(0, fondosHistoria.length - 1)];
    final vistas = listaDeStrings(_actual['vistas']);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          onTapUp: (details) {
            final ancho = MediaQuery.of(context).size.width;
            if (details.globalPosition.dx < ancho / 3) {
              _anterior();
            } else {
              _siguiente();
            }
          },
          onLongPressStart: (_) => _anim.stop(),
          onLongPressEnd: (_) => _anim.forward(),
          onVerticalDragEnd: (d) {
            if ((d.primaryVelocity ?? 0) > 300) _cerrar();
          },
          child: Stack(
            children: [
              // Contenido
              Positioned.fill(
                child: imagenUrl.isNotEmpty
                    ? MingleImage(url: imagenUrl, fit: BoxFit.contain)
                    : Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: colores,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(30),
                        child: Text(
                          texto,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.bold),
                        ),
                      ),
              ),

              // Barras de progreso + autor
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                    child: AnimatedBuilder(
                      animation: _anim,
                      builder: (context, _) {
                        return Row(
                          children: List.generate(widget.historias.length, (i) {
                            final double valor = i < _indice ? 1.0 : (i == _indice ? _anim.value : 0.0);
                            return Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: LinearProgressIndicator(
                                  value: valor,
                                  minHeight: 3,
                                  backgroundColor: Colors.white38,
                                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              ),
                            );
                          }),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Row(
                      children: [
                        MingleAvatar(foto: widget.autor.foto, nombre: widget.autor.nombre, radius: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${widget.autor.nombre}  ·  ${formatearFecha(_actual['fecha'] as Timestamp?)}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                        ),
                        if (_esMia)
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.white),
                            onPressed: _eliminar,
                          )
                        else
                          IconButton(
                            icon: const Icon(Icons.flag_outlined, color: Colors.white),
                            onPressed: () async {
                              _anim.stop();
                              await SocialService.mostrarDialogoReporte(
                                context,
                                tipo: 'historia',
                                objetivoId: _actual['id'].toString(),
                              );
                              if (mounted && !_cerrando) _anim.forward();
                            },
                          ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: _cerrar,
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Texto sobre la foto
              if (texto.isNotEmpty && imagenUrl.isNotEmpty)
                Positioned(
                  bottom: 60,
                  left: 20,
                  right: 20,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                    child: Text(
                      texto,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ),
                ),

              // Vistas (solo en mis historias)
              if (_esMia)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: TextButton.icon(
                      onPressed: _verVistas,
                      icon: const Icon(Icons.visibility_outlined, color: Colors.white),
                      label: Text('${vistas.length} ${vistas.length == 1 ? 'vista' : 'vistas'}',
                          style: const TextStyle(color: Colors.white)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
