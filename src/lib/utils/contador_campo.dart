import 'package:flutter/material.dart';

Widget? contadorProximoLimite(
  BuildContext context, {
  required int currentLength,
  required int? maxLength,
  required bool isFocused,
}) {
  if (maxLength == null || currentLength < maxLength * 0.8) return null;
  return Text(
    '$currentLength/$maxLength',
    semanticsLabel: '$currentLength de $maxLength caracteres',
    style: Theme.of(context).textTheme.bodySmall,
  );
}
