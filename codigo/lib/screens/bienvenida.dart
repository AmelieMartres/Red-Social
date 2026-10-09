import 'package:flutter/material.dart';

class BienvenidaScreen extends StatelessWidget {
  const BienvenidaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const Color rosaNeon = Color(0xFFFF409F);
    const Color violetaMingle = Color(0xFF7B2CBF);

    return Scaffold(
      backgroundColor: const Color(0xFFF9F8FD),
      body: SingleChildScrollView(
        child: Column(
          children: [
            // Header degradado curvo
            Container(
              width: double.infinity,
              height: MediaQuery.of(context).size.height * 0.45,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [violetaMingle, rosaNeon],
                ),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(60),
                  bottomRight: Radius.circular(60),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 40),
                  // Contenedor de Logo Blanco simulación
                  Container(
                    width: 90,
                    height: 90,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.all_inclusive, size: 50, color: violetaMingle),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    "Mingle",
                    style: TextStyle(color: Colors.white, fontSize: 42, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    "Conectá con personas que importan",
                    style: TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 35),
            // Sección de textos de bienvenida
            const Text(
              "¡Bienvenido!",
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Color(0xFF221133)),
            ),
            const SizedBox(height: 8),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                "Tu comunidad te está esperando.\nEmpezá a conectar hoy.",
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: Colors.grey, height: 1.4),
              ),
            ),
            const SizedBox(height: 24),
            // Tags / Chips decorativos del mockup
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildChip("💬 Chateá"),
                const SizedBox(width: 8),
                _buildChip("🤝 Conectá"),
              ],
            ),
            const SizedBox(height: 8),
            _buildChip("☀️ Compartí"),
            const SizedBox(height: 40),
            // Botón Crear Cuenta
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [rosaNeon, violetaMingle]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: ElevatedButton(
                  onPressed: () => Navigator.pushNamed(context, '/registro'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.transparent,
                    shadowColor: Colors.transparent,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text("Crear cuenta", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Botón Iniciar Sesión (Outlined)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Container(
                width: double.infinity,
                height: 56,
                decoration: BoxDecoration(
                  border: Border.all(color: rosaNeon, width: 2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: OutlinedButton(
                  onPressed: () => Navigator.pushNamed(context, '/login'),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: const Text("Iniciar sesión", style: TextStyle(color: Color(0xFF7B2CBF), fontSize: 18, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildChip(String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF3E9FA),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(texto, style: const TextStyle(color: Color(0xFF7B2CBF), fontWeight: FontWeight.w500)),
    );
  }
}