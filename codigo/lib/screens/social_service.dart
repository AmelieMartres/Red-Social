import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'mingle_utils.dart';
import 'notification_service.dart';

/// Toda la lógica de conexiones, privacidad y seguridad en un solo lugar.
class SocialService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static String get miUid => FirebaseAuth.instance.currentUser?.uid ?? '';

  static DocumentReference<Map<String, dynamic>> _user(String uid) =>
      _db.collection('users').doc(uid);

  static final RegExp regexUsuario = RegExp(r'^[a-z0-9_.]{3,20}$');

  // ===================================================================
  //  PERFIL
  // ===================================================================

  /// Crea el perfil reservando el @usuario (colección 'usernames' => único)
  static Future<void> crearPerfil({
    required String uid,
    required String nombre,
    required String usuario,
    String email = '',
    String telefono = '',
    String fotoUrl = '',
  }) async {
    final usernameRef = _db.collection('usernames').doc(usuario);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(usernameRef);
      if (snap.exists && snap.data()?['uid'] != uid) {
        throw Exception('usuario-en-uso');
      }
      tx.set(usernameRef, {'uid': uid});
      tx.set(_user(uid), {
        'nombreCompleto': nombre,
        'usuario': usuario,
        'email': email,
        'telefono': telefono,
        'fotoUrl': fotoUrl,
        'biografia': '',
        'esPrivado': false,
        'seguidores': [],
        'siguiendo': [],
        'bloqueados': [],
        'solicitudes': [],
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  /// Para login con Google o teléfono: si es la primera vez, crea el perfil
  static Future<void> asegurarPerfil(User user) async {
    final doc = await _user(user.uid).get();
    if (doc.exists && (doc.data()?['usuario'] ?? '').toString().isNotEmpty) return;

    String base = (user.displayName ?? user.email?.split('@').first ?? 'usuario')
        .toLowerCase()
        .replaceAll(' ', '_')
        .replaceAll(RegExp(r'[^a-z0-9_.]'), '');
    if (base.length < 3) base = 'usuario$base';
    if (base.length > 14) base = base.substring(0, 14);

    final nombre = (user.displayName ?? '').trim().isNotEmpty
        ? user.displayName!.trim()
        : (user.phoneNumber ?? 'Usuario Mingle');

    String candidato = base;
    for (int intento = 0; intento < 6; intento++) {
      try {
        await crearPerfil(
          uid: user.uid,
          nombre: nombre,
          usuario: candidato,
          email: user.email ?? '',
          telefono: user.phoneNumber ?? '',
          fotoUrl: user.photoURL ?? '',
        );
        return;
      } catch (_) {
        candidato = '$base${DateTime.now().millisecondsSinceEpoch % 10000}';
      }
    }
  }

  /// Cambia el @usuario manteniéndolo único
  static Future<void> cambiarUsuario(String uid, String viejo, String nuevo) async {
    if (viejo == nuevo) return;
    if (!regexUsuario.hasMatch(nuevo)) {
      throw Exception('El usuario debe tener 3 a 20 caracteres: letras minúsculas, números, _ o .');
    }

    // Usuarios viejos que todavía no están en 'usernames'
    final q = await _db.collection('users').where('usuario', isEqualTo: nuevo).limit(1).get();
    if (q.docs.any((d) => d.id != uid)) {
      throw Exception('Ese nombre de usuario ya está en uso.');
    }

    final nuevoRef = _db.collection('usernames').doc(nuevo);
    final viejoRef = viejo.isEmpty ? null : _db.collection('usernames').doc(viejo);

    await _db.runTransaction((tx) async {
      final nuevoSnap = await tx.get(nuevoRef);
      final viejoSnap = viejoRef == null ? null : await tx.get(viejoRef);

      if (nuevoSnap.exists && nuevoSnap.data()?['uid'] != uid) {
        throw Exception('Ese nombre de usuario ya está en uso.');
      }
      tx.set(nuevoRef, {'uid': uid});
      if (viejoSnap != null && viejoSnap.exists && viejoSnap.data()?['uid'] == uid) {
        tx.delete(viejoRef!);
      }
      tx.update(_user(uid), {'usuario': nuevo});
    });
  }

  // ===================================================================
  //  CONEXIONES (seguir / solicitudes de amistad)
  // ===================================================================

  /// Devuelve 'siguiendo' o 'solicitado' (si la cuenta es privada)
  static Future<String> seguir(String otroUid) async {
    final yo = miUid;
    if (yo.isEmpty || yo == otroUid) return '';
    final otro = Usuario.fromMap(otroUid, (await _user(otroUid).get()).data());
    final miPerfil = await UserCache.obtener(yo);

    if (otro.esPrivado) {
      await _user(otroUid).update({
        'solicitudes': FieldValue.arrayUnion([yo]),
      });
      await NotificationService.enviarNotificacion(
        usuarioDestinoId: otroUid,
        titulo: 'Nueva solicitud 🤝',
        mensaje: '@${miPerfil.usuario} quiere seguirte.',
        tipo: 'solicitud',
      );
      return 'solicitado';
    }

    final batch = _db.batch();
    batch.update(_user(yo), {'siguiendo': FieldValue.arrayUnion([otroUid])});
    batch.update(_user(otroUid), {'seguidores': FieldValue.arrayUnion([yo])});
    await batch.commit();

    await NotificationService.enviarNotificacion(
      usuarioDestinoId: otroUid,
      titulo: 'Nuevo seguidor 💜',
      mensaje: '@${miPerfil.usuario} empezó a seguirte.',
      tipo: 'seguidor',
    );
    return 'siguiendo';
  }

  static Future<void> dejarDeSeguir(String otroUid) async {
    final yo = miUid;
    final batch = _db.batch();
    batch.update(_user(yo), {'siguiendo': FieldValue.arrayRemove([otroUid]), 'seguidos': FieldValue.arrayRemove([otroUid])});
    batch.update(_user(otroUid), {
      'seguidores': FieldValue.arrayRemove([yo]),
      'solicitudes': FieldValue.arrayRemove([yo]),
    });
    await batch.commit();
  }

  static Future<void> cancelarSolicitud(String otroUid) async {
    await _user(otroUid).update({'solicitudes': FieldValue.arrayRemove([miUid])});
  }

  static Future<void> aceptarSolicitud(String solicitanteUid) async {
    final yo = miUid;
    final batch = _db.batch();
    batch.update(_user(yo), {
      'solicitudes': FieldValue.arrayRemove([solicitanteUid]),
      'seguidores': FieldValue.arrayUnion([solicitanteUid]),
    });
    batch.update(_user(solicitanteUid), {'siguiendo': FieldValue.arrayUnion([yo])});
    await batch.commit();

    final miPerfil = await UserCache.obtener(yo);
    await NotificationService.enviarNotificacion(
      usuarioDestinoId: solicitanteUid,
      titulo: 'Solicitud aceptada ✅',
      mensaje: '@${miPerfil.usuario} aceptó tu solicitud.',
      tipo: 'solicitud_aceptada',
    );
  }

  static Future<void> rechazarSolicitud(String solicitanteUid) async {
    await _user(miUid).update({'solicitudes': FieldValue.arrayRemove([solicitanteUid])});
  }

  // ===================================================================
  //  PRIVACIDAD Y SEGURIDAD
  // ===================================================================

  static Future<void> bloquear(String otroUid) async {
    final yo = miUid;
    final batch = _db.batch();
    batch.update(_user(yo), {
      'bloqueados': FieldValue.arrayUnion([otroUid]),
      'siguiendo': FieldValue.arrayRemove([otroUid]),
      'seguidores': FieldValue.arrayRemove([otroUid]),
      'solicitudes': FieldValue.arrayRemove([otroUid]),
    });
    batch.update(_user(otroUid), {
      'siguiendo': FieldValue.arrayRemove([yo]),
      'seguidores': FieldValue.arrayRemove([yo]),
      'solicitudes': FieldValue.arrayRemove([yo]),
    });
    await batch.commit();
  }

  static Future<void> desbloquear(String otroUid) async {
    await _user(miUid).update({'bloqueados': FieldValue.arrayRemove([otroUid])});
  }

  static Future<void> cambiarPrivacidad(bool privada) async {
    final yo = miUid;
    if (!privada) {
      // Al pasar a pública se aceptan las solicitudes pendientes
      final datos = Usuario.fromMap(yo, (await _user(yo).get()).data());
      for (final s in datos.solicitudes) {
        await aceptarSolicitud(s);
      }
    }
    await _user(yo).update({'esPrivado': privada});
    UserCache.invalidar(yo);
  }

  static Future<void> reportar({
    required String tipo,
    required String objetivoId,
    required String motivo,
  }) async {
    await _db.collection('reportes').add({
      'tipo': tipo, // post | comentario | usuario | historia | grupo
      'objetivoId': objetivoId,
      'motivo': motivo,
      'reportadoPor': miUid,
      'estado': 'pendiente',
      'fecha': FieldValue.serverTimestamp(),
    });
  }

  /// Muestra el diálogo con motivos y guarda el reporte
  static Future<void> mostrarDialogoReporte(
    BuildContext context, {
    required String tipo,
    required String objetivoId,
  }) async {
    const motivos = [
      'Spam',
      'Contenido inapropiado o sexual',
      'Acoso o bullying',
      'Discurso de odio',
      'Violencia',
      'Información falsa',
      'Cuenta falsa / suplantación',
      'Otro',
    ];

    final motivo = await showModalBottomSheet<String>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('¿Por qué lo reportás?',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              ),
              ...motivos.map((m) => ListTile(
                    leading: const Icon(Icons.flag_outlined, color: Colors.redAccent),
                    title: Text(m),
                    onTap: () => Navigator.pop(ctx, m),
                  )),
            ],
          ),
        ),
      ),
    );

    if (motivo == null) return;
    try {
      await reportar(tipo: tipo, objetivoId: objetivoId, motivo: motivo);
      if (context.mounted) {
        mostrarMensaje(context, 'Gracias. Revisaremos el reporte.');
      }
    } catch (e) {
      if (context.mounted) mostrarMensaje(context, 'No se pudo enviar el reporte: $e', error: true);
    }
  }

  // ===================================================================
  //  MENCIONES
  // ===================================================================
  static Future<void> notificarMenciones({
    required String texto,
    required String titulo,
    required String mensaje,
    String? referenciaId,
  }) async {
    for (final usuario in extraerMenciones(texto)) {
      try {
        final q = await _db.collection('users').where('usuario', isEqualTo: usuario).limit(1).get();
        if (q.docs.isEmpty) continue;
        await NotificationService.enviarNotificacion(
          usuarioDestinoId: q.docs.first.id,
          titulo: titulo,
          mensaje: mensaje,
          tipo: 'mencion',
          referenciaId: referenciaId,
        );
      } catch (_) {}
    }
  }
}
