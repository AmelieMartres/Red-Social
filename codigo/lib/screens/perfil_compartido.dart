import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'editar_perfil.dart';

void main() {
  runApp(const MingleApp());
}

class MingleApp extends StatelessWidget {
  const MingleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mingle',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0C0C0F),
      ),
      home: const MingleProfileScreen(),
    );
  }
}

class MingleLink {
  final String id;
  final String titulo;
  final String url;

  const MingleLink({required this.id, required this.titulo, required this.url});
}

class MingleProfileScreen extends StatefulWidget {
  const MingleProfileScreen({super.key});

  @override
  State<MingleProfileScreen> createState() => _MingleProfileScreenState();
}

class _MingleProfileScreenState extends State<MingleProfileScreen> {
  final String usuario = "Julieta";
  final String biografia = "Estoy usando Mingle!. Navegá por mis links abajo ✨";

  final List<MingleLink> listaEnlaces = const [
    MingleLink(id: "1", titulo: "Mi Instagram 📸", url: "https://instagram.com"),
    MingleLink(id: "2", titulo: "Mi Playlist de Spotify 🎵", url: "https://spotify.com"),
    MingleLink(id: "3", titulo: "Mi Pinterest ✨", url: "https://pinterest.com"),
    MingleLink(id: "4", titulo: "Mi TikTok 📱", url: "https://tiktok.com"),
    MingleLink(id: "5", titulo: "Mi X (Twitter) 💬", url: "https://x.com"),
  ];

  @override
  Widget build(BuildContext context) {
    const Color rosaNeon = Color(0xFFFF409F);
    const Color violetaMingle = Color(0xFF7B2CBF);
    const Color colorTarjeta = Color(0xFF16161A);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),
              // Botón de Editar Perfil arriba a la derecha
              Align(
                alignment: Alignment.centerRight,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final uidActual = FirebaseAuth.instance.currentUser?.uid ?? '';
                    if (uidActual.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Error: Usuario no identificado')),
                      );
                      return;
                    }

                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => EditarPerfilScreen(uidUsuario: uidActual),
                      ),
                    );
                    setState(() {}); // Refresca la pantalla al volver
                  },
                  icon: const Icon(Icons.edit, size: 16),
                  label: const Text('Editar perfil'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: rosaNeon.withOpacity(0.2),
                    foregroundColor: Colors.white,
                    elevation: 0,
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: 110,
                height: 110,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [rosaNeon, violetaMingle],
                  ),
                ),
                alignment: Alignment.center,
                child: Text(
                  usuario.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                "@$usuario",
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                biografia,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF9E9EAF),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 40),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  "MIS ENLACES UNIFICADOS",
                  style: TextStyle(
                    color: rosaNeon,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: listaEnlaces.length,
                itemBuilder: (context, index) {
                  final enlace = listaEnlaces[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12.0),
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        color: colorTarjeta,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        enlace.titulo,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }
}