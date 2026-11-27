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
  final bool mesCompleto;
  final ValueChanged<DateTime> onPagina;
  final VoidCallback onAlternar;

  const CalendarioAgenda({
    super.key,
    required this.selecionado,
    required this.focado,
    required this.hoje,
    required this.dias,
    required this.onSelecionar,
    required this.mesCompleto,
    required this.onPagina,
    required this.onAlternar,
  });

  @override
  Widget build(BuildContext context) {
    final cores = Theme.of(context).colorScheme;
    final escala = MediaQuery.textScalerOf(context);
    final altura = mesCompleto
        ? math.max(50.0, escala.scale(18) + 24)
        : math.max(76.0, escala.scale(27) * 1.2 + 36);
    Widget dia(BuildContext context, DateTime data, DateTime _) {
      final marcado = isSameDay(data, selecionado);
      final atual = isSameDay(data, hoje);
      if (!mesCompleto) {
        return Container(
          key: ValueKey('dia_agenda_${chaveDiaAgenda(data)}'),
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
          padding: const EdgeInsets.fromLTRB(0, 6, 0, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: marcado ? cores.primary : null,
            border: atual && !marcado ? Border.all(color: cores.primary) : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                DateFormat.E('pt_BR').format(data).replaceAll('.', ''),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.2,
                  color: marcado ? cores.onPrimary : cores.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '${data.day}',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 16,
                    height: 1.2,
                    color: marcado ? cores.onPrimary : cores.onSurface,
                    fontWeight: marcado || atual
                        ? FontWeight.w600
                        : FontWeight.normal,
                  ),
                ),
              ),
            ],
          ),
        );
      }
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

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TableCalendar<Agendamento>(
          key: const ValueKey('calendario_agenda'),
          locale: 'pt_BR',
          firstDay: DateTime.utc(2020),
          lastDay: DateTime.utc(2100, 12, 31),
          focusedDay: focado,
          currentDay: hoje,
          calendarFormat: mesCompleto
              ? CalendarFormat.month
              : CalendarFormat.week,
          availableCalendarFormats: const {
            CalendarFormat.month: 'Mês',
            CalendarFormat.week: 'Semana',
          },
          daysOfWeekVisible: mesCompleto,
          availableGestures: AvailableGestures.horizontalSwipe,
          startingDayOfWeek: StartingDayOfWeek.sunday,
          rowHeight: altura,
          daysOfWeekHeight: math.max(26, escala.scale(12) + 12),
          selectedDayPredicate: (data) => isSameDay(data, selecionado),
          eventLoader: (data) => dias[diaAgenda(data)] ?? const [],
          onDaySelected: (data, _) => onSelecionar(data),
          onPageChanged: onPagina,
          headerStyle: HeaderStyle(
            titleCentered: true,
            formatButtonVisible: false,
            titleTextStyle: Theme.of(context).textTheme.titleMedium!
                .copyWith(fontWeight: FontWeight.w600),
            leftChevronIcon: Tooltip(
              message: mesCompleto ? 'Mês anterior' : 'Semana anterior',
              child: const Icon(Icons.chevron_left),
            ),
            rightChevronIcon: Tooltip(
              message: mesCompleto ? 'Próximo mês' : 'Próxima semana',
              child: const Icon(Icons.chevron_right),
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
            outsideBuilder: mesCompleto ? null : dia,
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
                          padding: EdgeInsets.only(
                            bottom: mesCompleto ? 2 : 10,
                          ),
                          child: Container(
                            key: ValueKey(
                              'marcador_agenda_${chaveDiaAgenda(data)}',
                            ),
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color:
                                  !mesCompleto && isSameDay(data, selecionado)
                                  ? cores.onPrimary
                                  : cores.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
        TextButton.icon(
          key: const ValueKey('alternar_calendario_agenda'),
          onPressed: onAlternar,
          icon: Icon(
            mesCompleto
                ? Icons.keyboard_arrow_up
                : Icons.calendar_month_outlined,
          ),
          label: Text(mesCompleto ? 'Recolher calendário' : 'Abrir calendário'),
        ),
      ],
    );
  }
}
