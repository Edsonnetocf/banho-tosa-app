import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:table_calendar/table_calendar.dart';

import '../models/agendamento.dart';
import '../utils/dias_agenda.dart';

class CalendarioAgenda extends StatelessWidget {
  final DateTime selecionado;
  final DateTime focado;
  final DateTime hoje;
  final Map<DateTime, List<Agendamento>> dias;
  final ValueChanged<DateTime> onSelecionar;
  final ValueChanged<DateTime> onMes;

  const CalendarioAgenda({
    super.key,
    required this.selecionado,
    required this.focado,
    required this.hoje,
    required this.dias,
    required this.onSelecionar,
    required this.onMes,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final escala = MediaQuery.textScalerOf(context);
    final altura = math.max(50.0, escala.scale(18) + 24);
    Widget dia(BuildContext context, DateTime data, DateTime _) {
      final marcado = isSameDay(data, selecionado);
      final atual = isSameDay(data, hoje);
      return Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            key: ValueKey('dia_agenda_${chaveDiaAgenda(data)}'),
            width: math.min(46, altura - 14),
            height: math.min(46, altura - 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: marcado ? cores.primary : null,
              border: atual && !marcado
                  ? Border.all(color: cores.primary)
                  : null,
            ),
            child: Text(
              '${data.day}',
              style: TextStyle(
                fontSize: 14,
                color: marcado ? cores.onPrimary : cores.onSurface,
                fontWeight: marcado || atual
                    ? FontWeight.w600
                    : FontWeight.normal,
              ),
            ),
          ),
        ),
      );
    }

    return TableCalendar<Agendamento>(
      key: const ValueKey('calendario_agenda'),
      locale: 'pt_BR',
      firstDay: DateTime.utc(2020),
      lastDay: DateTime.utc(2100, 12, 31),
      focusedDay: focado,
      currentDay: hoje,
      calendarFormat: CalendarFormat.month,
      availableCalendarFormats: const {CalendarFormat.month: 'Mês'},
      availableGestures: AvailableGestures.horizontalSwipe,
      startingDayOfWeek: StartingDayOfWeek.sunday,
      rowHeight: altura,
      daysOfWeekHeight: math.max(26, escala.scale(12) + 12),
      selectedDayPredicate: (data) => isSameDay(data, selecionado),
      eventLoader: (data) => dias[diaAgenda(data)] ?? const [],
      onDaySelected: (data, _) => onSelecionar(data),
      onPageChanged: onMes,
      headerStyle: HeaderStyle(
        titleCentered: true,
        formatButtonVisible: false,
        titleTextStyle: Theme.of(context).textTheme.titleMedium!
            .copyWith(fontWeight: FontWeight.w600),
        leftChevronIcon: const Tooltip(
          message: 'Mês anterior',
          child: Icon(Icons.chevron_left),
        ),
        rightChevronIcon: const Tooltip(
          message: 'Próximo mês',
          child: Icon(Icons.chevron_right),
        ),
      ),
      calendarStyle: const CalendarStyle(
        outsideDaysVisible: false,
        cellMargin: EdgeInsets.zero,
      ),
      calendarBuilders: CalendarBuilders<Agendamento>(
        defaultBuilder: dia,
        todayBuilder: dia,
        selectedBuilder: dia,
        headerTitleBuilder: (context, data) {
          final mes = DateFormat.yMMMM('pt_BR').format(data);
          return Center(
            child: Text(
              '${mes[0].toUpperCase()}${mes.substring(1)}',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          );
        },
        dowBuilder: (context, data) => Center(
          child: ExcludeSemantics(
            child: Text(
              const ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'][data.weekday - 1],
              style: TextStyle(fontSize: 12, color: cores.onSurfaceVariant),
            ),
          ),
        ),
        markerBuilder: (context, data, eventos) => Semantics(
          selected: isSameDay(data, selecionado),
          button: true,
          label: eventos.isEmpty
              ? null
              : '${eventos.length} ${eventos.length == 1 ? 'agendamento' : 'agendamentos'}',
          child: IgnorePointer(
            child: eventos.isEmpty
                ? const SizedBox.shrink()
                : Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Container(
                        key: ValueKey(
                          'marcador_agenda_${chaveDiaAgenda(data)}',
                        ),
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: cores.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
