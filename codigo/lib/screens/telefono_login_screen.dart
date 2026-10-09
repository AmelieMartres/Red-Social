import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'mingle_utils.dart';
import 'social_service.dart';

/// Inicio de sesión con teléfono.
/// En Firebase Console -> Authentication -> Sign-in method -> habilitá "Teléfono".
/// Para probar gratis agregá "números de teléfono de prueba" con un código fijo.
class TelefonoLoginScreen extends StatefulWidget {
  const TelefonoLoginScreen({super.key});

  @override
  State<TelefonoLoginScreen> createState() => _TelefonoLoginScreenState();
}

class _TelefonoLoginScreenState extends State<TelefonoLoginScreen> {
  final TextEditingController _telefonoController = TextEditingController(text: '+54 9 ');
  final TextEditingController _codigoController = TextEditingController();

  bool _cargando = false;
  bool _codigoEnviado = false;
  String? _verificationId; // celular
  ConfirmationResult? _confirmacionWeb; // web

  @override
  void dispose() {
    _telefonoController.dispose();
    _codigoController.dispose();
    super.dispose();
  }

  String get _telefonoLimpio => _telefonoController.text.replaceAll(RegExp(r'[^0-9+]'), '');

  Future<void> _enviarCodigo() async {
    final telefono = _telefonoLimpio;
    if (!telefono.startsWith('+') || telefono.length < 10) {
      mostrarMensaje(context, 'Escribí el número con código de país. Ej: +54 9 11 1234 5678', error: true);
      return;
    }
    setState(() => _cargando = true);

    try {
      if (kIsWeb) {
        _confirmacionWeb = await FirebaseAuth.instance.signInWithPhoneNumber(telefono);
        if (mounted) setState(() => _codigoEnviado = true);
      } else {
        await FirebaseAuth.instance.verifyPhoneNumber(
          phoneNumber: telefono,
          timeout: const Duration(seconds: 60),
          verificationCompleted: (PhoneAuthCredential credential) async {
            // Android a veces lee el SMS solo
            await _ingresarConCredencial(credential);
          },
          verificationFailed: (FirebaseAuthException e) {
            if (mounted) {
              setState(() => _cargando = false);
              mostrarMensaje(context, 'No se pudo verificar: ${e.message ?? e.code}', error: true);
            }
          },
          codeSent: (String verificationId, int? resendToken) {
            if (mounted) {
              setState(() {
                _verificationId = verificationId;
                _codigoEnviado = true;
                _cargando = false;
              });
            }
          },
          codeAutoRetrievalTimeout: (String verificationId) {
            _verificationId = verificationId;
          },
        );
        return; // el loading lo apagan los callbacks
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) mostrarMensaje(context, 'Error: ${e.message ?? e.code}', error: true);
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'Error: $e', error: true);
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _confirmarCodigo() async {
    final codigo = _codigoController.text.trim();
    if (codigo.length < 6) {
      mostrarMensaje(context, 'El código tiene 6 números.', error: true);
      return;
    }
    setState(() => _cargando = true);
    try {
      if (kIsWeb) {
        final cred = await _confirmacionWeb!.confirm(codigo);
        await _despuesDeIngresar(cred.user);
      } else {
        final credential = PhoneAuthProvider.credential(
          verificationId: _verificationId!,
          smsCode: codigo,
        );
        await _ingresarConCredencial(credential);
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        mostrarMensaje(
          context,
          e.code == 'invalid-verification-code' ? 'Código incorrecto.' : 'Error: ${e.message ?? e.code}',
          error: true,
        );
      }
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'Error: $e', error: true);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _ingresarConCredencial(PhoneAuthCredential credential) async {
    final cred = await FirebaseAuth.instance.signInWithCredential(credential);
    await _despuesDeIngresar(cred.user);
  }

  Future<void> _despuesDeIngresar(User? user) async {
    if (user == null) return;
    await SocialService.asegurarPerfil(user);
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: mingleAppBar('Ingresar con teléfono'),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.phone_iphone, size: 70, color: MingleColors.violeta),
            const SizedBox(height: 16),
            Text(
              _codigoEnviado
                  ? 'Escribí el código de 6 números que te llegó por SMS.'
                  : 'Te vamos a mandar un SMS con un código para entrar.',
              style: const TextStyle(fontSize: 16),
            ),
            const SizedBox(height: 20),
            if (!_codigoEnviado)
              TextField(
                controller: _telefonoController,
                keyboardType: TextInputType.phone,
                decoration: _decoracion('+54 9 11 1234 5678', Icons.phone),
              )
            else
              TextField(
                controller: _codigoController,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: _decoracion('123456', Icons.lock_clock),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _cargando ? null : (_codigoEnviado ? _confirmarCodigo : _enviarCodigo),
                style: ElevatedButton.styleFrom(
                  backgroundColor: MingleColors.violeta,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: _cargando
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(_codigoEnviado ? 'Confirmar código' : 'Enviar código',
                        style: const TextStyle(fontSize: 16)),
              ),
            ),
            if (_codigoEnviado)
              TextButton(
                onPressed: _cargando
                    ? null
                    : () => setState(() {
                          _codigoEnviado = false;
                          _codigoController.clear();
                        }),
                child: const Text('Cambiar número'),
              ),
          ],
        ),
      ),
    );
  }

  InputDecoration _decoracion(String hint, IconData icono) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: Icon(icono),
      filled: true,
      fillColor: const Color(0xFFF1EAFA),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    );
  }
}
