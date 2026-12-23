import 'package:flutter/services.dart';

/// Codes of the native side (native/whatsapp/whatsapp.go).
enum WhatsAppError {
  offline,
  notLinked,
  noWhatsapp,
  banned,
  outdated,
  rejected,

  /// Anything else, like a failure of the storage of the phone.
  unexpected;

  static WhatsAppError fromCode(String? code) => switch (code) {
        'not_linked' => notLinked,
        'no_whatsapp' => noWhatsapp,
        'banned' => banned,
        'outdated' => outdated,
        'offline' => offline,
        'rejected' => rejected,
        _ => unexpected,
      };
}

class WhatsAppException implements Exception {
  final WhatsAppError error;

  const WhatsAppException(this.error);

  @override
  String toString() => 'WhatsAppException(${error.name})';
}

/// The WhatsApp account linked to this phone and the alarms that wake the app
/// up to use it. Every call can throw [WhatsAppException].
abstract interface class WhatsAppGateway {
  /// The linked number with country code, or null if there is none.
  Future<String?> linkedPhone();

  /// The code to type in WhatsApp to link [phone]. [waitLinked] must follow.
  Future<String> requestCode(String phone);

  /// Completes when the code was typed.
  Future<void> waitLinked();
  Future<void> cancelLinking();
  Future<void> unlink();

  Future<void> connect();
  Future<String> newMessageId();

  /// Sending twice with the same [id] delivers the message once.
  Future<void> send({
    required String phone,
    required String text,
    required String id,
  });
  Future<void> disconnect();

  /// Wakes the app up at [time] to send, or never if null.
  Future<void> scheduleNext(DateTime? time);

  /// Sends what is due as soon as there is a connection.
  Future<void> sendNow();

  /// Opens the chat with [text] already written. False without WhatsApp.
  Future<bool> openChat({required String phone, required String text});

  /// Called when the background sender finished.
  void onChanged(void Function() callback);
}

/// The Android implementation (WhatsAppChannel.kt).
class PlatformWhatsApp implements WhatsAppGateway {
  static const _channel = MethodChannel('gestion_salon/whatsapp');

  Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw WhatsAppException(WhatsAppError.fromCode(e.code));
    }
  }

  @override
  Future<String?> linkedPhone() => _call('linkedPhone');

  @override
  Future<String> requestCode(String phone) async =>
      (await _call<String>('requestCode', {'phone': phone}))!;

  @override
  Future<void> waitLinked() => _call('waitLinked');

  @override
  Future<void> cancelLinking() => _call('cancelLinking');

  @override
  Future<void> unlink() => _call('unlink');

  @override
  Future<void> connect() => _call('connect');

  @override
  Future<String> newMessageId() async =>
      (await _call<String>('newMessageId'))!;

  @override
  Future<void> send({
    required String phone,
    required String text,
    required String id,
  }) =>
      _call('send', {'phone': phone, 'text': text, 'id': id});

  @override
  Future<void> disconnect() => _call('disconnect');

  @override
  Future<void> scheduleNext(DateTime? time) =>
      _call('scheduleNext', {'at': time?.millisecondsSinceEpoch});

  @override
  Future<void> sendNow() => _call('sendNow');

  @override
  Future<bool> openChat({required String phone, required String text}) async =>
      await _call<bool>('openChat', {'phone': phone, 'text': text}) ?? false;

  @override
  void onChanged(void Function() callback) =>
      _channel.setMethodCallHandler((call) async {
        if (call.method == 'changed') callback();
      });
}
