import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/project_models.dart';

const _kEngineKey = 'settings.selectedEngine';
const _kAutoCompileKey = 'settings.autoCompile';
const _kAutoCompileDelayKey = 'settings.autoCompileDelayMs';
const _kAutoSnapshotKey = 'settings.autoSnapshot';
const _kAutoSnapshotIntervalKey = 'settings.autoSnapshotIntervalMinutes';
const _kDarkModeKey = 'settings.darkMode';
const _kCustomPathsKey = 'settings.customBinaryPaths';
const _kRecentProjectsKey = 'settings.recentProjects';

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    _load();
    return const AppSettings();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final engineName = prefs.getString(_kEngineKey);
    final selectedEngine = LatexEngineType.values.firstWhere(
      (e) => e.name == engineName,
      orElse: () => LatexEngineType.pdflatex,
    );
    final autoCompile = prefs.getBool(_kAutoCompileKey) ?? true;
    final delayMs = prefs.getInt(_kAutoCompileDelayKey) ?? 1200;
    final autoSnapshot = prefs.getBool(_kAutoSnapshotKey) ?? true;
    final autoSnapshotInterval = prefs.getInt(_kAutoSnapshotIntervalKey) ?? 2;
    final darkMode = prefs.getBool(_kDarkModeKey) ?? true;
    final recentProjects = (prefs.getStringList(_kRecentProjectsKey) ?? [])
        .where((dir) => Directory(dir).existsSync())
        .toList();

    final customPaths = <LatexEngineType, String>{};
    final rawCustom = prefs.getString(_kCustomPathsKey);
    if (rawCustom != null && rawCustom.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCustom) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          final match = LatexEngineType.values.where((e) => e.name == entry.key);
          if (match.isNotEmpty && entry.value is String) {
            customPaths[match.first] = entry.value as String;
          }
        }
      } catch (_) {}
    }

    state = AppSettings(
      selectedEngine: selectedEngine,
      autoCompile: autoCompile,
      autoCompileDelayMs: delayMs,
      autoSnapshot: autoSnapshot,
      autoSnapshotIntervalMinutes: autoSnapshotInterval,
      darkMode: darkMode,
      customBinaryPaths: customPaths,
      recentProjects: recentProjects,
    );
  }

  Future<void> setSelectedEngine(LatexEngineType engine) async {
    state = state.copyWith(selectedEngine: engine);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEngineKey, engine.name);
  }

  Future<void> setAutoCompile(bool enabled) async {
    state = state.copyWith(autoCompile: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoCompileKey, enabled);
  }

  Future<void> setAutoCompileDelayMs(int delayMs) async {
    state = state.copyWith(autoCompileDelayMs: delayMs);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAutoCompileDelayKey, delayMs);
  }

  Future<void> setAutoSnapshot(bool enabled) async {
    state = state.copyWith(autoSnapshot: enabled);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoSnapshotKey, enabled);
  }

  Future<void> setAutoSnapshotIntervalMinutes(int minutes) async {
    state = state.copyWith(autoSnapshotIntervalMinutes: minutes);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kAutoSnapshotIntervalKey, minutes);
  }

  Future<void> setDarkMode(bool darkMode) async {
    state = state.copyWith(darkMode: darkMode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kDarkModeKey, darkMode);
  }

  Future<void> setCustomBinaryPath(LatexEngineType engine, String path) async {
    final updated = Map<LatexEngineType, String>.from(state.customBinaryPaths);
    final trimmed = path.trim();
    if (trimmed.isEmpty) {
      updated.remove(engine);
    } else {
      updated[engine] = trimmed;
    }
    state = state.copyWith(customBinaryPaths: updated);
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      updated.map((key, value) => MapEntry(key.name, value)),
    );
    await prefs.setString(_kCustomPathsKey, encoded);
  }

  Future<void> addRecentProject(String projectDir) async {
    final updated = [
      projectDir,
      ...state.recentProjects.where((p) => p != projectDir),
    ].take(8).toList();
    state = state.copyWith(recentProjects: updated);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kRecentProjectsKey, updated);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);
