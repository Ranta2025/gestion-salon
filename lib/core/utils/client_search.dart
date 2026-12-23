import '../../data/models/models.dart';

const _accented = 'áàäâãéèëêíìïîóòöôõúùüûñç';
const _plain = 'aaaaaeeeeiiiiooooouuuunc';

/// Lower case and without accents, so "angela" finds "Ángela".
String foldText(String text) {
  final out = StringBuffer();
  for (final char in text.trim().toLowerCase().split('')) {
    final i = _accented.indexOf(char);
    out.write(i < 0 ? char : _plain[i]);
  }
  return out.toString();
}

/// Whether [client] matches the typed [query], by name or phone. An empty
/// query matches everyone.
bool matchesClient(Client client, String query) {
  final q = foldText(query);
  return foldText(client.name).contains(q) ||
      foldText(client.phone ?? '').contains(q);
}
