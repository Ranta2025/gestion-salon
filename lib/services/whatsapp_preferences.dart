import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils/reminder_rules.dart';

/// What the background sender and the app share besides the database.
class WhatsAppPreferences {
  static const String _templateKey = 'whatsapp_template';
  static const String _phoneKey = 'whatsapp_phone';
  static const String _warnedKey = 'whatsapp_warned';

  /// The two sides run in different isolates, each with its own cache.
  Future<SharedPreferences> _prefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs;
  }

  Future<String> template() async =>
      (await _prefs()).getString(_templateKey) ?? ReminderTemplate.initial;

  Future<void> setTemplate(String value) async =>
      (await _prefs()).setString(_templateKey, value);

  /// The number the user linked. It stays when WhatsApp drops the link, which
  /// is how that is told apart from never having linked.
  Future<String?> phone() async => (await _prefs()).getString(_phoneKey);

  Future<void> setPhone(String? value) async {
    final prefs = await _prefs();
    await prefs.remove(_warnedKey);
    if (value == null) {
      await prefs.remove(_phoneKey);
    } else {
      await prefs.setString(_phoneKey, value);
    }
  }

  /// Whether the user was already told that sending stopped working.
  Future<bool> warned() async => (await _prefs()).getBool(_warnedKey) ?? false;

  Future<void> setWarned(bool value) async =>
      (await _prefs()).setBool(_warnedKey, value);
}
