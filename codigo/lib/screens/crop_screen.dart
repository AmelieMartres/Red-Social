import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:crop_your_image/crop_your_image.dart';

class CropImageScreen extends StatefulWidget {
  final Uint8List imageBytes;

  const CropImageScreen({super.key, required this.imageBytes});

  @override
  State<CropImageScreen> createState() => _CropImageScreenState();
}

class _CropImageScreenState extends State<CropImageScreen> {
  final _cropController = CropController();
  bool _recortando = false;

  final Color violetaMingle = const Color(0xFF7B2CBF);
  final Color rosaNeon = const Color(0xFFFF409F);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text("Ajustar imagen", style: TextStyle(color: Colors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: _recortando
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.check, color: Colors.white, size: 28),
            onPressed: _recortando
                ? null
                : () {
                    setState(() => _recortando = true);
                    _cropController.crop(); // Dispara el recorte
                  },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Crop(
              image: widget.imageBytes,
              controller: _cropController,
              onCropped: (croppedData) {
                switch (croppedData) {
                  case CropSuccess(:final croppedImage):
                    Navigator.pop(context, croppedImage); // Devuelve la foto recortada
                  case CropFailure():
                    setState(() => _recortando = false);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Error al recortar la imagen')),
                    );
                }
              },
              aspectRatio: 1 / 1, // Cuadrado estilo Instagram (podés usar 4/5 si preferís vertical)
              withCircleUi: false,
              baseColor: Colors.black,
              maskColor: Colors.black.withOpacity(0.6),
              radius: 0,
              cornerDotBuilder: (size, edgeAlignment) => const SizedBox.shrink(),
              interactive: true, // Permite arrastrar y hacer zoom con los dedos / mouse
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16),
            color: Colors.black,
            child: const Text(
              "Arrastrá y pellizcá para encuadrar la foto",
              style: TextStyle(color: Colors.white70, fontSize: 13),
            ),
          )
        ],
      ),
    );
  }
}