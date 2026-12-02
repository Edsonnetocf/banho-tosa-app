import 'package:flutter/material.dart';

class InformacaoPet extends StatelessWidget {
  final String titulo;
  final String texto;

  const InformacaoPet({super.key, required this.titulo, required this.texto});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Text(texto, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );
}
