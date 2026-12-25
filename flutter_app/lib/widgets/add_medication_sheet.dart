import 'package:flutter/material.dart';
import '../models/medication.dart';

class AddMedicationSheet extends StatefulWidget {
  final Medication? existing;

  const AddMedicationSheet({super.key, this.existing});

  @override
  State<AddMedicationSheet> createState() => _AddMedicationSheetState();
}

class _AddMedicationSheetState extends State<AddMedicationSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _dosageCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _daysCtrl;

  late MedForm _form;
  late MealRelation _meal;
  late ScheduleMode _mode;
  late int _intervalHours;
  late String _startTime;
  late List<String> _fixedTimes;
  late bool _isOngoing;
  late int _colorValue;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _dosageCtrl = TextEditingController(text: ex?.dosage ?? '1 حبة');
    _noteCtrl = TextEditingController(text: ex?.note ?? '');
    _daysCtrl = TextEditingController(text: '${ex?.durationDays ?? 7}');
    _form = ex?.form ?? MedForm.tablet;
    _meal = ex?.meal ?? MealRelation.after;
    _mode = ex?.scheduleMode ?? ScheduleMode.interval;
    _intervalHours = ex?.intervalHours ?? 8;
    _startTime = ex?.startTime ?? '08:00';
    _fixedTimes = List<String>.from(ex?.fixedTimes ?? const ['08:00', '20:00']);
    if (_fixedTimes.isEmpty) _fixedTimes = ['08:00'];
    _isOngoing = ex?.isOngoing ?? true;
    _colorValue = ex?.colorValue ?? MedColorPalette.swatches[0];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dosageCtrl.dispose();
    _noteCtrl.dispose();
    _daysCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickTime({
    required String initial,
    required ValueChanged<String> onPicked,
  }) async {
    final parts = initial.split(':');
    final tod = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts[0]) ?? 8,
        minute: int.tryParse(parts[1]) ?? 0,
      ),
    );
    if (tod != null) {
      final hhmm =
          '${tod.hour.toString().padLeft(2, '0')}:${tod.minute.toString().padLeft(2, '0')}';
      onPicked(hhmm);
    }
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final cleanFixed = _fixedTimes.toSet().toList()
      ..sort((a, b) => timeToMinutes(a).compareTo(timeToMinutes(b)));

    final med = Medication(
      id: widget.existing?.id ?? 'med_${DateTime.now().millisecondsSinceEpoch}',
      name: _nameCtrl.text.trim(),
      form: _form,
      dosage: _dosageCtrl.text.trim(),
      meal: _meal,
      scheduleMode: _mode,
      intervalHours: _intervalHours,
      startTime: _startTime,
      fixedTimes: cleanFixed.isEmpty ? ['08:00'] : cleanFixed,
      isOngoing: _isOngoing,
      durationDays: int.tryParse(_daysCtrl.text.trim()) ?? 7,
      startDate: widget.existing?.startDate ?? todayDateStr(),
      note: _noteCtrl.text.trim(),
      colorValue: _colorValue,
      paused: widget.existing?.paused ?? false,
    );
    Navigator.of(context).pop(med);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final previewTimes = computeIntervalTimes(_startTime, _intervalHours);

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: cs.outlineVariant,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        widget.existing == null ? 'إضافة دواء جديد' : 'تعديل الدواء',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Quick Presets
                  if (widget.existing == null) ...[
                    Text(
                      'اختيار سريع',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _presetChip('بانادول', MedForm.tablet, '1 حبة (500 ملغ)'),
                        _presetChip('مضاد حيوي', MedForm.capsule, '1 كبسولة'),
                        _presetChip('دواء الضغط', MedForm.tablet, '1 قرص'),
                        _presetChip('فيتامين د', MedForm.capsule, '1 كبسولة'),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],

                  TextFormField(
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الدواء *',
                      hintText: 'مثال: أموكسيسيلين',
                      prefixIcon: Icon(Icons.medication_outlined),
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'أدخل اسم الدواء' : null,
                  ),
                  const SizedBox(height: 14),

                  // Color Swatches
                  Text(
                    'لون البطاقة',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: MedColorPalette.swatches.map((hex) {
                      final selected = _colorValue == hex;
                      return GestureDetector(
                        onTap: () => setState(() => _colorValue = hex),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.only(left: 10),
                          width: selected ? 34 : 28,
                          height: selected ? 34 : 28,
                          decoration: BoxDecoration(
                            color: Color(hex),
                            shape: BoxShape.circle,
                            border: selected
                                ? Border.all(color: cs.onSurface, width: 2.5)
                                : null,
                          ),
                          child: selected
                              ? const Icon(Icons.check_rounded,
                                  color: Colors.white, size: 18)
                              : null,
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  // Shape grid
                  Text(
                    'شكل الدواء',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: MedForm.values.map((f) {
                      final active = _form == f;
                      return ChoiceChip(
                        avatar: Icon(
                          f.iconData,
                          size: 18,
                          color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                        ),
                        label: Text(f.labelAr),
                        selected: active,
                        onSelected: (_) => setState(() => _form = f),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _dosageCtrl,
                          decoration: const InputDecoration(
                            labelText: 'الجرعة *',
                            hintText: '1 حبة أو 5 مل',
                          ),
                          validator: (v) =>
                              (v == null || v.trim().isEmpty) ? 'مطلوب' : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<MealRelation>(
                          initialValue: _meal,
                          decoration: const InputDecoration(
                            labelText: 'مع الأكل',
                          ),
                          items: MealRelation.values
                              .map((m) => DropdownMenuItem(
                                    value: m,
                                    child: Text(m.labelAr),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) setState(() => _meal = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Schedule Mode
                  Text(
                    'طريقة جدولة التنبيهات',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<ScheduleMode>(
                    segments: const [
                      ButtonSegment(
                        value: ScheduleMode.interval,
                        label: Text('كل عدة ساعات'),
                        icon: Icon(Icons.timelapse_rounded),
                      ),
                      ButtonSegment(
                        value: ScheduleMode.fixed,
                        label: Text('أوقات محددة'),
                        icon: Icon(Icons.schedule_rounded),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (set) =>
                        setState(() => _mode = set.first),
                  ),
                  const SizedBox(height: 12),

                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: cs.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: _mode == ScheduleMode.interval
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<int>(
                                      initialValue: _intervalHours,
                                      decoration: const InputDecoration(
                                        labelText: 'يتكرر كل',
                                      ),
                                      items: const [4, 6, 8, 12, 24]
                                          .map((h) => DropdownMenuItem(
                                                value: h,
                                                child: Text('كل $h ساعات'),
                                              ))
                                          .toList(),
                                      onChanged: (v) {
                                        if (v != null) {
                                          setState(() => _intervalHours = v);
                                        }
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      onPressed: () => _pickTime(
                                        initial: _startTime,
                                        onPicked: (t) =>
                                            setState(() => _startTime = t),
                                      ),
                                      icon: const Icon(Icons.access_time_rounded),
                                      label: Text(
                                        'أول جرعة\n${formatTimeArabic(_startTime)}',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                            vertical: 10, horizontal: 8),
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: previewTimes
                                    .map((t) => Chip(
                                          label: Text(formatTimeArabic(t)),
                                          visualDensity: VisualDensity.compact,
                                        ))
                                    .toList(),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Wrap(
                                spacing: 6,
                                children: [
                                  ActionChip(
                                    label: const Text('مرة يومياً'),
                                    onPressed: () => setState(
                                        () => _fixedTimes = ['08:00']),
                                  ),
                                  ActionChip(
                                    label: const Text('مرتان'),
                                    onPressed: () => setState(
                                        () => _fixedTimes = ['08:00', '20:00']),
                                  ),
                                  ActionChip(
                                    label: const Text('3 مرات'),
                                    onPressed: () => setState(() =>
                                        _fixedTimes = ['08:00', '14:00', '21:00']),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ..._fixedTimes.asMap().entries.map((entry) {
                                final i = entry.key;
                                final t = entry.value;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: () => _pickTime(
                                            initial: t,
                                            onPicked: (picked) => setState(
                                                () => _fixedTimes[i] = picked),
                                          ),
                                          icon: const Icon(
                                              Icons.alarm_add_rounded),
                                          label: Text(formatTimeArabic(t)),
                                        ),
                                      ),
                                      if (_fixedTimes.length > 1) ...[
                                        const SizedBox(width: 8),
                                        IconButton(
                                          onPressed: () => setState(
                                              () => _fixedTimes.removeAt(i)),
                                          icon: Icon(
                                            Icons.delete_outline_rounded,
                                            color: cs.error,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                              TextButton.icon(
                                onPressed: () => setState(
                                    () => _fixedTimes.add('12:00')),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('إضافة وقت آخر'),
                              ),
                            ],
                          ),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('علاج مستمر يومياً'),
                          value: _isOngoing,
                          onChanged: (v) => setState(() => _isOngoing = v),
                        ),
                      ),
                    ],
                  ),
                  if (!_isOngoing)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        controller: _daysCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'عدد أيام العلاج',
                          prefixIcon: Icon(Icons.calendar_today_rounded),
                        ),
                      ),
                    ),

                  TextFormField(
                    controller: _noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'رسالة التذكير الخاصة (اختياري)',
                      hintText: 'مثال: اشرب كوب ماء كامل مع الدواء',
                      prefixIcon: Icon(Icons.chat_bubble_outline_rounded),
                    ),
                  ),
                  const SizedBox(height: 20),

                  FilledButton.icon(
                    onPressed: _save,
                    icon: const Icon(Icons.check_circle_outline_rounded),
                    label: const Text('حفظ الدواء وجدولة التنبيهات'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _presetChip(String name, MedForm form, String dosage) {
    return ActionChip(
      label: Text(name),
      onPressed: () {
        setState(() {
          _nameCtrl.text = name;
          _form = form;
          _dosageCtrl.text = dosage;
        });
      },
    );
  }
}
