import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'mingle_utils.dart';
import 'olvide_contrasena_screen.dart';
import 'social_service.dart';
import 'telefono_login_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _estaCargando = false;
  bool _verPassword = false;
  static bool _googleInicializado = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _irAlInicio() {
    // El AuthGate (ruta '/') ya detectó la sesión: solo volvemos a él
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _iniciarSesion() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    if (email.isEmpty || password.isEmpty) {
      _mostrarError('Por favor, completá todos los campos.');
      return;
    }

    setState(() => _estaCargando = true);

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email, password: password);
      if (mounted) _irAlInicio();
    } on FirebaseAuthException catch (e) {
      String mensajeError = 'Ocurrió un error inesperado (${e.code}).';
      if (e.code == 'user-not-found' ||
          e.code == 'wrong-password' ||
          e.code == 'invalid-credential') {
        mensajeError = 'Correo o contraseña incorrectos.';
      } else if (e.code == 'invalid-email') {
        mensajeError = 'El formato del correo no es válido.';
      } else if (e.code == 'too-many-requests') {
        mensajeError = 'Demasiados intentos. Probá de nuevo en unos minutos.';
      } else if (e.code == 'network-request-failed') {
        mensajeError = 'Sin conexión a internet.';
      }
      _mostrarError(mensajeError);
    } catch (e) {
      _mostrarError('Error: $e');
    } finally {
      if (mounted) setState(() => _estaCargando = false);
    }
  }

  Future<void> _iniciarConGoogle() async {
    setState(() => _estaCargando = true);
    try {
      UserCredential cred;
      if (kIsWeb) {
        cred = await FirebaseAuth.instance.signInWithPopup(GoogleAuthProvider());
      } else {
        final googleSignIn = GoogleSignIn.instance;
        if (!_googleInicializado) {
          await googleSignIn.initialize();
          _googleInicializado = true;
        }
        final cuenta = await googleSignIn.authenticate();
        final idToken = cuenta.authentication.idToken;
        final credential = GoogleAuthProvider.credential(idToken: idToken);
        cred = await FirebaseAuth.instance.signInWithCredential(credential);
      }

      if (cred.user != null) {
        await SocialService.asegurarPerfil(cred.user!);
      }
      if (mounted) _irAlInicio();
    } catch (e) {
      final texto = e.toString().toLowerCase();
      if (texto.contains('cancel') || texto.contains('popup-closed')) return;
      _mostrarError('No se pudo iniciar con Google: $e');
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
              height: MediaQuery.of(context).size.height * 0.32,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [violetaMingle, rosaNeon],
                ),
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
                  Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(height: 20),
                        Container(
                          width: 60,
                          height: 60,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(Icons.all_inclusive, color: violetaMingle, size: 35),
                        ),
                        const SizedBox(height: 12),
                        const Text('Bienvenido de nuevo',
                            style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.bold)),
                        const Text('Ingresá a tu cuenta de Mingle',
                            style: TextStyle(color: Colors.white70, fontSize: 14)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 30),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('EMAIL',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: violetaMingle)),
                  const SizedBox(height: 6),
                  _buildTextField(_emailController, 'tu@email.com', Icons.email_outlined, false),
                  const SizedBox(height: 20),
                  const Text('CONTRASEÑA',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: violetaMingle)),
                  const SizedBox(height: 6),
                  _buildTextField(_passwordController, '••••••••', Icons.lock_outline, true),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const OlvideContrasenaScreen()),
                        );
                      },
                      child: const Text(
                        '¿Olvidaste tu contraseña?',
                        style: TextStyle(color: violetaMingle, fontWeight: FontWeight.w600, fontSize: 14),
                      ),
                    ),
                  ),
                  Container(
                    width: double.infinity,
                    height: 56,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [rosaNeon, violetaMingle]),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: ElevatedButton(
                      onPressed: _estaCargando ? null : _iniciarSesion,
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
                          : const Text('Iniciar sesión',
                              style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(height: 30),
                  const Row(
                    children: [
                      Expanded(child: Divider()),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 12),
                        child: Text('O continuá con', style: TextStyle(color: Colors.grey)),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: _buildSocialButton(
                          texto: 'Google',
                          icono: const Text('G',
                              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.red)),
                          onTap: _estaCargando ? null : _iniciarConGoogle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildSocialButton(
                          texto: 'Teléfono',
                          icono: const Icon(Icons.phone_android, color: violetaMingle),
                          onTap: _estaCargando
                              ? null
                              : () => Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const TelefonoLoginScreen()),
                                  ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text('¿No tenés cuenta? ', style: TextStyle(color: Colors.grey)),
                      GestureDetector(
                        onTap: () => Navigator.pushReplacementNamed(context, '/registro'),
                        child: const Text('Registrate',
                            style: TextStyle(color: rosaNeon, fontWeight: FontWeight.bold)),
                      ),
                    ],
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

  Widget _buildTextField(TextEditingController controller, String hint, IconData icon, bool esPassword) {
    return TextField(
      controller: controller,
      obscureText: esPassword && !_verPassword,
      keyboardType: esPassword ? TextInputType.visiblePassword : TextInputType.emailAddress,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: Colors.purple.shade300),
        suffixIcon: esPassword
            ? IconButton(
                icon: Icon(
                  _verPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: Colors.purple.shade300,
                ),
                onPressed: () => setState(() => _verPassword = !_verPassword),
              )
            : null,
        filled: true,
        fillColor: const Color(0xFFF1EAFA),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildSocialButton({required String texto, required Widget icono, VoidCallback? onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEFEFEF)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            icono,
            const SizedBox(width: 8),
            Text(texto, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
