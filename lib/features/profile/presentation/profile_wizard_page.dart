import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/auth_layout.dart';
import '../../auth/application/auth_controller.dart';
import '../../exercises/domain/exercise_models.dart' show injuryLabels;
import '../data/profile_repository.dart';
import '../domain/physical_profile.dart';

/// Cuestionario del perfil físico, un tema por paso. Sirve para llenarlo la
/// primera vez y para editarlo después. Devuelve `true` al guardar.
class ProfileWizardPage extends ConsumerStatefulWidget {
  const ProfileWizardPage({super.key});

  @override
  ConsumerState<ProfileWizardPage> createState() => _ProfileWizardPageState();
}

class _ProfileWizardPageState extends ConsumerState<ProfileWizardPage> {
  static const minAge = 14;
  static const maxAge = 100;
  static const minutesOptions = [30, 45, 60, 75, 90, 120];

  late final PhysicalProfile _initial =
      ref.read(authControllerProvider).value?.profile ??
      const PhysicalProfile();

  late DateTime? _birthDate = _initial.birthDate;
  late Sex? _sex = _initial.sex;
  late final _weight = TextEditingController(
    text: _initial.weightKg == null ? '' : _fmt(_initial.weightKg!),
  );
  late final _height = TextEditingController(
    text: _initial.heightCm?.toString() ?? '',
  );
  late TrainingLevel? _level = _initial.level;
  late TrainingGoal? _goal = _initial.goal;
  late final Set<String> _injuries = {..._initial.injuries};
  late int? _days = _initial.daysPerWeek;
  late int? _minutes = _initial.minutesPerSession;

  final _pages = PageController();
  int _step = 0;
  bool _saving = false;
  String? _error;

  static const _months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];

  /// "15 de junio de 1995"
  static String _longDate(DateTime d) =>
      '${d.day} de ${_months[d.month - 1]} de ${d.year}';

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  double? get _weightKg =>
      double.tryParse(_weight.text.trim().replaceAll(',', '.'));
  int? get _heightCm => int.tryParse(_height.text.trim());

  bool get _weightOk =>
      _weightKg != null && _weightKg! >= 30 && _weightKg! <= 300;
  bool get _heightOk =>
      _heightCm != null && _heightCm! >= 100 && _heightCm! <= 250;

  List<_StepInfo> get _steps => [
    _StepInfo(
      'Sobre ti',
      'Tu edad y sexo ajustan la intensidad de las rutinas.',
      _birthDate != null && _sex != null,
    ),
    _StepInfo(
      'Tus medidas',
      'Con tu peso y estatura calculamos tu índice de masa corporal.',
      _weightOk && _heightOk,
    ),
    _StepInfo(
      'Tu experiencia',
      'Define cuántas series y qué ejercicios te convienen.',
      _level != null,
    ),
    _StepInfo(
      'Tu objetivo',
      'Cambia las repeticiones, el peso y los descansos.',
      _goal != null,
    ),
    _StepInfo(
      'Lesiones o molestias',
      'Evitaremos los ejercicios que no te convienen.',
      true,
    ),
    _StepInfo(
      'Tu disponibilidad',
      'Ajustamos la rutina al tiempo que tienes.',
      _days != null && _minutes != null,
    ),
  ];

  @override
  void dispose() {
    _weight.dispose();
    _height.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _goTo(int step) {
    FocusScope.of(context).unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
    _pages.animateToPage(
      step,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final user = await ref
          .read(profileRepositoryProvider)
          .save(
            PhysicalProfile(
              birthDate: _birthDate,
              sex: _sex,
              weightKg: _weightKg,
              heightCm: _heightCm,
              level: _level,
              goal: _goal,
              injuries: _injuries.toList(),
              daysPerWeek: _days,
              minutesPerSession: _minutes,
            ),
          );
      // Primero se cierra la pantalla y luego se actualiza el usuario: el cambio
      // de sesión refresca el router y, si la página siguiera abierta, la reabriría.
      final auth = ref.read(authControllerProvider.notifier);
      if (mounted) context.pop(true);
      auth.setUser(user);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = ApiException.from(e).message;
        });
      }
    }
  }

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final last = DateTime(now.year - minAge, now.month, now.day);
    final first = DateTime(now.year - maxAge, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 25, 1, 1),
      firstDate: first,
      lastDate: last,
      initialDatePickerMode: DatePickerMode.year,
      helpText: 'Fecha de nacimiento',
    );
    if (picked != null) setState(() => _birthDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final steps = _steps;
    final current = steps[_step];
    final last = _step == steps.length - 1;

    return PopScope(
      // Atrás del sistema: retrocede un paso antes de salir del cuestionario.
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(_step - 1);
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Tu perfil'),
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(4),
            child: LinearProgressIndicator(
              value: (_step + 1) / steps.length,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PASO ${_step + 1} DE ${steps.length}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: AppColors.red,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(current.title, style: theme.textTheme.headlineMedium),
                    const SizedBox(height: 4),
                    Text(
                      current.subtitle,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pages,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _page(_aboutYou()),
                    _page(_measures()),
                    _page(_levelStep()),
                    _page(_goalStep()),
                    _page(_injuriesStep()),
                    _page(_availability()),
                  ],
                ),
              ),
            ],
          ),
        ),
        // Fondo oscuro propio: sobre la imagen del cliente, los botones no se
        // mezclan con el lema que trae el fondo.
        bottomNavigationBar: ColoredBox(
          color: const Color(0xF20B0C0E),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_error != null) ...[
                    ErrorBanner(_error!),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      if (_step > 0) ...[
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(64, 52),
                            ),
                            onPressed: _saving ? null : () => _goTo(_step - 1),
                            child: const Text('Atrás'),
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        flex: 2,
                        child: FilledButton(
                          onPressed: !current.valid || _saving
                              ? null
                              : last
                              ? _save
                              : () => _goTo(_step + 1),
                          child: _saving
                              ? const SizedBox.square(
                                  dimension: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : Text(last ? 'Guardar perfil' : 'Siguiente'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(Widget child) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
    children: [child],
  );

  // ------------------------------------------------------------- pasos

  Widget _aboutYou() {
    final age = _birthDate == null
        ? null
        : PhysicalProfile(birthDate: _birthDate).age;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Label('Fecha de nacimiento'),
        InkWell(
          key: const Key('profile.birthDate'),
          borderRadius: BorderRadius.circular(12),
          onTap: _pickBirthDate,
          child: InputDecorator(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.cake_outlined),
              suffixIcon: Icon(Icons.edit_calendar_outlined),
            ),
            child: Text(
              _birthDate == null
                  ? 'Elige tu fecha'
                  : '${_longDate(_birthDate!)} · $age años',
            ),
          ),
        ),
        const SizedBox(height: 24),
        _Label('Sexo'),
        SegmentedButton<Sex>(
          showSelectedIcon: false,
          emptySelectionAllowed: true,
          segments: [
            for (final s in Sex.values)
              ButtonSegment(value: s, label: Text(s.label)),
          ],
          selected: {?_sex},
          onSelectionChanged: (s) =>
              setState(() => _sex = s.isEmpty ? _sex : s.first),
        ),
      ],
    );
  }

  Widget _measures() {
    final bmi = _weightOk && _heightOk
        ? PhysicalProfile(weightKg: _weightKg, heightCm: _heightCm).bmi
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('profile.weight'),
          controller: _weight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(
            labelText: 'Peso',
            suffixText: 'kg',
            prefixIcon: const Icon(Icons.monitor_weight_outlined),
            errorText: _weight.text.isNotEmpty && !_weightOk
                ? 'Entre 30 y 300 kg'
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('profile.height'),
          controller: _height,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(3),
          ],
          decoration: InputDecoration(
            labelText: 'Estatura',
            suffixText: 'cm',
            prefixIcon: const Icon(Icons.height),
            errorText: _height.text.isNotEmpty && !_heightOk
                ? 'Entre 100 y 250 cm'
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (bmi != null) ...[
          const SizedBox(height: 20),
          Text(
            'Tu índice de masa corporal (IMC) es ${bmi.toStringAsFixed(1).replaceAll('.', ',')}.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ],
    );
  }

  Widget _levelStep() => Column(
    children: [
      for (final l in TrainingLevel.values)
        _OptionCard(
          key: Key('profile.level.${l.code}'),
          title: l.label,
          description: l.description,
          selected: _level == l,
          onTap: () => setState(() => _level = l),
        ),
    ],
  );

  Widget _goalStep() => Column(
    children: [
      for (final g in TrainingGoal.values)
        _OptionCard(
          key: Key('profile.goal.${g.code}'),
          title: g.label,
          description: g.description,
          selected: _goal == g,
          onTap: () => setState(() => _goal = g),
        ),
    ],
  );

  Widget _injuriesStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilterChip(
            label: const Text('Ninguna'),
            selected: _injuries.isEmpty,
            onSelected: (_) => setState(_injuries.clear),
          ),
          for (final e in injuryLabels.entries)
            FilterChip(
              label: Text(e.value),
              selected: _injuries.contains(e.key),
              onSelected: (on) => setState(
                () => on ? _injuries.add(e.key) : _injuries.remove(e.key),
              ),
            ),
        ],
      ),
      const SizedBox(height: 20),
      Text(
        'Si tienes una lesión reciente o dolor fuerte, consulta a un '
        'profesional de la salud antes de entrenar.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  Widget _availability() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Label('Días por semana'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (var d = 1; d <= 7; d++)
            ChoiceChip(
              key: Key('profile.days.$d'),
              label: Text('$d'),
              selected: _days == d,
              onSelected: (_) => setState(() => _days = d),
            ),
        ],
      ),
      const SizedBox(height: 24),
      _Label('Minutos por sesión'),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final m in {...minutesOptions, ?_minutes}.toList()..sort())
            ChoiceChip(
              key: Key('profile.minutes.$m'),
              label: Text('$m min'),
              selected: _minutes == m,
              onSelected: (_) => setState(() => _minutes = m),
            ),
        ],
      ),
    ],
  );
}

class _StepInfo {
  const _StepInfo(this.title, this.subtitle, this.valid);
  final String title;
  final String subtitle;
  final bool valid;
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall),
  );
}

/// Opción grande con título y descripción; la elegida lleva borde rojo.
class _OptionCard extends StatelessWidget {
  const _OptionCard({
    super.key,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: selected
            ? AppColors.red.withValues(alpha: 0.14)
            : theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? AppColors.red : theme.colorScheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        description,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: selected ? AppColors.red : AppColors.grey,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
