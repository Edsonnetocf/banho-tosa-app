import 'package:flutter/material.dart';

import '../data/app_repository.dart';

String? motivoGravacaoIndisponivel(AppRepository repo) {
  if (repo.ocupado) return 'Aguarde a operação em andamento.';
  if (repo.offline) {
    return 'Sem conexão. Os dados salvos estão disponíveis para consulta. Atualize para voltar a salvar.';
  }
  if (!repo.possuiDados) return 'Atualize os dados antes de continuar.';
  return null;
}

// O botão continua desabilitado; tocar nele explica o motivo sem enviar dados.
class AcaoComAviso extends StatelessWidget {
  final String? motivo;
  final VoidCallback? onAtualizar;
  final Widget child;
  const AcaoComAviso({
    super.key,
    this.motivo,
    this.onAtualizar,
    required this.child,
  });
  @override
  Widget build(BuildContext context) {
    if (motivo == null) return child;
    return Tooltip(
      message: motivo!,
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        onTap: () {
          final mensagens = ScaffoldMessenger.of(context);
          mensagens.hideCurrentSnackBar();
          mensagens.showSnackBar(
            SnackBar(
              content: Text(motivo!),
              action: onAtualizar == null
                  ? null
                  : SnackBarAction(label: 'Atualizar', onPressed: onAtualizar!),
            ),
          );
        },
        child: child,
      ),
    );
  }
}
