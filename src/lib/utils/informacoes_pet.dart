import 'package:flutter/widgets.dart' show StringCharacters;

const limiteInformacaoPet = 500;

String? validarInformacaoPet(String? valor) =>
    (valor ?? '').trim().characters.length > limiteInformacaoPet
    ? 'Utilize no máximo 500 caracteres.'
    : null;
