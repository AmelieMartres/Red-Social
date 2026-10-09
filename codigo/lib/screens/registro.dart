import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'mingle_utils.dart';
import 'social_service.dart';

class RegistroScreen extends StatefulWidget {
  const RegistroScreen({super.key});

  @override
  State<RegistroScreen> createState() => _RegistroScreenState();
}

class _RegistroScreenState extends State<RegistroScreen> {
  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _usuarioController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _estaCargando = false;

  @override
  void dispose() {
    _nombreController.dispose();
    _usuarioController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _registrarUsuario() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final nombre = _nombreController.text.trim();
    final usuario = _usuarioController.text.trim().toLowerCase().replaceAll('@', '');

    if (email.isEmpty || password.isEmpty || nombre.isEmpty || usuario.isEmpty) {
      _mostrarError('Por favor, completá todos los campos.');
      return;
    }
    if (!SocialService.regexUsuario.hasMatch(usuario)) {
      _mostrarError('El usuario debe tener 3 a 20 caracteres: letras minúsculas, números, _ o .');
      return;
    }
    if (password.length < 6) {
      _mostrarError('La contraseña debe tener al menos 6 caracteres.');
      return;
    }

    setState(() => _estaCargando = true);
    UserCredential? userCredential;

    try {
      // 1. ¿El @usuario ya está reservado? (la colección 'usernames' se puede leer sin sesión)
      final reservado =
          await FirebaseFirestore.instance.collection('usernames').doc(usuario).get();
      if (reservado.exists) {
        _mostrarError('El nombre de usuario ya está en uso. Probá con otro.');
        return;
      }

      // 2. Crear la cuenta en Firebase Auth
      userCredential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = userCredential.user!.uid;

      // 3. Control extra para usuarios viejos (antes de existir 'usernames')
      final viejos = await FirebaseFirestore.instance
          .collection('users')
          .where('usuario', isEqualTo: usuario)
          .limit(1)
          .get();
      if (viejos.docs.any((d) => d.id != uid)) {
        await userCredential.user!.delete();
        _mostrarError('El nombre de usuario ya está en uso. Probá con otro.');
        return;
      }

      // 4. Guardar perfil y reservar el @usuario
      await SocialService.crearPerfil(uid: uid, nombre: nombre, usuario: usuario, email: email);
      await userCredential.user!.updateDisplayName(nombre);

      // 5. Volver al AuthGate, que ya muestra la app
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on FirebaseAuthException catch (e) {
      String mensajeError = 'Ocurrió un error al registrarse (${e.code}).';
      if (e.code == 'email-already-in-use') {
        mensajeError = 'Este correo ya está registrado en otra cuenta.';
      } else if (e.code == 'invalid-email') {
        mensajeError = 'El formato del correo electrónico no es válido.';
      } else if (e.code == 'weak-password') {
        mensajeError = 'La contraseña es muy débil.';
      }
      _mostrarError(mensajeError);
    } catch (e) {
      // Si falló guardar el perfil, borramos la cuenta para no dejarla "a medias"
      try {
        await userCredential?.user?.delete();
      } catch (_) {}
      if (e.toString().contains('usuario-en-uso')) {
        _mostrarError('El nombre de usuario ya está en uso. Probá con otro.');
      } else {
        _mostrarError('Error inesperado: $e');
      }
    } finally {
      if (mounted) setState(() => _estaCargando = false);
    }
  }

  void _mostrarError(String mensaje) {
    if (!mounted) return;
    mostrarMensaje(context, mensaje, error: true);
  }

  @override
  Widget build(BuildContext context) {
    const Color rosaNeon = MingleColors.rosaNeon;
    const Color violetaMingle = MingleColors.violeta;

    return Scaffold(
      backgroundColor: const Color(0xFFF9F8FD),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              height: MediaQuery.of(context).size.height * 0.22,
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [violetaMingle, rosaNeon]),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(50),
                  bottomRight: Radius.circular(50),
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 40,
                    left: 16,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => Navigator.maybePop(context),
                    ),
                  ),
                  const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(height: 10),
                        Text('Creá tu cuenta',
                            style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                        Text('Unite a la comunidad Mingle',
                            style: TextStyle(color: Colors.white70, fontSize: 14)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildFormLabel('NOMBRE COMPLETO'),
                  _buildTextField('Tu nombre', Icons.person_outline, false, _nombreController),
                  const SizedBox(height: 14),
                  _buildFormLabel('USUARIO'),
                  _buildTextField('tu_usuario', Icons.alternate_email, false, _usuarioController),
                  const SizedBox(height: 14),
                  _buildFormLabel('EMAIL'),
                  _buildTextField('tu@email.com', Icons.email_outlined, false, _emailController),
                  const SizedBox(height: 14),
                  _buildFormLabel('CONTRASEÑA'),
                  _buildTextField('••••••••', Icons.lock_outline, true, _passwordController),
                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [rosaNeon, violetaMingle]),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ElevatedButton(
                      onPressed: _estaCargando ? null : _registrarUsuario,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.transparent,
                        shadowColor: Colors.transparent,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: _estaCargando
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : const Text('Crear mi cuenta',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: GestureDetector(
                      onTap: () => Navigator.pushReplacementNamed(context, '/login'),
                      child: const Text.rich(
                        TextSpan(
                          text: '¿Ya tenés cuenta? ',
                          style: TextStyle(color: Colors.grey),
                          children: [
                            TextSpan(
                              text: 'Iniciá sesión',
                              style: TextStyle(color: rosaNeon, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 30),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: MingleColors.violeta)),
    );
  }

  Widget _buildTextField(String hint, IconData icon, bool esPassword, TextEditingController controller) {
    return TextField(
      controller: controller,
      obscureText: esPassword,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.purple.shade300, size: 20),
        filled: true,
        fillColor: const Color(0xFFF1EAFA),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    );
  }
}
