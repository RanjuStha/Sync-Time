/// One entry of "departments" in /client/access, e.g. {"key": 17, "value": "Development"}.
class Department {
  const Department({required this.key, required this.value});

  final int key;
  final String value;

  static Department? fromJson(dynamic json) {
    if (json is! Map) return null;
    final key = int.tryParse('${json['key'] ?? ''}');
    final value = '${json['value'] ?? ''}'.trim();
    if (key == null || value.isEmpty) return null;
    return Department(key: key, value: value);
  }

  /// Parses a "departments" list; empty when missing or [].
  static List<Department> listFrom(dynamic list) {
    if (list is! List) return const [];
    return list.map(fromJson).whereType<Department>().toList();
  }

  @override
  bool operator ==(Object other) => other is Department && other.key == key;

  @override
  int get hashCode => key.hashCode;
}