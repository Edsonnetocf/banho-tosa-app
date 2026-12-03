import 'package:flutter/widgets.dart' show StringCharacters;

const limiteTextoMultilinha = 500;
const limiteInformacaoPet = limiteTextoMultilinha;

String? validarInformacaoPet(String? valor) => validarTextoMultilinha(valor);

String? validarTextoMultilinha(String? valor) =>
    (valor ?? '').trim().characters.length > limiteTextoMultilinha
    ? 'Utilize no máximo 500 caracteres.'
    : null;
