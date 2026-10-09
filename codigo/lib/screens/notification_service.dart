import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// CORRECCIÓN IMPORTANTE: antes la notificación se mostraba en el celular del que
/// ENVIABA (el que daba like), no en el del que la recibía. Ahora:
///  1. enviarNotificacion() solo guarda el aviso en Firestore del destinatario.
///  2. El destinatario escucha su colección 'notificaciones' y muestra el aviso
///     en su celular apenas llega (iniciarParaUsuario).
///  3. Opcional: con la Cloud Function de /functions llegan push con la app cerrada.
class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  /// Se usa en web para mostrar los avisos como cartel dentro de la app
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// Poné true SOLO si desplegaste la Cloud Function (evita avisos duplicados)
  static const bool usarFcmServidor = false;

  static StreamSubscription? _suscripcion;
  static String? _uidActivo;

  static Future<void> init() async {
    if (kIsWeb) return;

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      ),
    );

    await _notificationsPlugin.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (NotificationResponse details) {},
    );

    final androidImplementation = _notificationsPlugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

    if (androidImplementation != null) {
      await androidImplementation.requestNotificationsPermission();
    }
  }

  static Future<void> mostrarNotificacionDispositivo({
    required String titulo,
    required String cuerpo,
  }) async {
    if (kIsWeb) {
      messengerKey.currentState?.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          content: Text('🔔 $titulo\n$cuerpo'),
        ),
      );
      return;
    }

    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'mingle_channel',
      'Mingle Notificaciones',
      channelDescription: 'Canal de notificaciones de la red social Mingle',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
    );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(presentSound: true),
    );

    final int notificationId = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    await _notificationsPlugin.show(
      id: notificationId,
      title: titulo,
      body: cuerpo,
      notificationDetails: notificationDetails,
    );
  }

  /// Llamar cuando el usuario entra a la app
  static Future<void> iniciarParaUsuario(String uid) async {
    if (_uidActivo == uid && _suscripcion != null) return;
    await detener();
    _uidActivo = uid;

    // Token para push con la app cerrada (solo celular)
    if (!kIsWeb) {
      try {
        final messaging = FirebaseMessaging.instance;
        await messaging.requestPermission();
        final token = await messaging.getToken();
        if (token != null) {
          await FirebaseFirestore.instance.collection('users').doc(uid).update({
            'fcmTokens': FieldValue.arrayUnion([token]),
          });
        }
      } catch (e) {
        debugPrint('No se pudo registrar el token de push: $e');
      }
    }

    bool primeraCarga = true;
    _suscripcion = FirebaseFirestore.instance
        .collection('users')
        .doc(uid)
        .collection('notificaciones')
        .where('leido', isEqualTo: false)
        .snapshots()
        .listen((snap) {
      // La primera vez vienen las viejas: no las mostramos como alerta
      if (primeraCarga) {
        primeraCarga = false;
        return;
      }
      if (usarFcmServidor &&
          !kIsWeb &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return; // con la app en segundo plano ya avisa la Cloud Function
      }
      for (final cambio in snap.docChanges) {
        if (cambio.type != DocumentChangeType.added) continue;
        final data = cambio.doc.data();
        if (data == null) continue;
        mostrarNotificacionDispositivo(
          titulo: (data['titulo'] ?? 'Mingle').toString(),
          cuerpo: (data['mensaje'] ?? '').toString(),
        );
      }
    }, onError: (e) => debugPrint('Error escuchando notificaciones: $e'));
  }

  static Future<void> detener() async {
    await _suscripcion?.cancel();
    _suscripcion = null;
    _uidActivo = null;
  }

  /// Guarda el aviso en la bandeja del destinatario
  static Future<void> enviarNotificacion({
    required String usuarioDestinoId,
    required String titulo,
    required String mensaje,
    required String tipo,
    String? referenciaId,
  }) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null || usuarioDestinoId.isEmpty || currentUser.uid == usuarioDestinoId) {
      return;
    }

    try {
      await FirebaseFirestore.instance
          .collection('users')
          .doc(usuarioDestinoId)
          .collection('notificaciones')
          .add({
        'titulo': titulo,
        'mensaje': mensaje,
        'tipo': tipo,
        'leido': false,
        'emisorId': currentUser.uid,
        'referenciaId': referenciaId,
        'fecha': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Error al enviar notificación: $e');
    }
  }
}
