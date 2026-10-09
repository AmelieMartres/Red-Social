import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'crear_post_screen.dart' show CropImageScreen;
import 'media_service.dart';
import 'mingle_utils.dart';
import 'social_service.dart';

class EditarPerfilScreen extends StatefulWidget {
  final String? uidUsuario;
  const EditarPerfilScreen({super.key, this.uidUsuario});

  @override
  State<EditarPerfilScreen> createState() => _EditarPerfilScreenState();
}

class _EditarPerfilScreenState extends State<EditarPerfilScreen> {
  final _nombre = TextEditingController();
  final _usuario = TextEditingController();
  final _bio = TextEditingController();
  final _instagram = TextEditingController();
  final _tiktok = TextEditingController();
  final _pinterest = TextEditingController();
  final _x = TextEditingController();
  final _facebook = TextEditingController();
  final _otros = TextEditingController();

  bool _cargando = true;
  bool _guardando = false;
  bool _esPrivado = false;
  String _fotoActual = '';
  String _usuarioOriginal = '';
  Uint8List? _fotoNueva;

  String get _uid => widget.uidUsuario?.isNotEmpty == true
      ? widget.uidUsuario!
      : (FirebaseAuth.instance.currentUser?.uid ?? '');

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [_nombre, _usuario, _bio, _instagram, _tiktok, _pinterest, _x, _facebook, _otros]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(_uid).get();
      final d = doc.data() ?? {};
      final u = Usuario.fromMap(_uid, d);
      _nombre.text = u.nombre == 'Usuario Mingle' ? '' : u.nombre;
      _usuario.text = u.usuario == 'sin_usuario' ? '' : u.usuario;
      _usuarioOriginal = (d['usuario'] ?? '').toString();
      _bio.text = u.biografia;
      _instagram.text = (d['instagram'] ?? '').toString();
      _tiktok.text = (d['tiktok'] ?? '').toString();
      _pinterest.text = (d['pinterest'] ?? '').toString();
      _x.text = (d['x'] ?? '').toString();
      _facebook.text = (d['facebook'] ?? '').toString();
      _otros.text = (d['otros_links'] ?? '').toString();
      _fotoActual = u.foto;
      _esPrivado = u.esPrivado;
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo cargar tu perfil: $e', error: true);
    }
    if (mounted) setState(() => _cargando = false);
  }

  Future<void> _elegirFoto() async {
    try {
      final archivo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 90,
      );
      if (archivo == null) return;
      final bytes = await archivo.readAsBytes();
      if (!mounted) return;
      final recortada = await Navigator.push<Uint8List>(
        context,
        MaterialPageRoute(builder: (_) => CropImageScreen(imageBytes: bytes, circular: true)),
      );
      if (recortada != null) setState(() => _fotoNueva = recortada);
    } catch (e) {
      if (mounted) mostrarMensaje(context, 'No se pudo abrir la foto: $e', error: true);
    }
  }

  Future<void> _guardar() async {
    final nombre = _nombre.text.trim();
    final usuario = _usuario.text.trim().toLowerCase().replaceAll('@', '');

    if (nombre.isEmpty) {
      mostrarMensaje(context, 'El nombre no puede estar vacío.', error: true);
      return;
    }
    if (!SocialService.regexUsuario.hasMatch(usuario)) {
      mostrarMensaje(context, 'Usuario inválido: 3 a 20 caracteres (a-z, 0-9, _ y .)', error: true);
      return;
    }

    setState(() => _guardando = true);
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(_uid);

      // 1. @usuario (único)
      if (usuario != _usuarioOriginal) {
        await SocialService.cambiarUsuario(_uid, _usuarioOriginal, usuario);
        _usuarioOriginal = usuario;
      }

      // 2. Foto
      String fotoUrl = _fotoActual;
      if (_fotoNueva != null) {
        fotoUrl = await MediaService.subirImagen(_fotoNueva!, maxLado: 400, calidad: 75);
      }

      // 3. Resto de los datos
      await ref.set({
        'nombreCompleto': nombre,
        'biografia': _bio.text.trim(),
        'fotoUrl': fotoUrl,
        'instagram': _instagram.text.trim(),
        'tiktok': _tiktok.text.trim(),
        'pinterest': _pinterest.text.trim(),
        'x': _x.text.trim(),
        'facebook': _facebook.text.trim(),
        'otros_links': _otros.text.trim(),
      }, SetOptions(merge: true));

      // 4. Privacidad (si pasa a pública acepta las solicitudes pendientes)
      final privadoAntes = Usuario.fromMap(_uid, (await ref.get()).data()).esPrivado;
      if (privadoAntes != _esPrivado) {
        await SocialService.cambiarPrivacidad(_esPrivado);
      }

      await FirebaseAuth.instance.currentUser?.updateDisplayName(nombre);
      UserCache.invalidar(_uid);

      if (mounted) {
        mostrarMensaje(context, 'Perfil actualizado ✅');
        Navigator.pop(context, true);
      }
    } catch (e) {
      final texto = e.toString().replaceFirst('Exception: ', '');
      if (mounted) mostrarMensaje(context, texto, error: true);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ImageProvider? fotoProvider =
        _fotoNueva != null ? MemoryImage(_fotoNueva!) : imagenProvider(_fotoActual);

    return Scaffold(
      appBar: mingleAppBar(
        'Editar perfil',
        actions: [
          TextButton(
            onPressed: _guardando || _cargando ? null : _guardar,
            child: _guardando
                ? const SizedBox(
                    width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Text('Guardar', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Center(
                  child: GestureDetector(
                    onTap: _elegirFoto,
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 55,
                          backgroundColor: MingleColors.violeta,
                          backgroundImage: fotoProvider,
                          child: fotoProvider == null
                              ? Text(iniciales(_nombre.text),
                                  style: const TextStyle(fontSize: 32, color: Colors.white))
                              : null,
                        ),
                        Positioned(
                          bottom: 0,
                          right: 0,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: const BoxDecoration(color: MingleColors.rosaNeon, shape: BoxShape.circle),
                            child: const Icon(Icons.camera_alt, color: Colors.white, size: 18),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: TextButton(onPressed: _elegirFoto, child: const Text('Cambiar foto de perfil')),
                ),
                const SizedBox(height: 10),
                _seccion('DATOS'),
                _campo(_nombre, 'Nombre completo', Icons.person_outline),
                _campo(_usuario, 'Usuario', Icons.alternate_email),
                _campo(_bio, 'Biografía', Icons.notes, maxLineas: 3, maxLargo: 150),
                const SizedBox(height: 10),
                _seccion('PRIVACIDAD'),
                SwitchListTile(
                  value: _esPrivado,
                  onChanged: (v) => setState(() => _esPrivado = v),
                  title: const Text('Cuenta privada'),
                  subtitle: const Text('Solo tus seguidores aprobados ven tus publicaciones e historias.'),
                  secondary: const Icon(Icons.lock_outline),
                  activeColor: MingleColors.violeta,
                ),
                const SizedBox(height: 10),
                _seccion('REDES Y ENLACES'),
                _campo(_instagram, 'Instagram (@usuario o link)', Icons.camera_alt_outlined),
                _campo(_tiktok, 'TikTok', Icons.music_note_outlined),
                _campo(_pinterest, 'Pinterest', Icons.push_pin_outlined),
                _campo(_x, 'X (Twitter)', Icons.alternate_email),
                _campo(_facebook, 'Facebook', Icons.facebook_outlined),
                _campo(_otros, 'Otro enlace', Icons.link),
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _guardando ? null : _guardar,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: MingleColors.violeta,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _guardando
                        ? const CircularProgressIndicator(color: Colors.white)
                        : const Text('Guardar cambios', style: TextStyle(fontSize: 16)),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _seccion(String texto) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(texto,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: MingleColors.violeta)),
      );

  Widget _campo(TextEditingController c, String label, IconData icono, {int maxLineas = 1, int? maxLargo}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        maxLines: maxLineas,
        maxLength: maxLargo,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icono, color: Colors.purple.shade300),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}
