import 'package:flutter/services.dart';

import 'validacoes_cadastro.dart';

class TelefoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (oldValue.text == newValue.text) return newValue;
    if (!newValue.composing.isCollapsed ||
        !RegExp(r'^[\d\s()+-]*$').hasMatch(newValue.text)) {
      return newValue;
    }
    var digitos = newValue.text.replaceAll(RegExp(r'\D'), '');
    final cursor = newValue.selection.isValid
        ? newValue.selection.extentOffset.clamp(0, newValue.text.length)
        : newValue.text.length;
    var antes = newValue.text
        .substring(0, cursor)
        .replaceAll(RegExp(r'\D'), '')
        .length;
    // Apagar um separador também apaga o dígito adjacente, evitando uma máscara presa.
    final antigos = oldValue.text.replaceAll(RegExp(r'\D'), '');
    if (oldValue.selection.isCollapsed &&
        newValue.selection.isCollapsed &&
        digitos == antigos &&
        newValue.text.length < oldValue.text.length) {
      final retrocesso = oldValue.selection.extentOffset > cursor;
      final indice = retrocesso ? antes - 1 : antes;
      if (indice >= 0 && indice < digitos.length) {
        digitos = digitos.replaceRange(indice, indice + 1, '');
        if (retrocesso) antes--;
      }
    }
    final formatado = formatarTelefone(digitos);
    int posicao(int quantidade) {
      if (quantidade <= 0) return formatado.isEmpty ? 0 : 1;
      var contagem = 0;
      for (var i = 0; i < formatado.length; i++) {
        final c = formatado.codeUnitAt(i);
        if (c >= 48 && c <= 57 && ++contagem == quantidade) return i + 1;
      }
      return formatado.length;
    }

    return TextEditingValue(
      text: formatado,
      selection: TextSelection.collapsed(offset: posicao(antes)),
    );
  }
}
