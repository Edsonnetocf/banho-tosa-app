import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:petshop_app/utils/validacoes_cadastro.dart';
import 'package:petshop_app/utils/telefone_input_formatter.dart';

void main() {
  final casos = jsonDecode(
    File('../backend/test/fixtures/validacoes_cadastro.json')
        .readAsStringSync(),
  ) as List;
  final validadores = <String, String? Function(String?)>{
    'nome_cliente': validarNomeCliente,
    'nome_pet': validarNomePet,
    'telefone': validarTelefone,
    'raca': validarRaca,
  };
  for (final (i, caso) in casos.indexed) {
    test(
      'contrato compartilhado $i: ${caso['campo']} válido=${caso['valido']}',
      () {
        final valor = caso['valor'] as String;
        expect(validadores[caso['campo']]!(valor) == null, caso['valido']);
        if (caso['valido'] == true) {
          final limpo = limparEspacos(valor);
          expect(
            caso['campo'] == 'telefone' ? formatarTelefone(limpo) : limpo,
            caso['normalizado'],
          );
        }
      },
    );
  }

  TextEditingValue valor(String texto, [int? cursor]) => TextEditingValue(
    text: texto,
    selection: TextSelection.collapsed(offset: cursor ?? texto.length),
  );
  final mascara = TelefoneInputFormatter();
  test('máscara acompanha digitação, mantém cursor e aceita apagar o último dígito', () {
    var anterior = valor('');
    for (final d in '62999991234'.split('')) {
      anterior = mascara.formatEditUpdate(
        anterior,
        valor('${anterior.text}$d'),
      );
    }
    expect(anterior.text, '(62) 99999-1234');
    expect(anterior.selection.extentOffset, anterior.text.length);
    final apagado = mascara.formatEditUpdate(
      anterior,
      valor(anterior.text.substring(0, anterior.text.length - 1)),
    );
    expect(apagado.text.replaceAll(RegExp(r'\D'), ''), '6299999123');
    expect(apagado.selection.extentOffset, apagado.text.length);
  });
  test(
    'colar número com código do país não o trunca para um telefone nacional',
    () {
      final colado = mascara.formatEditUpdate(
        valor(''),
        valor('+55 (62) 99999-1234'),
      );
      expect(colado.text.replaceAll(RegExp(r'\D'), ''), '5562999991234');
      expect(validarTelefone(colado.text), isNotNull);
    },
  );
  test('apagar separador remove dígito adjacente sem prender a máscara', () {
    final antigo = valor('(62) 9999-1234', 10);
    final novo = mascara.formatEditUpdate(antigo, valor('(62) 99991234', 9));
    expect(novo.text.replaceAll(RegExp(r'\D'), ''), '629991234');
    expect(novo.selection.extentOffset, 8);
  });
  test('selecionar texto sem editar preserva seleção', () {
    final selecionado = valor(
      '(62) 9999-1234',
    ).copyWith(selection: const TextSelection(baseOffset: 5, extentOffset: 9));
    expect(
      mascara.formatEditUpdate(valor(selecionado.text), selecionado),
      selecionado,
    );
  });
  test('texto inválido não vira silenciosamente um telefone vazio', () {
    final invalido = mascara.formatEditUpdate(valor(''), valor('abc'));
    expect(invalido.text, 'abc');
    expect(validarTelefone(invalido.text), isNotNull);
  });
  test('comparação de horário considera segundos e componentes comerciais', () {
    final agora = DateTime.utc(2030, 5, 20, 10, 0, 30);
    expect(horarioNoPassado(DateTime(2030, 5, 20, 10), agora), isTrue);
    expect(horarioNoPassado(DateTime(2030, 5, 20, 10, 1), agora), isFalse);
    expect(horarioNoPassado(DateTime(2030, 5, 20, 10, 0, 30), agora), isFalse);
  });
}
