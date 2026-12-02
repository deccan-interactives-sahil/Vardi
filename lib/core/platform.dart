import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'catalog.dart';

class Device {
  static const channel = MethodChannel('com.vardi.fitness/device');
  static const locations = EventChannel('com.vardi.fitness/location');

  Future<String?> legacyProfile() async {
    try {
      return await channel.invokeMethod<String>('legacyProfile');
    } on MissingPluginException {
      return null;
    }
  }

  Future<String?> legacySnapshot() =>
      channel.invokeMethod<String>('legacySnapshot');
  Future<Uint8List?> openFile() => channel.invokeMethod<Uint8List>('openFile');
  Future<bool> saveFile(String name, Uint8List bytes) async =>
      await channel.invokeMethod<bool>('saveFile', {
        'name': name,
        'bytes': bytes,
      }) ??
      false;
  Future<void> browse(String url) => channel.invokeMethod('browse', url);
  Future<void> calendar(String title, DateTime date) => channel.invokeMethod(
    'calendar',
    {'title': title, 'millis': date.millisecondsSinceEpoch},
  );
  Future<void> remind(String id, String title, DateTime date) => channel
      .invokeMethod('remind', {'id': id, 'title': title, 'date': dayKey(date)});
  Future<void> removeReminder(String id) =>
      channel.invokeMethod('removeReminder', id);
  Future<void> restoreReminders(List<Json> reminders) async {
    try {
      await channel.invokeMethod('restoreReminders', reminders);
    } on PlatformException {
      // The calendar remains available while Android scheduling is unavailable.
    } on MissingPluginException {
      // Reminders are provided by Android.
    }
  }

  Future<void> speak(String message, String language) async {
    try {
      await channel.invokeMethod('speak', {
        'message': message,
        'language': language,
      });
    } on PlatformException {
      /* A compatible offline voice is optional. */
    } on MissingPluginException {
      /* Voice is Android-only. */
    }
  }

  Future<List<Json>> spool(String id) async =>
      objects(await channel.invokeMethod('runSpool', id));
  Future<bool> startRun(String id) async =>
      await channel.invokeMethod<bool>('startRun', id) ?? false;
  Future<void> pauseRun(String id) => channel.invokeMethod('pauseRun', id);
  Future<void> finishRun(String id) => channel.invokeMethod('finishRun', id);
  Future<void> locationSettings() => channel.invokeMethod('locationSettings');
  Stream<Json> get fixes => locations.receiveBroadcastStream().map(object);
}
