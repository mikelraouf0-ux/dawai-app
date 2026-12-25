import 'package:flutter/material.dart';

enum MedForm { tablet, capsule, syrup, injection, drops, inhaler }

enum MealRelation { any, before, after, withMeal }

enum ScheduleMode { interval, fixed }

enum DoseStatus { taken, skipped, snoozed, due, overdue, upcoming }

class MedColorPalette {
  static const List<int> swatches = [
    0xFF0D9488, // Teal
    0xFF2563EB, // Royal Blue
    0xFF7C3AED, // Violet
    0xFFE11D48, // Rose
    0xFFD97706, // Amber
    0xFF059669, // Emerald
  ];
}

extension MedFormX on MedForm {
  String get labelAr {
    switch (this) {
      case MedForm.tablet:
        return 'قرص';
      case MedForm.capsule:
        return 'كبسولة';
      case MedForm.syrup:
        return 'شراب';
      case MedForm.injection:
        return 'حقنة';
      case MedForm.drops:
        return 'قطرة';
      case MedForm.inhaler:
        return 'بخاخ';
    }
  }

  IconData get iconData {
    switch (this) {
      case MedForm.tablet:
        return Icons.medication_rounded;
      case MedForm.capsule:
        return Icons.medication_liquid_rounded;
      case MedForm.syrup:
        return Icons.local_drink_rounded;
      case MedForm.injection:
        return Icons.vaccines_rounded;
      case MedForm.drops:
        return Icons.water_drop_rounded;
      case MedForm.inhaler:
        return Icons.air_rounded;
    }
  }
}

extension MealRelationX on MealRelation {
  String get labelAr {
    switch (this) {
      case MealRelation.any:
        return 'في أي وقت';
      case MealRelation.before:
        return 'قبل الأكل';
      case MealRelation.after:
        return 'بعد الأكل';
      case MealRelation.withMeal:
        return 'مع الأكل';
    }
  }
}

class Medication {
  final String id;
  final String name;
  final MedForm form;
  final String dosage;
  final MealRelation meal;
  final ScheduleMode scheduleMode;
  final int intervalHours;
  final String startTime; // HH:mm
  final List<String> fixedTimes; // HH:mm list
  final bool isOngoing;
  final int durationDays;
  final String startDate; // yyyy-MM-dd
  final String note;
  final int colorValue;
  final bool paused;

  const Medication({
    required this.id,
    required this.name,
    required this.form,
    required this.dosage,
    required this.meal,
    required this.scheduleMode,
    required this.intervalHours,
    required this.startTime,
    required this.fixedTimes,
    required this.isOngoing,
    required this.durationDays,
    required this.startDate,
    required this.note,
    required this.colorValue,
    this.paused = false,
  });

  Medication copyWith({
    String? name,
    MedForm? form,
    String? dosage,
    MealRelation? meal,
    ScheduleMode? scheduleMode,
    int? intervalHours,
    String? startTime,
    List<String>? fixedTimes,
    bool? isOngoing,
    int? durationDays,
    String? startDate,
    String? note,
    int? colorValue,
    bool? paused,
  }) {
    return Medication(
      id: id,
      name: name ?? this.name,
      form: form ?? this.form,
      dosage: dosage ?? this.dosage,
      meal: meal ?? this.meal,
      scheduleMode: scheduleMode ?? this.scheduleMode,
      intervalHours: intervalHours ?? this.intervalHours,
      startTime: startTime ?? this.startTime,
      fixedTimes: fixedTimes ?? this.fixedTimes,
      isOngoing: isOngoing ?? this.isOngoing,
      durationDays: durationDays ?? this.durationDays,
      startDate: startDate ?? this.startDate,
      note: note ?? this.note,
      colorValue: colorValue ?? this.colorValue,
      paused: paused ?? this.paused,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'form': form.name,
        'dosage': dosage,
        'meal': meal.name,
        'scheduleMode': scheduleMode.name,
        'intervalHours': intervalHours,
        'startTime': startTime,
        'fixedTimes': fixedTimes,
        'isOngoing': isOngoing,
        'durationDays': durationDays,
        'startDate': startDate,
        'note': note,
        'colorValue': colorValue,
        'paused': paused,
      };

  factory Medication.fromJson(Map<String, dynamic> json) {
    return Medication(
      id: json['id'] as String,
      name: json['name'] as String,
      form: MedForm.values.firstWhere(
        (e) => e.name == json['form'],
        orElse: () => MedForm.tablet,
      ),
      dosage: (json['dosage'] as String?) ?? '1 حبة',
      meal: MealRelation.values.firstWhere(
        (e) => e.name == json['meal'],
        orElse: () => MealRelation.after,
      ),
      scheduleMode: ScheduleMode.values.firstWhere(
        (e) => e.name == json['scheduleMode'],
        orElse: () => ScheduleMode.interval,
      ),
      intervalHours: (json['intervalHours'] as num?)?.toInt() ?? 8,
      startTime: (json['startTime'] as String?) ?? '08:00',
      fixedTimes: ((json['fixedTimes'] as List<dynamic>?) ?? ['08:00'])
          .map((e) => e.toString())
          .toList(),
      isOngoing: (json['isOngoing'] as bool?) ?? true,
      durationDays: (json['durationDays'] as num?)?.toInt() ?? 7,
      startDate: (json['startDate'] as String?) ?? todayDateStr(),
      note: (json['note'] as String?) ?? '',
      colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF0D9488,
      paused: (json['paused'] as bool?) ?? false,
    );
  }

  List<String> timesForDate(String dateStr) {
    if (paused) return [];
    if (!isOngoing) {
      final start = DateTime.tryParse(startDate);
      final target = DateTime.tryParse(dateStr);
      if (start != null && target != null) {
        final diff = target.difference(start).inDays;
        if (diff < 0 || diff >= durationDays) return [];
      }
    }
    if (scheduleMode == ScheduleMode.interval) {
      return computeIntervalTimes(startTime, intervalHours);
    }
    final unique = fixedTimes.toSet().toList();
    unique.sort((a, b) => timeToMinutes(a).compareTo(timeToMinutes(b)));
    return unique;
  }
}

class DoseLog {
  final String doseKey;
  final String medName;
  final String medForm;
  final String status; // 'taken' | 'skipped'
  final String loggedAtIso;

  const DoseLog({
    required this.doseKey,
    required this.medName,
    required this.medForm,
    required this.status,
    required this.loggedAtIso,
  });

  Map<String, dynamic> toJson() => {
        'doseKey': doseKey,
        'medName': medName,
        'medForm': medForm,
        'status': status,
        'loggedAtIso': loggedAtIso,
      };

  factory DoseLog.fromJson(Map<String, dynamic> json) => DoseLog(
        doseKey: json['doseKey'] as String,
        medName: (json['medName'] as String?) ?? 'دواء',
        medForm: (json['medForm'] as String?) ?? 'tablet',
        status: (json['status'] as String?) ?? 'taken',
        loggedAtIso: (json['loggedAtIso'] as String?) ??
            DateTime.now().toIso8601String(),
      );
}

class ScheduledDose {
  final String doseKey;
  final String dateStr;
  final Medication med;
  final String timeStr;
  final int scheduledMin;
  final int diffMinutes;
  final DoseStatus status;
  final DoseLog? log;

  const ScheduledDose({
    required this.doseKey,
    required this.dateStr,
    required this.med,
    required this.timeStr,
    required this.scheduledMin,
    required this.diffMinutes,
    required this.status,
    this.log,
  });

  String get period {
    if (scheduledMin >= 300 && scheduledMin < 720) return 'morning';
    if (scheduledMin >= 720 && scheduledMin < 1020) return 'afternoon';
    return 'evening';
  }
}

String todayDateStr([DateTime? date]) {
  final d = date ?? DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

int timeToMinutes(String hhmm) {
  final parts = hhmm.split(':');
  if (parts.length != 2) return 480;
  return (int.tryParse(parts[0]) ?? 8) * 60 + (int.tryParse(parts[1]) ?? 0);
}

String minutesToTime(int totalMinutes) {
  final norm = ((totalMinutes % 1440) + 1440) % 1440;
  final h = norm ~/ 60;
  final m = norm % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

String formatTimeArabic(String hhmm) {
  final parts = hhmm.split(':');
  final h = int.tryParse(parts[0]) ?? 8;
  final m = int.tryParse(parts[1]) ?? 0;
  final suffix = h < 12 ? 'ص' : 'م';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '${h12.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')} $suffix';
}

List<String> computeIntervalTimes(String startTime, int intervalHours) {
  final step = (intervalHours < 1 ? 1 : intervalHours) * 60;
  final startMin = timeToMinutes(startTime);
  final set = <String>{};
  for (int t = startMin; t < 1440; t += step) {
    set.add(minutesToTime(t));
  }
  for (int t = startMin - step; t >= 0; t -= step) {
    set.add(minutesToTime(t));
  }
  final list = set.toList();
  list.sort((a, b) => timeToMinutes(a).compareTo(timeToMinutes(b)));
  return list;
}

String formatCountdownArabic(int diffMinutes) {
  final abs = diffMinutes.abs();
  if (abs == 0) return 'حان الموعد الآن';
  if (diffMinutes > 0) {
    if (abs < 60) return 'خلال $abs دقيقة';
    final h = abs ~/ 60;
    final m = abs % 60;
    return m > 0 ? 'خلال $h س و $m د' : 'خلال $h ساعة';
  }
  if (abs < 60) return 'متأخر بـ $abs دقيقة';
  final h = abs ~/ 60;
  final m = abs % 60;
  return m > 0 ? 'متأخر بـ $h س و $m د' : 'متأخر بـ $h ساعة';
}
