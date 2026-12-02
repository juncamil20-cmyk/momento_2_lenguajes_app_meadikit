import 'package:flutter/material.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/media_widgets.dart';
import '../../../data/models/media_project.dart';
import '../../../data/repositories/media_repository.dart';
import '../../projects/screens/project_form_screen.dart';

class DeliveryCalendarScreen extends StatefulWidget {
  const DeliveryCalendarScreen({super.key, required this.onSectionSelected});
  final ValueChanged<int> onSectionSelected;

  @override
  State<DeliveryCalendarScreen> createState() => _DeliveryCalendarScreenState();
}

class _DeliveryCalendarScreenState extends State<DeliveryCalendarScreen> {
  List<MediaProject> _projects = [];
  DateTime _focusedDay = DateTime.now();
  DateTime _selectedDay = DateTime.now();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final projects = await MediaRepository.instance.projects();
    if (mounted) {
      setState(() {
        _projects = projects;
        _loading = false;
      });
    }
  }

  List<MediaProject> _forDay(DateTime day) => _projects.where((project) {
    final date = project.deliveryDate;
    return date != null &&
        date.year == day.year &&
        date.month == day.month &&
        date.day == day.day;
  }).toList();

  List<MediaProject> get _upcoming =>
      _projects.where((p) => p.deliveryDate != null).toList()
        ..sort((a, b) => a.deliveryDate!.compareTo(b.deliveryDate!));

  Future<void> _edit(MediaProject project) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProjectFormScreen(
          project: project,
          onSectionSelected: widget.onSectionSelected,
        ),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) => _loading
      ? const Center(child: CircularProgressIndicator(color: AppColors.orange))
      : RefreshIndicator(
          onRefresh: _load,
          color: AppColors.orange,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
            children: [
              const PageHeading(
                kicker: 'Planificación / proyectos',
                title: 'Calendario de entregas',
                description: 'Asigna una fecha desde el formulario de cada proyecto y consulta aquí tus próximos compromisos.',
              ),
              const SizedBox(height: 18),
              Container(
                color: AppColors.surface,
                padding: const EdgeInsets.all(8),
                child: TableCalendar<MediaProject>(
                  locale: 'es_ES',
                  firstDay: DateTime.utc(2020),
                  lastDay: DateTime.utc(2040),
                  focusedDay: _focusedDay,
                  selectedDayPredicate: (day) => isSameDay(day, _selectedDay),
                  eventLoader: _forDay,
                  onDaySelected: (selected, focused) => setState(() {
                    _selectedDay = selected;
                    _focusedDay = focused;
                  }),
                  onPageChanged: (focused) => _focusedDay = focused,
                  calendarStyle: const CalendarStyle(
                    todayDecoration: BoxDecoration(
                      color: AppColors.surfaceRaised,
                      shape: BoxShape.circle,
                    ),
                    selectedDecoration: BoxDecoration(
                      color: AppColors.orange,
                      shape: BoxShape.circle,
                    ),
                    markerDecoration: BoxDecoration(
                      color: AppColors.orange,
                      shape: BoxShape.circle,
                    ),
                    weekendTextStyle: TextStyle(color: AppColors.tertiary),
                    defaultTextStyle: TextStyle(color: AppColors.cream),
                  ),
                  headerStyle: const HeaderStyle(
                    formatButtonVisible: false,
                    titleCentered: true,
                    titleTextStyle: TextStyle(
                      color: AppColors.cream,
                      fontWeight: FontWeight.w700,
                    ),
                    leftChevronIcon: Icon(
                      Icons.chevron_left,
                      color: AppColors.orange,
                    ),
                    rightChevronIcon: Icon(
                      Icons.chevron_right,
                      color: AppColors.orange,
                    ),
                  ),
                  daysOfWeekStyle: const DaysOfWeekStyle(
                    weekdayStyle: TextStyle(color: AppColors.muted),
                    weekendStyle: TextStyle(color: AppColors.muted),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              SectionLabel(
                'Entregas del ${_date(_selectedDay)}',
                trailing: '${_forDay(_selectedDay).length} PROYECTOS',
              ),
              const SizedBox(height: 9),
              if (_forDay(_selectedDay).isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No hay entregas para este día. Edita un proyecto para asignarle una fecha.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                )
              else
                ..._forDay(_selectedDay).map(
                  (project) => Card(
                    color: AppColors.surface,
                    child: ListTile(
                      leading: const Icon(
                        Icons.assignment_outlined,
                        color: AppColors.orange,
                      ),
                      title: Text(project.name),
                      subtitle: Text(project.projectType),
                      trailing: const Icon(
                        Icons.edit_outlined,
                        color: AppColors.muted,
                      ),
                      onTap: () => _edit(project),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
              const SectionLabel('Próximas entregas'),
              const SizedBox(height: 8),
              ..._upcoming.map(
                (project) => Card(
                  color: AppColors.surface,
                  child: ListTile(
                    leading: const Icon(
                      Icons.event_outlined,
                      color: AppColors.orange,
                    ),
                    title: Text(project.name),
                    subtitle: Text(
                      '${_date(project.deliveryDate!)} · ${project.projectType}',
                    ),
                    trailing: const Icon(
                      Icons.edit_outlined,
                      color: AppColors.muted,
                    ),
                    onTap: () => _edit(project),
                  ),
                ),
              ),
              if (_upcoming.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Todavía no hay fechas asignadas.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted),
                  ),
                ),
            ],
          ),
        );

  String _date(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}
