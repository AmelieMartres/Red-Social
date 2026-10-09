import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'mingle_utils.dart';
import 'notification_service.dart';
import 'perfil_usuario_screen.dart';
import 'social_service.dart';

class AjustesPrivacidadScreen extends StatelessWidget {
  const AjustesPrivacidadScreen({super.key});

  Future<void> _cerrarSesion(BuildContext context) async {
    await NotificationService.detener();
    UserCache.limpiar();
    await FirebaseAuth.instance.signOut();
    if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      appBar: mingleAppBar('Privacidad y seguridad'),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('users').doc(uid).snapshots(),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final yo = Usuario.fromMap(uid, snap.data!.data());

          return ListView(
            children: [
              const _Titulo('CUENTA'),
              SwitchListTile(
                value: yo.esPrivado,
                onChanged: (v) async {
                  try {
                    await SocialService.cambiarPrivacidad(v);
                  } catch (e) {
                    if (context.mounted) mostrarMensaje(context, 'Error: $e', error: true);
                  }
                },
                secondary: const Icon(Icons.lock_outline),
                title: const Text('Cuenta privada'),
                subtitle: Text(yo.esPrivado
                    ? 'Solo tus seguidores aprobados ven tu contenido.'
                    : 'Cualquiera puede ver tu perfil y publicaciones.'),
                activeColor: MingleColors.violeta,
              ),
              const Divider(),
              _Titulo('SOLICITUDES PENDIENTES (${yo.solicitudes.length})'),
              if (yo.solicitudes.isEmpty)
                const ListTile(title: Text('No tenés solicitudes.', style: TextStyle(color: Colors.grey)))
              else
                ...yo.solicitudes.map((solicitanteUid) => _FilaUsuario(
                      uid: solicitanteUid,
                      acciones: [
                        IconButton(
                          tooltip: 'Aceptar',
                          icon: const Icon(Icons.check_circle, color: Colors.green),
                          onPressed: () => SocialService.aceptarSolicitud(solicitanteUid),
                        ),
                        IconButton(
                          tooltip: 'Rechazar',
                          icon: const Icon(Icons.cancel, color: Colors.redAccent),
                          onPressed: () => SocialService.rechazarSolicitud(solicitanteUid),
                        ),
                      ],
                    )),
              const Divider(),
              _Titulo('USUARIOS BLOQUEADOS (${yo.bloqueados.length})'),
              if (yo.bloqueados.isEmpty)
                const ListTile(title: Text('No bloqueaste a nadie.', style: TextStyle(color: Colors.grey)))
              else
                ...yo.bloqueados.map((bloqueadoUid) => _FilaUsuario(
                      uid: bloqueadoUid,
                      acciones: [
                        TextButton(
                          onPressed: () => SocialService.desbloquear(bloqueadoUid),
                          child: const Text('Desbloquear'),
                        ),
                      ],
                    )),
              const Divider(),
              const _Titulo('SEGURIDAD'),
              ListTile(
                leading: const Icon(Icons.password),
                title: const Text('Cambiar contraseña'),
                subtitle: const Text('Te enviamos un correo para cambiarla'),
                onTap: () async {
                  final email = FirebaseAuth.instance.currentUser?.email;
                  if (email == null || email.isEmpty) {
                    mostrarMensaje(context, 'Tu cuenta no usa contraseña (Google o teléfono).');
                    return;
                  }
                  await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
                  if (context.mounted) mostrarMensaje(context, 'Te enviamos un correo a $email');
                },
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.redAccent),
                title: const Text('Cerrar sesión', style: TextStyle(color: Colors.redAccent)),
                onTap: () => _cerrarSesion(context),
              ),
              const SizedBox(height: 30),
            ],
          );
        },
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String texto;
  const _Titulo(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text(texto,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: MingleColors.violeta)),
      );
}

class _FilaUsuario extends StatelessWidget {
  final String uid;
  final List<Widget> acciones;
  const _FilaUsuario({required this.uid, required this.acciones});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Usuario>(
      future: UserCache.obtener(uid),
      builder: (context, snap) {
        final u = snap.data;
        return ListTile(
          leading: MingleAvatar(foto: u?.foto ?? '', nombre: u?.nombre ?? 'U'),
          title: Text(u?.nombre ?? 'Cargando...'),
          subtitle: u == null ? null : Text('@${u.usuario}'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PerfilUsuarioScreen(uidUsuario: uid)),
          ),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: acciones),
        );
      },
    );
  }
}
