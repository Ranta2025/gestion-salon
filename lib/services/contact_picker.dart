import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// A phone number chosen in the contacts of the phone. The name is empty when
/// the contact has none.
typedef PickedContact = ({String name, String phone});

/// Opens the contacts app of Android to choose one number (AppActivity.kt).
/// It hands over only the chosen one, so no permission is needed.
abstract final class ContactPicker {
  static const _channel = MethodChannel('gestion_salon/contacts');

  static bool get supported => defaultTargetPlatform == TargetPlatform.android;

  /// null when the user comes back without choosing. Throws a
  /// [PlatformException] when the contacts can't be opened or read.
  static Future<PickedContact?> pick() async {
    final contact = await _channel.invokeMapMethod<String, String>('pick');
    final phone = contact?['phone'];
    if (phone == null) return null;
    final name = contact?['name'] ?? '';
    // Android gives the number as the name of a contact saved without one.
    final named = RegExp(r'\p{L}', unicode: true).hasMatch(name);
    return (name: named ? name : '', phone: phone);
  }
}
