import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'mingle_utils.dart';

class OlvideContrasenaScreen extends StatefulWidget {
  const OlvideContrasenaScreen({super.key});

  @override
  State<OlvideContrasenaScreen> createState() => _OlvideContrasenaScreenState();
}

class _OlvideContrasenaScreenState extends State<OlvideContrasenaScreen> {
  final TextEditingController _emailController = TextEditingController();
  bool _enviando = false;
  bool _enviado = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      mostrarMensaje(context, 'Ingresá tu correo.', error: true);
      return;
    }
    setState(() => _enviando = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) setState(() => _enviado = true);
    } on FirebaseAuthException catch (e) {
      String msg = 'No se pudo enviar el correo (${e.code}).';
      if (e.code == 'invalid-email') msg = 'El formato del correo no es válido.';
      if (e.code == 'user-not-found') msg = 'No hay ninguna cuenta con ese correo.';
      if (mounted) mostrarMensaje(context, msg, error: true);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: mingleAppBar('Recuperar contraseña'),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: _enviado
            ? Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.mark_email_read_outlined, size: 80, color: MingleColors.violeta),
                  const SizedBox(height: 16),
                  const Text(
                    'Te enviamos un correo para restablecer tu contraseña.\nRevisá también la carpeta de spam.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Volver al inicio de sesión'),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Escribí el correo de tu cuenta y te mandamos un enlace para crear una contraseña nueva.',
                    style: TextStyle(fontSize: 15),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      hintText: 'tu@email.com',
                      prefixIcon: const Icon(Icons.email_outlined),
                      filled: true,
                      fillColor: const Color(0xFFF1EAFA),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: _enviando ? null : _enviar,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: MingleColors.violeta,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      child: _enviando
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Text('Enviar enlace', style: TextStyle(fontSize: 16)),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
