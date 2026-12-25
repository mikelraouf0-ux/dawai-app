import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/medication.dart';

class AppSettings {
  final bool darkMode;
  final bool largeText;
  final bool soundEnabled;

  const AppSettings({
    this.darkMode = false,
    this.largeText = false,
    this.soundEnabled = true,
  });

  AppSettings copyWith({
    bool? darkMode,
    bool? largeText,
    bool? soundEnabled,
  }) {
    return AppSettings(
      darkMode: darkMode ?? this.darkMode,
      largeText: largeText ?? this.largeText,
      soundEnabled: soundEnabled ?? this.soundEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'darkMode': darkMode,
        'largeText': largeText,
        'soundEnabled': soundEnabled,
      };

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        darkMode: (json['darkMode'] as bool?) ?? false,
        largeText: (json['largeText'] as bool?) ?? false,
        soundEnabled: (json['soundEnabled'] as bool?) ?? true,
      );
}

class StorageService {
  static const _medsKey = 'dawai_meds_v2';
  static const _logsKey = 'dawai_logs_v2';
  static const _snoozesKey = 'dawai_snoozes_v2';
  static const _settingsKey = 'dawai_settings_v2';
  static const _initKey = 'dawai_initialized_v2';

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  Future<List<Medication>> loadMedications() async {
    final prefs = await _prefs;
    if (!prefs.containsKey(_initKey)) {
      final demo = _createDemoMedications();
      await saveMedications(demo);
      await prefs.setBool(_initKey, true);
      return demo;
    }
    final raw = prefs.getString(_medsKey);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => Medication.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMedications(List<Medication> meds) async {
    final prefs = await _prefs;
    await prefs.setString(
      _medsKey,
      jsonEncode(meds.map((e) => e.toJson()).toList()),
    );
  }

  Future<Map<String, DoseLog>> loadDoseLogs() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_logsKey);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map(
        (k, v) => MapEntry(k, DoseLog.fromJson(v as Map<String, dynamic>)),
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> saveDoseLogs(Map<String, DoseLog> logs) async {
    final prefs = await _prefs;
    await prefs.setString(
      _logsKey,
      jsonEncode(logs.map((k, v) => MapEntry(k, v.toJson()))),
    );
  }

  Future<Map<String, int>> loadSnoozes() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_snoozesKey);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toInt()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSnoozes(Map<String, int> snoozes) async {
    final prefs = await _prefs;
    await prefs.setString(_snoozesKey, jsonEncode(snoozes));
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_settingsKey);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await _prefs;
    await prefs.setString(_settingsKey, jsonEncode(settings.toJson()));
  }

  List<Medication> _createDemoMedications() {
    final today = todayDateStr();
    return [
      Medication(
        id: 'demo_1',
        name: 'فيتامين د 1000',
        form: MedForm.capsule,
        dosage: '1 كبسولة',
        meal: MealRelation.withMeal,
        scheduleMode: ScheduleMode.fixed,
        intervalHours: 24,
        startTime: '09:00',
        fixedTimes: const ['09:00'],
        isOngoing: true,
        durationDays: 30,
        startDate: today,
        note: 'يفضّل تناوله مع وجبة الإفطار',
        colorValue: MedColorPalette.swatches[4],
      ),
      Medication(
        id: 'demo_2',
        name: 'أموكسيسيلين',
        form: MedForm.tablet,
        dosage: '1 قرص (500 ملغ)',
        meal: MealRelation.after,
        scheduleMode: ScheduleMode.interval,
        intervalHours: 8,
        startTime: '08:00',
        fixedTimes: const ['08:00', '16:00'],
        isOngoing: false,
        durationDays: 7,
        startDate: today,
        note: 'اشرب كوب ماء كامل ولا تفوّت الجرعة',
        colorValue: MedColorPalette.swatches[0],
      ),
      Medication(
        id: 'demo_3',
        name: 'منظّم السكر / الضغط',
        form: MedForm.tablet,
        dosage: '1 حبة',
        meal: MealRelation.before,
        scheduleMode: ScheduleMode.fixed,
        intervalHours: 12,
        startTime: '08:00',
        fixedTimes: const ['08:00', '20:00'],
        isOngoing: true,
        durationDays: 30,
        startDate: today,
        note: 'جرعة يومية منتظمة',
        colorValue: MedColorPalette.swatches[1],
      ),
    ];
  }
}
