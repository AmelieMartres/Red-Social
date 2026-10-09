import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import 'mingle_utils.dart';
import 'notification_service.dart';

/// Llamadas de voz y video 1 a 1 con WebRTC.
/// Firestore se usa solo para "presentar" a los dos teléfonos (colección 'llamadas');
/// el audio y el video viajan directo entre los dispositivos.
class LlamadaScreen extends StatefulWidget {
  final String? llamadaId; // null si soy el que llama
  final String otroUid;
  final String otroNombre;
  final bool esVideo;
  final bool esLlamador;

  const LlamadaScreen({
    super.key,
    this.llamadaId,
    required this.otroUid,
    required this.otroNombre,
    required this.esVideo,
    required this.esLlamador,
  });

  @override
  State<LlamadaScreen> createState() => _LlamadaScreenState();
}

class _LlamadaScreenState extends State<LlamadaScreen> {
  static const Map<String, dynamic> _configuracion = {
    'iceServers': [
      {
        'urls': ['stun:stun1.l.google.com:19302', 'stun:stun2.l.google.com:19302'],
      },
    ],
  };

  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();

  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  DocumentReference<Map<String, dynamic>>? _llamadaRef;

  final List<StreamSubscription> _subs = [];
  final List<RTCIceCandidate> _candidatosPendientes = [];
  bool _descripcionRemotaLista = false;
  bool _procesandoRespuesta = false;

  String _estado = 'Conectando...';
  bool _conectada = false;
  bool _microfono = true;
  bool _camara = true;
  bool _liberado = false;
  bool _cerrando = false;
  bool _renderersListos = false;

  Timer? _timeout;
  Timer? _reloj;
  Duration _duracion = Duration.zero;

  String get _miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void dispose() {
    _liberarRecursos();
    if (_renderersListos) {
      _localRenderer.dispose();
      _remoteRenderer.dispose();
    }
    super.dispose();
  }

  // ===================== INICIO =====================
  Future<void> _iniciar() async {
    try {
      await _localRenderer.initialize();
      await _remoteRenderer.initialize();
      _renderersListos = true;

      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': widget.esVideo ? {'facingMode': 'user'} : false,
      });
      _localRenderer.srcObject = _localStream;

      _pc = await createPeerConnection(_configuracion);
      for (final track in _localStream!.getTracks()) {
        await _pc!.addTrack(track, _localStream!);
      }

      _pc!.onTrack = (RTCTrackEvent event) {
        if (event.streams.isNotEmpty && mounted) {
          setState(() => _remoteRenderer.srcObject = event.streams[0]);
        }
      };

      _pc!.onConnectionState = (RTCPeerConnectionState state) {
        if (!mounted) return;
        if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
          _timeout?.cancel();
          setState(() {
            _conectada = true;
            _estado = 'En llamada';
          });
          _reloj ??= Timer.periodic(const Duration(seconds: 1), (_) {
            if (mounted) setState(() => _duracion += const Duration(seconds: 1));
          });
        } else if (state == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
          setState(() => _estado = 'Se perdió la conexión');
          _colgar();
        }
      };

      if (widget.esLlamador) {
        await _crearLlamada();
      } else {
        await _contestarLlamada();
      }
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        setState(() => _estado = 'No se pudo iniciar la llamada.\nRevisá los permisos de cámara y micrófono.');
      }
      debugPrint('Error iniciando llamada: $e');
    }
  }

  // ===================== EL QUE LLAMA =====================
  Future<void> _crearLlamada() async {
    final yo = await UserCache.obtener(_miUid);
    _llamadaRef = _db.collection('llamadas').doc();

    final offer = await _pc!.createOffer();

    // El documento se crea YA con la oferta, así el otro puede atender enseguida
    await _llamadaRef!.set({
      'llamadorId': _miUid,
      'llamadorNombre': yo.nombre,
      'receptorId': widget.otroUid,
      'participantes': [_miUid, widget.otroUid],
      'tipo': widget.esVideo ? 'video' : 'voz',
      'estado': 'llamando',
      'offer': {'type': offer.type, 'sdp': offer.sdp},
      'fecha': FieldValue.serverTimestamp(),
    });

    final candidatosLlamador = _llamadaRef!.collection('callerCandidates');
    _pc!.onIceCandidate = (RTCIceCandidate candidato) {
      if (candidato.candidate != null) candidatosLlamador.add(_candidatoAMapa(candidato));
    };
    await _pc!.setLocalDescription(offer);

    if (mounted) setState(() => _estado = 'Llamando a ${widget.otroNombre}...');

    // Aviso por si no tiene la app abierta
    NotificationService.enviarNotificacion(
      usuarioDestinoId: widget.otroUid,
      titulo: widget.esVideo ? '📹 Videollamada' : '📞 Llamada',
      mensaje: '${yo.nombre} te está llamando.',
      tipo: 'llamada',
      referenciaId: _llamadaRef!.id,
    );

    // Escuchar la respuesta y el estado
    _subs.add(_llamadaRef!.snapshots().listen((snap) async {
      final data = snap.data();
      if (data == null) return;
      final estado = data['estado'];
      if (estado == 'rechazada') {
        if (mounted) setState(() => _estado = 'Llamada rechazada');
        await Future.delayed(const Duration(seconds: 1));
        _cerrarPantalla(actualizarEstado: false);
        return;
      }
      if (estado == 'finalizada') {
        _cerrarPantalla(actualizarEstado: false);
        return;
      }
      final answer = data['answer'];
      if (answer is Map && !_descripcionRemotaLista && !_procesandoRespuesta) {
        _procesandoRespuesta = true;
        await _pc?.setRemoteDescription(
          RTCSessionDescription(answer['sdp'] as String?, answer['type'] as String?),
        );
        _descripcionRemotaLista = true;
        _agregarCandidatosPendientes();
      }
    }));

    _subs.add(_llamadaRef!.collection('calleeCandidates').snapshots().listen((snap) {
      for (final cambio in snap.docChanges) {
        if (cambio.type == DocumentChangeType.added) {
          final d = cambio.doc.data();
          if (d != null) _agregarCandidato(d);
        }
      }
    }));

    // Si no atiende en 40 segundos, cortamos
    _timeout = Timer(const Duration(seconds: 40), () {
      if (!_conectada) {
        if (mounted) setState(() => _estado = 'No contestó');
        _colgar();
      }
    });
  }

  // ===================== EL QUE ATIENDE =====================
  Future<void> _contestarLlamada() async {
    _llamadaRef = _db.collection('llamadas').doc(widget.llamadaId);
    final snap = await _llamadaRef!.get();
    final data = snap.data();

    if (data == null || data['estado'] != 'llamando' || data['offer'] is! Map) {
      if (mounted) setState(() => _estado = 'La llamada ya terminó');
      await Future.delayed(const Duration(seconds: 2));
      _cerrarPantalla(actualizarEstado: false);
      return;
    }

    final candidatosReceptor = _llamadaRef!.collection('calleeCandidates');
    _pc!.onIceCandidate = (RTCIceCandidate candidato) {
      if (candidato.candidate != null) candidatosReceptor.add(_candidatoAMapa(candidato));
    };

    final offer = data['offer'] as Map;
    await _pc!.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?));
    _descripcionRemotaLista = true;

    _subs.add(_llamadaRef!.collection('callerCandidates').snapshots().listen((snap) {
      for (final cambio in snap.docChanges) {
        if (cambio.type == DocumentChangeType.added) {
          final d = cambio.doc.data();
          if (d != null) _agregarCandidato(d);
        }
      }
    }));

    final answer = await _pc!.createAnswer();
    await _pc!.setLocalDescription(answer);
    await _llamadaRef!.update({
      'answer': {'type': answer.type, 'sdp': answer.sdp},
      'estado': 'en_curso',
    });

    if (mounted) setState(() => _estado = 'Conectando...');

    _subs.add(_llamadaRef!.snapshots().listen((snap) {
      if (snap.data()?['estado'] == 'finalizada') _cerrarPantalla(actualizarEstado: false);
    }));
  }

  // ===================== CANDIDATOS ICE =====================
  Map<String, dynamic> _candidatoAMapa(RTCIceCandidate c) => {
        'candidate': c.candidate,
        'sdpMid': c.sdpMid,
        'sdpMLineIndex': c.sdpMLineIndex,
      };

  void _agregarCandidato(Map<String, dynamic> d) {
    final candidato = RTCIceCandidate(
      d['candidate'] as String?,
      d['sdpMid'] as String?,
      (d['sdpMLineIndex'] as num?)?.toInt(),
    );
    if (_descripcionRemotaLista) {
      _pc?.addCandidate(candidato);
    } else {
      _candidatosPendientes.add(candidato);
    }
  }

  void _agregarCandidatosPendientes() {
    for (final c in _candidatosPendientes) {
      _pc?.addCandidate(c);
    }
    _candidatosPendientes.clear();
  }

  // ===================== CONTROLES =====================
  void _toggleMicrofono() {
    setState(() => _microfono = !_microfono);
    for (final t in _localStream?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = _microfono;
    }
  }

  void _toggleCamara() {
    setState(() => _camara = !_camara);
    for (final t in _localStream?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = _camara;
    }
  }

  Future<void> _cambiarCamara() async {
    final pistas = _localStream?.getVideoTracks() ?? [];
    if (pistas.isEmpty) return;
    try {
      await Helper.switchCamera(pistas.first);
    } catch (_) {
      if (mounted) mostrarMensaje(context, 'No se pudo cambiar de cámara');
    }
  }

  Future<void> _colgar() async {
    await _cerrarPantalla(actualizarEstado: true);
  }

  Future<void> _cerrarPantalla({required bool actualizarEstado}) async {
    if (_cerrando) return;
    _cerrando = true;

    if (actualizarEstado && _llamadaRef != null) {
      try {
        await _llamadaRef!.update({
          'estado': 'finalizada',
          'duracionSegundos': _duracion.inSeconds,
        });
      } catch (_) {}
    }
    await _guardarRegistroEnChat();
    _liberarRecursos();
    if (mounted) Navigator.of(context).pop();
  }

  /// Deja un mensajito "Llamada de 2:15" en el chat (solo lo escribe el que llamó)
  Future<void> _guardarRegistroEnChat() async {
    if (!widget.esLlamador || _miUid.isEmpty || widget.otroUid.isEmpty) return;
    try {
      final chatId = _miUid.compareTo(widget.otroUid) > 0
          ? '${_miUid}_${widget.otroUid}'
          : '${widget.otroUid}_$_miUid';
      final chatRef = _db.collection('chats').doc(chatId);
      final texto = _conectada
          ? '${widget.esVideo ? 'Videollamada' : 'Llamada'} · ${_formatoDuracion(_duracion)}'
          : '${widget.esVideo ? 'Videollamada' : 'Llamada'} perdida';
      await chatRef.set({
        'usuarios': [_miUid, widget.otroUid],
        'esGrupo': false,
        'ultimoMensaje': '📞 $texto',
        'ultimoTimestamp': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      await chatRef.collection('mensajes').add({
        'remitenteId': _miUid,
        'receptorId': widget.otroUid,
        'texto': texto,
        'tipo': 'llamada',
        'mediaUrl': '',
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  void _liberarRecursos() {
    if (_liberado) return;
    _liberado = true;
    _timeout?.cancel();
    _reloj?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    try {
      for (final t in _localStream?.getTracks() ?? <MediaStreamTrack>[]) {
        t.stop();
      }
      _localStream?.dispose();
      _pc?.close();
      if (_renderersListos) {
        _localRenderer.srcObject = null;
        _remoteRenderer.srcObject = null;
      }
    } catch (_) {}
  }

  String _formatoDuracion(Duration d) {
    final m = d.inMinutes.toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  // ===================== UI =====================
  @override
  Widget build(BuildContext context) {
    final mostrarVideoRemoto = widget.esVideo && _conectada && _renderersListos;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _colgar();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF16161A),
        body: Stack(
          children: [
            // Video del otro (o fondo)
            Positioned.fill(
              child: mostrarVideoRemoto
                  ? RTCVideoView(_remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover)
                  : Container(decoration: const BoxDecoration(gradient: MingleColors.gradiente)),
            ),

            // En llamadas de voz el audio remoto también necesita un "reproductor"
            if (!widget.esVideo && _renderersListos)
              SizedBox(width: 1, height: 1, child: RTCVideoView(_remoteRenderer)),

            // Nombre y estado
            if (!mostrarVideoRemoto)
              Center(
                child: FutureBuilder<Usuario>(
                  future: UserCache.obtener(widget.otroUid),
                  builder: (context, snap) {
                    final otro = snap.data;
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MingleAvatar(foto: otro?.foto ?? '', nombre: widget.otroNombre, radius: 60),
                        const SizedBox(height: 20),
                        Text(
                          otro?.nombre ?? widget.otroNombre,
                          style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _conectada ? _formatoDuracion(_duracion) : _estado,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white70, fontSize: 16),
                        ),
                      ],
                    );
                  },
                ),
              ),

            if (mostrarVideoRemoto)
              Positioned(
                top: MediaQuery.of(context).padding.top + 16,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(20)),
                    child: Text(
                      '${widget.otroNombre} · ${_formatoDuracion(_duracion)}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),

            // Mi cámara (cuadradito)
            if (widget.esVideo && _renderersListos)
              Positioned(
                right: 16,
                top: MediaQuery.of(context).padding.top + 60,
                width: 110,
                height: 160,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    color: Colors.black,
                    child: _camara
                        ? RTCVideoView(
                            _localRenderer,
                            mirror: true,
                            objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                          )
                        : const Center(child: Icon(Icons.videocam_off, color: Colors.white54)),
                  ),
                ),
              ),

            // Botones
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.of(context).padding.bottom + 30,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _boton(
                    icono: _microfono ? Icons.mic : Icons.mic_off,
                    color: _microfono ? Colors.white24 : Colors.white,
                    colorIcono: _microfono ? Colors.white : Colors.black,
                    onTap: _toggleMicrofono,
                  ),
                  if (widget.esVideo)
                    _boton(
                      icono: _camara ? Icons.videocam : Icons.videocam_off,
                      color: _camara ? Colors.white24 : Colors.white,
                      colorIcono: _camara ? Colors.white : Colors.black,
                      onTap: _toggleCamara,
                    ),
                  if (widget.esVideo)
                    _boton(
                      icono: Icons.cameraswitch,
                      color: Colors.white24,
                      colorIcono: Colors.white,
                      onTap: _cambiarCamara,
                    ),
                  _boton(
                    icono: Icons.call_end,
                    color: Colors.redAccent,
                    colorIcono: Colors.white,
                    onTap: _colgar,
                    grande: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _boton({
    required IconData icono,
    required Color color,
    required Color colorIcono,
    required VoidCallback onTap,
    bool grande = false,
  }) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: grande ? 72 : 58,
        height: grande ? 72 : 58,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icono, color: colorIcono, size: grande ? 34 : 26),
      ),
    );
  }
}
