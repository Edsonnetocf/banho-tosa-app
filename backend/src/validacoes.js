export const limparEspacos = texto => texto.replace(/\s+/gu, ' ').trim();
const letras = /\p{L}/gu;
const nomeClientePermitido = /^[\p{L}\p{M} '\u2019\u02BC\u2010-\u2015-]+$/u;
const controle = /[\x00-\x1f\x7f]/u;

export function erroNomeCliente(texto) {
  if ((texto.match(letras) ?? []).length < 2) return 'Informe pelo menos duas letras.';
  if (!nomeClientePermitido.test(texto)) return 'Use letras, espaços, hífen ou apóstrofo.';
  return null;
}
export function erroNomePet(texto) {
  if (!/\p{L}/u.test(texto) || controle.test(texto)) return 'O nome do pet deve conter pelo menos uma letra.';
  return null;
}
export function erroRaca(texto) {
  if (texto && (!/\p{L}/u.test(texto) || controle.test(texto))) return 'A raça deve conter pelo menos uma letra.';
  return null;
}
export function erroTelefone(texto) {
  if (!texto) return null;
  const digitos = texto.replace(/\D/g, '');
  if (!/^[\d\s()+-]+$/.test(texto) || !/^\d{10,11}$/.test(digitos)) {
    return 'Informe DDD e número com 10 ou 11 dígitos.';
  }
  if (/^(\d)\1+$/.test(digitos)) return 'Informe um número de telefone válido.';
  return null;
}
export function formatarTelefone(texto) {
  const d = texto.replace(/\D/g, '');
  if (!d) return '';
  if (d.length <= 2) return `(${d}`;
  const resto = d.slice(2), corte = d.length > 10 ? 5 : 4;
  return `(${d.slice(0, 2)}) ${resto.slice(0, corte)}${resto.length > corte ? '-' + resto.slice(corte) : ''}`;
}
export function chaveNome(texto) {
  return limparEspacos(texto).normalize('NFD').replace(/\p{M}/gu, '').toLocaleLowerCase('pt-BR');
}

// O contrato da agenda representa o horário comercial sem indicação de fuso.
export function horarioComercial(agora, fusoHorario = 'America/Sao_Paulo') {
  const partes = Object.fromEntries(new Intl.DateTimeFormat('en-CA', {
    timeZone: fusoHorario, year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', second: '2-digit', fractionalSecondDigits: 3,
    hourCycle: 'h23',
  }).formatToParts(agora).map(p => [p.type, p.value]));
  return `${partes.year}-${partes.month}-${partes.day}T${partes.hour}:${partes.minute}:${partes.second}.${partes.fractionalSecond}`;
}
