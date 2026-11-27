import '../models/cliente.dart';
import 'busca_racas.dart';

bool clienteCorrespondeBusca(Cliente cliente, String texto) {
  final busca = normalizarRaca(texto);
  if (busca.isEmpty) return true;
  if (normalizarRaca(cliente.nome).contains(busca)) return true;
  final digitos = texto.replaceAll(RegExp(r'\D'), '');
  return digitos.isNotEmpty &&
      RegExp(r'^[\d\s()+.\-]+$').hasMatch(texto) &&
      cliente.telefone.replaceAll(RegExp(r'\D'), '').contains(digitos);
}
