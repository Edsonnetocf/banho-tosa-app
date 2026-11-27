import 'package:flutter/material.dart';

import '../models/cliente.dart';

class ClienteCard extends StatelessWidget {
  final Cliente cliente;
  final VoidCallback onTap;
  final VoidCallback? onEditar;
  final VoidCallback? onExcluir;
  final VoidCallback? onAdicionarPet;

  const ClienteCard({
    super.key,
    required this.cliente,
    required this.onTap,
    this.onEditar,
    this.onExcluir,
    this.onAdicionarPet,
  });

  @override
  Widget build(BuildContext context) {
    final card = Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: ListTile(
        minVerticalPadding: 12,
        leading: const CircleAvatar(
          child: Icon(Icons.person),
        ),
        title: Text(cliente.nome),
        subtitle: Text(
          [
            if (cliente.telefone.isNotEmpty) cliente.telefone,
            '${cliente.pets.length} ${cliente.pets.length == 1 ? 'pet' : 'pets'}',
          ].join(' • '),
        ),
        trailing:
            onEditar == null && onExcluir == null && onAdicionarPet == null
            ? const Icon(Icons.chevron_right)
            : PopupMenuButton<String>(
                tooltip: 'Opções do cliente',
                onSelected: (opcao) {
                  if (opcao == 'adicionar_pet') {
                    onAdicionarPet?.call();
                  } else if (opcao == 'editar') {
                    onEditar?.call();
                  } else if (opcao == 'excluir') {
                    onExcluir?.call();
                  }
                },
                itemBuilder: (context) => [
                  if (onAdicionarPet != null)
                    const PopupMenuItem(
                      value: 'adicionar_pet',
                      child: Text('Adicionar pet'),
                    ),
                  if (onEditar != null)
                    const PopupMenuItem(
                      value: 'editar',
                      child: Text('Editar'),
                    ),
                  if (onExcluir != null)
                    const PopupMenuItem(
                      value: 'excluir',
                      child: Text('Excluir'),
                    ),
                ],
              ),
        onTap: onTap,
      ),
    );

    if (onEditar == null && onExcluir == null && onAdicionarPet == null) {
      return MergeSemantics(child: card);
    }

    return card;
  }
}
