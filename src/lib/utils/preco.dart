import 'package:intl/intl.dart';

const maiorPrecoCentavos = 9007199254740991;

int? lerPrecoCentavos(String valor) {
  final texto = valor.trim();
  if (!RegExp(r'^(?:\d+|\d{1,3}(?:\.\d{3})+)(?:,\d{1,2})?$').hasMatch(texto)) {
    return null;
  }
  final partes = texto.replaceAll('.', '').split(',');
  final centavos = int.tryParse(
    '${partes.first}${partes.length == 1 ? '00' : partes.last.padRight(2, '0')}',
  );
  return centavos != null && centavos <= maiorPrecoCentavos ? centavos : null;
}

String? validarPreco(String? valor) =>
    (valor ?? '').trim().isEmpty || lerPrecoCentavos(valor!) != null
    ? null
    : 'Informe um preço não negativo com até duas casas decimais (ex.: 45,90).';

String precoParaCampo(int centavos) =>
    '${NumberFormat.decimalPattern('pt_BR').format(centavos ~/ 100)},${(centavos % 100).toString().padLeft(2, '0')}';
String formatarPreco(int centavos) => 'R\$ ${precoParaCampo(centavos)}';
