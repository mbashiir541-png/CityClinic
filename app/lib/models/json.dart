/// Small helpers for reading API JSON defensively (ints may arrive as
/// strings, nullable text may be missing).
int asInt(Object? v) => v is int ? v : int.parse(v.toString());

String? asStringOrNull(Object? v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

bool asBool(Object? v) => v == true || v == 1 || v == '1' || v == 'true';

Map<String, dynamic> asMap(Object? v) => Map<String, dynamic>.from(v as Map);

List<Map<String, dynamic>> asMapList(Object? v) =>
    (v as List? ?? const []).map(asMap).toList();
