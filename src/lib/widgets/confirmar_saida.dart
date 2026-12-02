import 'package:flutter/material.dart';

// Compartilha apenas a confirmação; cada formulário compara seus próprios dados.
class ConfirmarSaida extends StatefulWidget {
  final bool alterado;
  final bool ocupado;
  final Widget child;
  const ConfirmarSaida({
    super.key,
    required this.alterado,
    this.ocupado = false,
    required this.child,
  });
  @override
  State<ConfirmarSaida> createState() => _ConfirmarSaidaState();
}

class _ConfirmarSaidaState extends State<ConfirmarSaida> {
  bool _descartado = false;
  bool _confirmando = false;
  Future<void> _voltar(bool saiu, Object? resultado) async {
    if (saiu || !widget.alterado || widget.ocupado || _confirmando) return;
    _confirmando = true;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Descartar alterações?'),
        content: const Text('Você tem alterações que ainda não foram salvas.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Continuar editando'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    _confirmando = false;
    if (!mounted || confirmou != true) return;
    setState(() => _descartado = true);
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) Navigator.of(context).pop(resultado);
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: !widget.ocupado && (!widget.alterado || _descartado),
    onPopInvokedWithResult: _voltar,
    child: widget.child,
  );
}
