import 'dart:async';
import 'package:flutter/material.dart';
import '../models/medication.dart';
import '../services/notification_service.dart';
import '../services/storage_service.dart';
import '../widgets/add_medication_sheet.dart';
import '../widgets/adherence_ring.dart';

class HomeScreen extends StatefulWidget {
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;

  const HomeScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final StorageService _storage = StorageService();
  final NotificationService _notifs = NotificationService.instance;

  List<Medication> _meds = [];
  Map<String, DoseLog> _logs = {};
  Map<String, int> _snoozes = {};
  bool _loading = true;
  int _tabIndex = 0;
  String _periodFilter = 'all';
  DateTime _selectedDate = DateTime.now();
  String _historyFilterMedId = 'all';
  Timer? _tickTimer;
  StreamSubscription<String?>? _notifSub;

  @override
  void initState() {
    super.initState();
    _bootstrap();
    _tickTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
    _notifSub = _notifs.onNotificationTap.listen((payload) {
      if (payload != null && payload.contains('__') && mounted) {
        _openQuickDoseDialog(payload);
      }
    });
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    _notifSub?.cancel();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await _notifs.init();
    await _notifs.requestPermissions();
    final meds = await _storage.loadMedications();
    final logs = await _storage.loadDoseLogs();
    final snoozes = await _storage.loadSnoozes();
    await _notifs.rescheduleAllMedications(
      meds,
      soundEnabled: widget.settings.soundEnabled,
    );
    if (!mounted) return;
    setState(() {
      _meds = meds;
      _logs = logs;
      _snoozes = snoozes;
      _loading = false;
    });
  }

  List<ScheduledDose> _generateScheduleFor(DateTime date) {
    final dateStr = todayDateStr(date);
    final isToday = dateStr == todayDateStr();
    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final list = <ScheduledDose>[];

    for (final med in _meds) {
      final times = med.timesForDate(dateStr);
      for (final timeStr in times) {
        final key = '${dateStr}__${med.id}__$timeStr';
        final log = _logs[key];
        final snoozeUntil = _snoozes[key];
        final sm = timeToMinutes(timeStr);

        DoseStatus status = DoseStatus.upcoming;
        if (log?.status == 'taken') {
          status = DoseStatus.taken;
        } else if (log?.status == 'skipped') {
          status = DoseStatus.skipped;
        } else if (snoozeUntil != null && snoozeUntil > now.millisecondsSinceEpoch) {
          status = DoseStatus.snoozed;
        } else if (isToday) {
          final diff = sm - nowMin;
          if (diff <= 0 && diff >= -20) {
            status = DoseStatus.due;
          } else if (diff < -20) {
            status = DoseStatus.overdue;
          }
        } else if (date.isBefore(DateTime(now.year, now.month, now.day))) {
          status = DoseStatus.overdue;
        }

        list.add(ScheduledDose(
          doseKey: key,
          dateStr: dateStr,
          med: med,
          timeStr: timeStr,
          scheduledMin: sm,
          diffMinutes: sm - nowMin,
          status: status,
          log: log,
        ));
      }
    }

    list.sort((a, b) => a.scheduledMin.compareTo(b.scheduledMin));
    return list;
  }

  Future<void> _handleDoseAction(ScheduledDose dose, String action) async {
    if (action == 'take') {
      _logs[dose.doseKey] = DoseLog(
        doseKey: dose.doseKey,
        medName: dose.med.name,
        medForm: dose.med.form.name,
        status: 'taken',
        loggedAtIso: DateTime.now().toIso8601String(),
      );
      _snoozes.remove(dose.doseKey);
      _showSnack('✓ تم تسجيل تناول ${dose.med.name}');
    } else if (action == 'skip') {
      _logs[dose.doseKey] = DoseLog(
        doseKey: dose.doseKey,
        medName: dose.med.name,
        medForm: dose.med.form.name,
        status: 'skipped',
        loggedAtIso: DateTime.now().toIso8601String(),
      );
      _snoozes.remove(dose.doseKey);
      _showSnack('تم تخطي الجرعة');
    } else if (action == 'snooze') {
      _snoozes[dose.doseKey] =
          DateTime.now().add(const Duration(minutes: 15)).millisecondsSinceEpoch;
      await _notifs.scheduleSnoozeNotification(
        med: dose.med,
        doseKey: dose.doseKey,
        minutes: 15,
        soundEnabled: widget.settings.soundEnabled,
      );
      _showSnack('⏰ سيتم تذكيرك مرة أخرى بعد 15 دقيقة');
    } else if (action == 'undo') {
      _logs.remove(dose.doseKey);
      _snoozes.remove(dose.doseKey);
      _showSnack('تم التراجع عن حالة الجرعة');
    }

    await _storage.saveDoseLogs(_logs);
    await _storage.saveSnoozes(_snoozes);
    if (mounted) setState(() {});
  }

  void _openQuickDoseDialog(String doseKey) {
    final parts = doseKey.split('__');
    if (parts.length < 3) return;
    final med = _meds.where((m) => m.id == parts[1]).firstOrNull;
    if (med == null) return;
    final dummy = ScheduledDose(
      doseKey: doseKey,
      dateStr: parts[0],
      med: med,
      timeStr: parts[2],
      scheduledMin: timeToMinutes(parts[2]),
      diffMinutes: 0,
      status: DoseStatus.due,
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(med.form.iconData, color: Color(med.colorValue)),
            const SizedBox(width: 8),
            Expanded(child: Text(med.name)),
          ],
        ),
        content: Text(
          '${med.dosage} • ${med.meal.labelAr}\nموعد ${formatTimeArabic(parts[2])}',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _handleDoseAction(dummy, 'snooze');
            },
            child: const Text('تأجيل 15 د'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _handleDoseAction(dummy, 'take');
            },
            child: const Text('✓ تم الشرب'),
          ),
        ],
      ),
    );
  }

  Future<void> _openMedSheet([Medication? existing]) async {
    final result = await showModalBottomSheet<Medication>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddMedicationSheet(existing: existing),
    );
    if (result == null) return;

    setState(() {
      final idx = _meds.indexWhere((m) => m.id == result.id);
      if (idx >= 0) {
        _meds[idx] = result;
      } else {
        _meds.insert(0, result);
      }
    });
    await _storage.saveMedications(_meds);
    await _notifs.rescheduleAllMedications(
      _meds,
      soundEnabled: widget.settings.soundEnabled,
    );
    _showSnack('✓ تم حفظ الدواء وتحديث التنبيهات');
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: cs.outlineVariant,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'إعدادات التطبيق والتنبيهات',
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    title: const Text('الوضع الليلي'),
                    secondary: const Icon(Icons.dark_mode_rounded),
                    value: widget.settings.darkMode,
                    onChanged: (v) {
                      widget.onSettingsChanged(
                        widget.settings.copyWith(darkMode: v),
                      );
                      setSheetState(() {});
                    },
                  ),
                  SwitchListTile(
                    title: const Text('وضع الخط الكبير'),
                    subtitle: const Text('مريح للقراءة لكبار السن'),
                    secondary: const Icon(Icons.text_fields_rounded),
                    value: widget.settings.largeText,
                    onChanged: (v) {
                      widget.onSettingsChanged(
                        widget.settings.copyWith(largeText: v),
                      );
                      setSheetState(() {});
                    },
                  ),
                  SwitchListTile(
                    title: const Text('صوت الإشعارات'),
                    secondary: const Icon(Icons.volume_up_rounded),
                    value: widget.settings.soundEnabled,
                    onChanged: (v) async {
                      widget.onSettingsChanged(
                        widget.settings.copyWith(soundEnabled: v),
                      );
                      await _notifs.rescheduleAllMedications(
                        _meds,
                        soundEnabled: v,
                      );
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await _notifs.requestPermissions();
                        await _notifs.showTestNotification(
                          soundEnabled: widget.settings.soundEnabled,
                        );
                        _showSnack('تم إرسال إشعار تجريبي إلى الهاتف');
                      },
                      icon: const Icon(Icons.notifications_active_rounded),
                      label: const Text('إرسال إشعار تجريبي الآن'),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showSnack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text, style: const TextStyle(fontWeight: FontWeight.w700)),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [cs.primary, cs.primary.withValues(alpha: 0.78)],
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                ),
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: cs.primary.withValues(alpha: 0.28),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(
                Icons.notifications_active_rounded,
                color: Colors.white,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'دوائي',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                Text(
                  'رفيقك الصحي اليومي',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'تبديل الوضع الليلي',
            onPressed: () => widget.onSettingsChanged(
              widget.settings.copyWith(darkMode: !widget.settings.darkMode),
            ),
            icon: Icon(
              widget.settings.darkMode
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_outlined,
            ),
          ),
          IconButton(
            tooltip: 'تجربة الإشعار',
            onPressed: () async {
              await _notifs.requestPermissions();
              await _notifs.showTestNotification(
                soundEnabled: widget.settings.soundEnabled,
              );
              _showSnack('تم إرسال إشعار تجريبي');
            },
            icon: const Icon(Icons.notifications_outlined),
          ),
          IconButton(
            tooltip: 'الإعدادات',
            onPressed: _openSettingsSheet,
            icon: const Icon(Icons.tune_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(
              index: _tabIndex,
              children: [
                _buildTodayTab(context),
                _buildMedsTab(context),
                _buildHistoryTab(context),
              ],
            ),
      floatingActionButton: _tabIndex == 2
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openMedSheet(),
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'دواء جديد',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (i) => setState(() => _tabIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            selectedIcon: Icon(Icons.today_rounded),
            label: 'اليوم',
          ),
          NavigationDestination(
            icon: Icon(Icons.medication_outlined),
            selectedIcon: Icon(Icons.medication_rounded),
            label: 'أدويتي',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            selectedIcon: Icon(Icons.insights_rounded),
            label: 'السجل',
          ),
        ],
      ),
    );
  }

  Widget _buildTodayTab(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final schedule = _generateScheduleFor(_selectedDate);
    final takenCount = schedule.where((d) => d.status == DoseStatus.taken).length;
    final total = schedule.length;
    final pct = total > 0 ? takenCount / total : 0.0;

    final nextDose = schedule
            .where((d) =>
                d.status == DoseStatus.due || d.status == DoseStatus.overdue)
            .firstOrNull ??
        schedule
            .where((d) =>
                d.status == DoseStatus.snoozed ||
                d.status == DoseStatus.upcoming)
            .firstOrNull;

    final filtered = _periodFilter == 'all'
        ? schedule
        : schedule.where((d) => d.period == _periodFilter).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      children: [
        // Week Strip
        _buildWeekStrip(context),
        const SizedBox(height: 14),

        // Contemporary Gradient Hero Card with Adherence Ring
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0F766E), Color(0xFF0D9488), Color(0xFF14B8A6)],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0D9488).withValues(alpha: 0.28),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            nextDose == null
                                ? 'مكتمل'
                                : (nextDose.status == DoseStatus.due ||
                                        nextDose.status == DoseStatus.overdue)
                                    ? 'حان الموعد الآن'
                                    : 'الجرعة القادمة',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          nextDose?.med.name ?? 'أتممت جرعات هذا اليوم',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          nextDose != null
                              ? '${nextDose.med.dosage} • ${nextDose.med.meal.labelAr} • ${formatTimeArabic(nextDose.timeStr)}'
                              : 'إنجاز رائع! التزامك يحافظ على صحتك.',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  AdherenceRing(
                    progress: pct,
                    size: 76,
                    center: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${(pct * 100).round()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          '$takenCount/$total',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.85),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (nextDose != null) ...[
                if (nextDose.med.note.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '💬 ${nextDose.med.note}',
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: FilledButton.icon(
                        onPressed: () => _handleDoseAction(nextDose, 'take'),
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('تم تناول الدواء'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: const Color(0xFF0F766E),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          textStyle: const TextStyle(fontWeight: FontWeight.w800),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton(
                        onPressed: () => _handleDoseAction(nextDose, 'snooze'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.45),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: const Text('تأجيل 15 د'),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Period Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _periodChip('all', 'الكل'),
              const SizedBox(width: 8),
              _periodChip('morning', 'الصباح'),
              const SizedBox(width: 8),
              _periodChip('afternoon', 'الظهر'),
              const SizedBox(width: 8),
              _periodChip('evening', 'المساء'),
            ],
          ),
        ),
        const SizedBox(height: 14),

        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              children: [
                Icon(Icons.event_available_rounded,
                    size: 42, color: cs.primary),
                const SizedBox(height: 8),
                const Text(
                  'لا توجد جرعات في هذه الفترة',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          )
        else
          ...filtered.map((d) => _buildDoseCard(context, d)),
      ],
    );
  }

  Widget _buildWeekStrip(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selectedDay =
        DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    const weekdayNames = ['إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت', 'أحد'];

    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 7,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, idx) {
          final day = today.add(Duration(days: idx - 2));
          final isSelected = day == selectedDay;
          final isToday = day == today;
          return GestureDetector(
            onTap: () => setState(() => _selectedDate = day),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 58,
              decoration: BoxDecoration(
                color: isSelected
                    ? cs.primary
                    : cs.surfaceContainerHighest.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(18),
                border: isToday && !isSelected
                    ? Border.all(color: cs.primary, width: 1.5)
                    : null,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    weekdayNames[day.weekday - 1],
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? Colors.white : cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${day.day}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: isSelected ? Colors.white : cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _periodChip(String value, String label) {
    final selected = _periodFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _periodFilter = value),
    );
  }

  Widget _buildDoseCard(BuildContext context, ScheduledDose dose) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final medColor = Color(dose.med.colorValue);
    final isDone =
        dose.status == DoseStatus.taken || dose.status == DoseStatus.skipped;

    String statusText;
    Color statusBg;
    Color statusFg;
    switch (dose.status) {
      case DoseStatus.taken:
        statusText = '✓ تم تناولها';
        statusBg = const Color(0xFFDCFCE7);
        statusFg = const Color(0xFF15803D);
      case DoseStatus.skipped:
        statusText = 'تم التخطي';
        statusBg = cs.surfaceContainerHighest;
        statusFg = cs.onSurfaceVariant;
      case DoseStatus.snoozed:
        statusText = 'مؤجلة 15 د';
        statusBg = const Color(0xFFFEF3C7);
        statusFg = const Color(0xFFB45309);
      case DoseStatus.due:
        statusText = 'حان الوقت الآن';
        statusBg = const Color(0xFFFEF3C7);
        statusFg = const Color(0xFFB45309);
      case DoseStatus.overdue:
        statusText = todayDateStr(_selectedDate) == todayDateStr()
            ? formatCountdownArabic(dose.diffMinutes)
            : 'فائتة';
        statusBg = const Color(0xFFFEE2E2);
        statusFg = const Color(0xFFB91C1C);
      case DoseStatus.upcoming:
        statusText = todayDateStr(_selectedDate) == todayDateStr()
            ? formatCountdownArabic(dose.diffMinutes)
            : 'مجدولة';
        statusBg = cs.surfaceContainerHighest;
        statusFg = cs.onSurfaceVariant;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dose.status == DoseStatus.due
              ? const Color(0xFFF59E0B)
              : cs.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Opacity(
        opacity: isDone ? 0.78 : 1.0,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: medColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Icon(
                      dose.med.form.iconData,
                      color: medColor,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                dose.med.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(
                                color: medColor.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Text(
                                formatTimeArabic(dose.timeStr),
                                style: TextStyle(
                                  color: medColor,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${dose.med.dosage} • ${dose.med.meal.labelAr}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: statusFg,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Row(
                    children: isDone
                        ? [
                            OutlinedButton(
                              onPressed: () => _handleDoseAction(dose, 'undo'),
                              child: const Text('تراجع'),
                            ),
                          ]
                        : [
                            TextButton(
                              onPressed: () =>
                                  _handleDoseAction(dose, 'snooze'),
                              child: const Text('تأجيل'),
                            ),
                            const SizedBox(width: 6),
                            FilledButton(
                              onPressed: () => _handleDoseAction(dose, 'take'),
                              style: FilledButton.styleFrom(
                                backgroundColor: medColor,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 8),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text('✓ تم الشرب'),
                            ),
                          ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMedsTab(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    if (_meds.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.medication_outlined, size: 54, color: cs.primary),
              const SizedBox(height: 10),
              Text(
                'قائمة أدويتك فارغة',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text(
                'أضف دواءك الأول لجدولة الإشعارات التلقائية على هاتفك.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      itemCount: _meds.length,
      itemBuilder: (ctx, i) {
        final med = _meds[i];
        final medColor = Color(med.colorValue);
        final times = med.scheduleMode == ScheduleMode.interval
            ? computeIntervalTimes(med.startTime, med.intervalHours)
            : med.fixedTimes;

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cs.surfaceContainerLow,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: cs.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: medColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(med.form.iconData, color: medColor),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          med.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${med.dosage} • ${med.meal.labelAr} • ${med.isOngoing ? 'مستمر' : '${med.durationDays} أيام'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: !med.paused,
                    onChanged: (active) async {
                      setState(() => _meds[i] = med.copyWith(paused: !active));
                      await _storage.saveMedications(_meds);
                      await _notifs.rescheduleAllMedications(
                        _meds,
                        soundEnabled: widget.settings.soundEnabled,
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: times
                    .map((t) => Chip(
                          label: Text(formatTimeArabic(t)),
                          visualDensity: VisualDensity.compact,
                        ))
                    .toList(),
              ),
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () => _openMedSheet(med),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('تعديل'),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      setState(() => _meds.removeAt(i));
                      await _storage.saveMedications(_meds);
                      await _notifs.rescheduleAllMedications(
                        _meds,
                        soundEnabled: widget.settings.soundEnabled,
                      );
                      _showSnack('تم حذف ${med.name}');
                    },
                    icon: Icon(Icons.delete_outline_rounded,
                        size: 18, color: cs.error),
                    label: Text('حذف', style: TextStyle(color: cs.error)),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHistoryTab(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    final entries = _logs.values.toList()
      ..sort((a, b) => b.loggedAtIso.compareTo(a.loggedAtIso));
    final takenCount = entries.where((e) => e.status == 'taken').length;
    final skippedCount = entries.where((e) => e.status == 'skipped').length;
    final total = takenCount + skippedCount;
    final rate = total > 0 ? ((takenCount / total) * 100).round() : 100;

    final filtered = _historyFilterMedId == 'all'
        ? entries
        : entries
            .where((e) => e.doseKey.split('__')[1] == _historyFilterMedId)
            .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Row(
          children: [
            _statCard(context, '$rate%', 'نسبة الالتزام'),
            const SizedBox(width: 10),
            _statCard(context, '$takenCount', 'جرعات مأخوذة'),
            const SizedBox(width: 10),
            _statCard(context, '$skippedCount', 'متخطاة'),
          ],
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          initialValue: _meds.any((m) => m.id == _historyFilterMedId)
              ? _historyFilterMedId
              : 'all',
          decoration: const InputDecoration(labelText: 'تصفية حسب الدواء'),
          items: [
            const DropdownMenuItem(value: 'all', child: Text('جميع الأدوية')),
            ..._meds.map((m) => DropdownMenuItem(value: m.id, child: Text(m.name))),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _historyFilterMedId = v);
          },
        ),
        const SizedBox(height: 14),
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: const Center(
              child: Text('لا يوجد سجل جرعات مسجل بعد'),
            ),
          )
        else
          ...filtered.map((item) {
            final parts = item.doseKey.split('__');
            final timeStr = parts.length >= 3 ? formatTimeArabic(parts[2]) : '';
            final taken = item.status == 'taken';
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: cs.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.medName,
                        style: theme.textTheme.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${parts.first} • $timeStr',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: taken
                          ? const Color(0xFFDCFCE7)
                          : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      taken ? '✓ تم الشرب' : 'تم التخطي',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: taken
                            ? const Color(0xFF15803D)
                            : cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  Widget _statCard(BuildContext context, String value, String label) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w900,
                color: cs.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
