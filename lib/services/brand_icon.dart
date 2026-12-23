import 'package:flutter/services.dart';

/// Matches the launcher icon and the native splash to the chosen palette.
class BrandIcon {
  const BrandIcon();

  static const _channel = MethodChannel('gestion_salon/brand');

  /// Android applies the icon when the app goes to the background: doing it
  /// in front of the user can close the app. Best effort: the palette is
  /// already applied, and other systems have a single icon.
  Future<void> apply(String paletteId) async {
    try {
      await _channel.invokeMethod<void>('setBrand', {'id': paletteId});
    } on PlatformException {
      // Keeps the previous icon.
    } on MissingPluginException {
      // Not Android.
    }
  }
}
